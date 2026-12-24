#import "SPKGalleryOriginController.h"

#import <objc/message.h>
#import <objc/runtime.h>

#import "../../Utils.h"
#import "../ActionButton/ActionButtonLookupUtils.h"
#import "../UI/SPKNotificationCenter.h"
#import "SPKGalleryCoreDataStack.h"
#import "SPKGalleryFile.h"
#import "SPKGallerySaveMetadata.h"

// In Features/General/OpenPostNativePush.xm.
FOUNDATION_EXPORT BOOL SPKOpenPostPushMediaURL(NSURL *url, UIViewController *presentingVC, void (^fallback)(void), void (^onDismiss)(void));

static NSString *SPKGalleryStringValue(id value) {
    if (!value || [value isKindOfClass:[NSNull class]])
        return nil;
    // A list with a single value gives that value.
    if ([value isKindOfClass:[NSArray class]] || [value isKindOfClass:[NSOrderedSet class]] || [value isKindOfClass:[NSSet class]]) {
        NSArray *elements = [value isKindOfClass:[NSSet class]] ? [(NSSet *)value allObjects]
                            : [value isKindOfClass:[NSOrderedSet class]] ? [(NSOrderedSet *)value array]
                                                                           : (NSArray *)value;
        return elements.count == 1 ? SPKGalleryStringValue(elements.firstObject) : nil;
    }
    if ([value isKindOfClass:[NSDictionary class]])
        return nil;
    if ([value isKindOfClass:[NSString class]])
        return [(NSString *)value length] > 0 ? value : nil;
    if ([value respondsToSelector:@selector(stringValue)]) {
        NSString *string = [value stringValue];
        return string.length > 0 ? string : nil;
    }
    if ([value respondsToSelector:@selector(description)]) {
        NSString *string = [value description];
        return string.length > 0 ? string : nil;
    }
    return nil;
}

static id SPKGalleryFieldCacheValue(id target, NSString *key) {
    if (!target || key.length == 0)
        return nil;
    if ([target isKindOfClass:[NSDictionary class]]) {
        id value = ((NSDictionary *)target)[key];
        return [value isKindOfClass:[NSNull class]] ? nil : value;
    }

    Ivar fieldCacheIvar = NULL;
    @try {
        for (Class cls = object_getClass(target); cls && !fieldCacheIvar; cls = class_getSuperclass(cls)) {
            fieldCacheIvar = class_getInstanceVariable(cls, "_fieldCache");
        }
    } @catch (__unused NSException *exception) {
        return nil;
    }
    if (!fieldCacheIvar)
        return nil;

    id fieldCache = nil;
    @try {
        fieldCache = object_getIvar(target, fieldCacheIvar);
    } @catch (__unused NSException *exception) {
        return nil;
    }
    if (![fieldCache isKindOfClass:[NSDictionary class]])
        return nil;

    id value = ((NSDictionary *)fieldCache)[key];
    return [value isKindOfClass:[NSNull class]] ? nil : value;
}

static NSTimeInterval SPKGalleryTimestampFromValue(id value) {
    if (!value || [value isKindOfClass:[NSNull class]])
        return 0.0;
    if ([value isKindOfClass:[NSDate class]])
        return [(NSDate *)value timeIntervalSince1970];

    double raw = 0.0;
    if ([value respondsToSelector:@selector(doubleValue)]) {
        raw = [value doubleValue];
    }
    if (raw <= 0.0)
        return 0.0;
    if (raw > 1e15)
        raw /= 1000000.0;
    else if (raw > 1e12)
        raw /= 1000.0;
    return raw;
}

static NSDate *SPKGalleryDateFromTimestampValue(id value) {
    NSTimeInterval timestamp = SPKGalleryTimestampFromValue(value);
    if (timestamp <= 0.0)
        return nil;
    return [NSDate dateWithTimeIntervalSince1970:timestamp];
}

static NSString *SPKGalleryStringForSelector(id target, NSString *selectorName) {
    if (!target || selectorName.length == 0)
        return nil;
    id value = SPKObjectForSelector(target, selectorName);
    if (!value)
        value = SPKKVCObject(target, selectorName);
    return SPKGalleryStringValue(value);
}

static NSURL *SPKGalleryURLForSelector(id target, NSString *selectorName) {
    if (!target || selectorName.length == 0)
        return nil;
    id value = SPKObjectForSelector(target, selectorName);
    if (!value)
        value = SPKKVCObject(target, selectorName);
    if ([value isKindOfClass:[NSURL class]])
        return value;
    if ([value isKindOfClass:[NSString class]] && [(NSString *)value length] > 0) {
        return [NSURL URLWithString:(NSString *)value];
    }
    return nil;
}

static id SPKGalleryNestedObjectForSelector(id target, NSString *selectorName) {
    if (!target || selectorName.length == 0)
        return nil;
    id value = SPKObjectForSelector(target, selectorName);
    if (!value)
        value = SPKKVCObject(target, selectorName);
    if ([value isKindOfClass:[NSArray class]]) {
        return ((NSArray *)value).firstObject;
    }
    return value;
}

static NSString *SPKGalleryRecursiveStringForSelectors(id target, NSArray<NSString *> *selectorNames, NSInteger depth) {
    if (!target || depth > 3)
        return nil;

    for (NSString *selectorName in selectorNames) {
        NSString *value = SPKGalleryStringForSelector(target, selectorName);
        if (value.length > 0)
            return value;
    }

    for (NSString *selectorName in @[ @"media", @"item", @"storyItem", @"visualMessage", @"explorePostInFeed", @"clipsMedia", @"post" ]) {
        id nested = SPKGalleryNestedObjectForSelector(target, selectorName);
        if (!nested || nested == target)
            continue;
        NSString *value = SPKGalleryRecursiveStringForSelectors(nested, selectorNames, depth + 1);
        if (value.length > 0)
            return value;
    }

    return nil;
}

static NSDate *SPKGalleryRecursiveDateForKeys(id target, NSArray<NSString *> *keys, NSInteger depth) {
    if (!target || depth > 3)
        return nil;

    for (NSString *key in keys) {
        id value = SPKObjectForSelector(target, key);
        if (!value)
            value = SPKKVCObject(target, key);
        if (!value)
            value = SPKGalleryFieldCacheValue(target, key);
        NSDate *date = SPKGalleryDateFromTimestampValue(value);
        if (date)
            return date;
    }

    for (NSString *selectorName in @[ @"media", @"item", @"storyItem", @"visualMessage", @"explorePostInFeed", @"clipsMedia", @"post" ]) {
        id nested = SPKGalleryNestedObjectForSelector(target, selectorName);
        if (!nested || nested == target)
            continue;
        NSDate *date = SPKGalleryRecursiveDateForKeys(nested, keys, depth + 1);
        if (date)
            return date;
    }

    return nil;
}

static NSURL *SPKGalleryRecursiveURLForSelectors(id target, NSArray<NSString *> *selectorNames, NSInteger depth) {
    if (!target || depth > 3)
        return nil;

    for (NSString *selectorName in selectorNames) {
        NSURL *value = SPKGalleryURLForSelector(target, selectorName);
        if (value)
            return value;
    }

    for (NSString *selectorName in @[ @"media", @"item", @"storyItem", @"visualMessage", @"explorePostInFeed", @"clipsMedia", @"post" ]) {
        id nested = SPKGalleryNestedObjectForSelector(target, selectorName);
        if (!nested || nested == target)
            continue;
        NSURL *value = SPKGalleryRecursiveURLForSelectors(nested, selectorNames, depth + 1);
        if (value)
            return value;
    }

    return nil;
}

static id SPKGalleryUserFromMedia(id media) {
    if (!media)
        return nil;

    for (NSString *selectorName in @[ @"user", @"owner", @"author", @"creator", @"actor", @"profileUser" ]) {
        id user = SPKObjectForSelector(media, selectorName);
        if (!user)
            user = SPKKVCObject(media, selectorName);
        if (user)
            return user;
    }

    for (NSString *nestedSelector in @[ @"media", @"item", @"storyItem", @"visualMessage" ]) {
        id nested = SPKObjectForSelector(media, nestedSelector);
        if (!nested)
            nested = SPKKVCObject(media, nestedSelector);
        if (nested && nested != media) {
            id user = SPKGalleryUserFromMedia(nested);
            if (user)
                return user;
        }
    }

    return nil;
}

static NSString *SPKGalleryProfileURLStringForUsername(NSString *username) {
    NSString *encodedUsername = [username stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
    return encodedUsername.length > 0 ? [NSString stringWithFormat:@"instagram://user?username=%@", encodedUsername] : nil;
}

static NSString *SPKGalleryMediaURLStringFromMetadata(SPKGallerySaveMetadata *metadata) {
    if (metadata.sourceMediaURLString.length > 0) {
        return metadata.sourceMediaURLString;
    }

    // A story has its own kind of link.
    if (metadata.source == SPKGallerySourceStories) {
        NSString *identifier = [metadata.sourceMediaPK componentsSeparatedByString:@"_"].firstObject ?: metadata.sourceMediaPK;
        if (metadata.sourceUsername.length > 0 && identifier.length > 0) {
            NSString *encodedUsername = [metadata.sourceUsername stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLPathAllowedCharacterSet]];
            NSString *encodedIdentifier = [identifier stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLPathAllowedCharacterSet]];
            if (encodedUsername.length > 0 && encodedIdentifier.length > 0) {
                NSString *urlString = [NSString stringWithFormat:@"https://www.instagram.com/stories/%@/%@/", encodedUsername, encodedIdentifier];
                return urlString;
            }
        }
        return nil;
    }

    NSString *pathComponent = nil;
    if (metadata.source == SPKGallerySourceReels) {
        pathComponent = @"reel";
    } else if (metadata.source == SPKGallerySourceFeed || metadata.source == SPKGallerySourceProfile || metadata.source == SPKGallerySourceOther) {
        pathComponent = @"p";
    }
    if (pathComponent.length == 0) {
        return nil;
    }

    NSString *code = metadata.sourceMediaCode;
    if (code.length == 0) {
        // The code of the post, from its number.
        code = [SPKUtils instagramShortcodeForMediaPK:metadata.sourceMediaPK];
    }
    if (code.length == 0) {
        return nil;
    }
    NSString *urlString = [NSString stringWithFormat:@"https://www.instagram.com/%@/%@/", pathComponent, code];
    return urlString;
}

/// YES for the link of a post or a reel.
static BOOL SPKGalleryURLIsPostOrReel(NSURL *url) {
    NSString *path = url.path.lowercaseString ?: @"";
    return [path containsString:@"/p/"] || [path containsString:@"/reel/"] || [path containsString:@"/reels/"];
}

@implementation SPKGalleryOriginController

+ (void)populateProfileMetadata:(SPKGallerySaveMetadata *)metadata username:(NSString *)username user:(id)user {
    if (!metadata)
        return;

    if (username.length > 0) {
        metadata.sourceUsername = username;
        if (metadata.sourceProfileURLString.length == 0) {
            metadata.sourceProfileURLString = SPKGalleryProfileURLStringForUsername(username);
        }
    }

    NSString *userPK = SPKGalleryStringForSelector(user, @"pk");
    if (userPK.length == 0)
        userPK = SPKGalleryStringForSelector(user, @"id");
    if (userPK.length > 0)
        metadata.sourceUserPK = userPK;

    if (metadata.sourceFullName.length == 0) {
        NSString *fullName = SPKGalleryStringForSelector(user, @"fullName");
        if (fullName.length == 0)
            fullName = SPKGalleryStringForSelector(user, @"full_name");
        if (fullName.length > 0)
            metadata.sourceFullName = fullName;
    }

    NSURL *profileURL = nil;
    for (NSString *selectorName in @[ @"profileURL", @"profileUrl", @"url" ]) {
        profileURL = SPKGalleryURLForSelector(user, selectorName);
        if (profileURL)
            break;
    }
    if (!profileURL && username.length > 0) {
        profileURL = [NSURL URLWithString:SPKGalleryProfileURLStringForUsername(username)];
    }
    if (profileURL)
        metadata.sourceProfileURLString = profileURL.absoluteString;
}

+ (void)populateMetadata:(SPKGallerySaveMetadata *)metadata fromMedia:(id)media {
    if (!metadata || !media)
        return;

    NSString *explicitUsername = SPKGalleryStringForSelector(media, @"sourceUsername");
    if (explicitUsername.length > 0) {
        metadata.sourceUsername = explicitUsername;
        if (metadata.sourceProfileURLString.length == 0) {
            metadata.sourceProfileURLString = SPKGalleryProfileURLStringForUsername(explicitUsername);
        }
    }

    NSString *explicitUserPK = SPKGalleryStringForSelector(media, @"sourceUserPK");
    if (explicitUserPK.length > 0)
        metadata.sourceUserPK = explicitUserPK;

    NSString *explicitMediaPK = SPKGalleryStringForSelector(media, @"sourceMediaPK");
    if (explicitMediaPK.length > 0)
        metadata.sourceMediaPK = explicitMediaPK;

    NSString *explicitMediaURL = SPKGalleryStringForSelector(media, @"sourceMediaURLString");
    if (explicitMediaURL.length > 0)
        metadata.sourceMediaURLString = explicitMediaURL;

    id explicitPostedDate = SPKObjectForSelector(media, @"importPostedDate") ?: SPKKVCObject(media, @"importPostedDate");
    NSDate *postedDateOverride = [explicitPostedDate isKindOfClass:NSDate.class] ? (NSDate *)explicitPostedDate : SPKGalleryDateFromTimestampValue(explicitPostedDate);
    if (postedDateOverride)
        metadata.importPostedDate = postedDateOverride;

    id backingMedia = SPKObjectForSelector(media, @"backingMedia") ?: SPKKVCObject(media, @"backingMedia");
    if (backingMedia)
        media = backingMedia;

    NSString *username = SPKUsernameFromMediaObject(media);
    if (username.length == 0)
        username = explicitUsername;
    id user = SPKGalleryUserFromMedia(media);
    [self populateProfileMetadata:metadata username:username user:user];

    NSString *mediaPK = SPKGalleryRecursiveStringForSelectors(media, @[ @"pk", @"id", @"mediaID", @"mediaId" ], 0);
    if (mediaPK.length > 0)
        metadata.sourceMediaPK = mediaPK;

    NSString *mediaCode = SPKGalleryRecursiveStringForSelectors(media, @[ @"code", @"shortCode", @"shortcode", @"mediaCode" ], 0);
    if (mediaCode.length > 0)
        metadata.sourceMediaCode = mediaCode;

    if (!metadata.importPostedDate) {
        NSDate *postedDate = SPKGalleryRecursiveDateForKeys(media, @[
            @"taken_at", @"takenAt", @"takenAtDate", @"device_timestamp", @"deviceTimestamp",
            @"created_at", @"createdAt", @"upload_time", @"uploadTime", @"published_time",
            @"publishedTime"
        ], 0);
        // A story sent in a chat only has the date it was sent.
        if (!postedDate)
            postedDate = [SPKUtils postedDateFromMediaObject:media];
        if (postedDate)
            metadata.importPostedDate = postedDate;
    }

    NSURL *mediaURL = SPKGalleryRecursiveURLForSelectors(media, @[ @"permalink", @"shareURL", @"canonicalURL", @"permalinkURL", @"webURL", @"webUrl" ], 0);

    // The link of a post does not belong to a story.
    if (mediaURL && metadata.source == SPKGallerySourceStories && SPKGalleryURLIsPostOrReel(mediaURL)) {
        mediaURL = nil;
    }

    if (!mediaURL) {
        NSString *generatedURLString = SPKGalleryMediaURLStringFromMetadata(metadata);
        if (generatedURLString.length > 0) {
            mediaURL = [NSURL URLWithString:generatedURLString];
        }
    }
    if (mediaURL)
        metadata.sourceMediaURLString = mediaURL.absoluteString;
}

+ (BOOL)openOriginalPostForGalleryFile:(SPKGalleryFile *)file
                    fromViewController:(UIViewController *)presentingVC
                        legacyFallback:(void (^)(void))legacyFallback
                             onDismiss:(void (^)(void))onDismiss {
    NSURL *url = [file preferredOriginalMediaURL];
    if (!url)
        return NO;

    // The post opens over this screen when possible. Otherwise, this screen closes.
    if (presentingVC && SPKOpenPostPushMediaURL(url, presentingVC, legacyFallback, onDismiss))
        return YES;

    if (![SPKUtils openInstagramMediaURL:url])
        return NO;
    if (legacyFallback)
        legacyFallback();
    return YES;
}

+ (void)openProfileForGalleryFile:(SPKGalleryFile *)file
               fromViewController:(UIViewController *)presentingVC
                       completion:(void (^)(BOOL success, BOOL didLink))completion {
    [self spk_openProfileForGalleryFile:file fromViewController:presentingVC completion:completion];
}

// Returns YES when it started; `completion` says how it ended.
+ (BOOL)spk_openProfileForGalleryFile:(SPKGalleryFile *)file
                   fromViewController:(UIViewController *)presentingVC
                           completion:(void (^)(BOOL success, BOOL didLink))completion {
    NSString *cleanUsername = [SPKUtils sanitizedInstagramUsername:file.sourceUsername];

    // A number only. Otherwise, the username is used.
    NSString *storedPK = file.sourceUserPK;
    if (storedPK.length > 0 &&
        [storedPK rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location != NSNotFound) {
        file.sourceUserPK = nil;
        [[SPKGalleryCoreDataStack shared] saveContext];
    }

    // The account is looked for once, then saved. Someone else may have taken the name since,
    // so a message names the file: the link can be removed in its details.
    if (cleanUsername.length > 0 && file.sourceUserPK.length == 0) {
        [SPKUtils resolvePKForUsername:cleanUsername
                            completion:^(NSString *resolvedPK, NSString *currentName) {
                                BOOL didLink = NO;
                                if (resolvedPK.length > 0 && file.sourceUserPK.length == 0) {
                                    didLink = YES;
                                    file.sourceUserPK = resolvedPK;
                                    [[SPKGalleryCoreDataStack shared] saveContext];

                                    NSString *who = currentName.length > 0
                                                        ? [NSString stringWithFormat:@"@%@ (%@)", cleanUsername, currentName]
                                                        : [NSString stringWithFormat:@"@%@", cleanUsername];
                                    SPKNotify(kSPKNotificationGalleryOpenProfile,
                                              @"Account linked",
                                              [NSString stringWithFormat:@"%@ saved to this item, so it opens instantly from now on.", who],
                                              @"info_filled",
                                              SPKNotificationToneInfo);
                                }
                                BOOL opened = [SPKUtils openInstagramProfileForUser:nil
                                                                                pk:resolvedPK
                                                                          username:cleanUsername
                                                                fromViewController:presentingVC];
                                if (completion)
                                    completion(opened, didLink);
                            }];
        return YES;
    }

    if (cleanUsername.length > 0) {
        if ([SPKUtils openInstagramProfileForUser:nil pk:file.sourceUserPK username:cleanUsername fromViewController:presentingVC]) {
            if (completion)
                completion(YES, NO);
            return YES;
        }
    }
    if (file.sourceUserPK.length > 0) {
        if ([SPKUtils openInstagramProfileForUser:nil pk:file.sourceUserPK username:nil fromViewController:presentingVC]) {
            if (completion)
                completion(YES, NO);
            return YES;
        }
    }
    NSURL *url = [file preferredProfileURL];
    if (url) {
        NSString *urlStr = url.absoluteString;
        NSRange userRange = [urlStr rangeOfString:@"username="];
        if (userRange.location != NSNotFound) {
            NSString *extracted = [urlStr substringFromIndex:userRange.location + userRange.length];
            NSRange ampRange = [extracted rangeOfString:@"&"];
            if (ampRange.location != NSNotFound) {
                extracted = [extracted substringToIndex:ampRange.location];
            }
            extracted = [SPKUtils sanitizedInstagramUsername:extracted];
            if (extracted.length > 0) {
                BOOL opened = [SPKUtils openInstagramProfileForUsername:extracted fromViewController:presentingVC];
                if (completion)
                    completion(opened, NO);
                return opened;
            }
        }
    }
    if (completion)
        completion(NO, NO);
    return NO;
}

@end
