#import "../UI/SPKDialog.h"
#import "SPKStoryContext.h"

#import <objc/message.h>
#import <objc/runtime.h>

#import "../../App/SPKStartupHooks.h"
#import "../../Networking/SPKInstagramAPI.h"
#import "../../Shared/UI/SPKMediaChrome.h"
#import "../../Shared/UI/SPKUserListViewController.h"
#import "../../Tweak.h"
#import "../../Utils.h"
#import "../ActionButton/ActionButtonLookupUtils.h"
#import "../Messages/SPKDirectUserResolver.h"
#import "../UI/SPKNotificationCenter.h"

static __weak UIView *SPKStoryActiveOverlayView;
static NSString *const kSPKStoryManualSeenUserNamesKey = @"stories_manual_seen_user_names";

@implementation SPKStoryContext
- (instancetype)init {
    if ((self = [super init])) {
        _currentIndex = 0;
    }
    return self;
}
@end

void SPKStorySetActiveOverlay(UIView *overlayView) {
    SPKStoryActiveOverlayView = overlayView;
}

UIView *SPKStoryActiveOverlay(void) {
    return SPKStoryActiveOverlayView;
}

static id SPKStoryFirstObjectForSelectors(id target, NSArray<NSString *> *selectors) {
    for (NSString *selectorName in selectors) {
        id value = SPKObjectForSelector(target, selectorName);
        if (!value)
            value = SPKKVCObject(target, selectorName);
        if (value)
            return value;
    }
    return nil;
}

static NSString *SPKStoryMediaID(id media);
static NSString *SPKStoryFullNameFromMediaObject(id media);

static UIViewController *SPKStoryViewerControllerFromController(UIViewController *controller, Class viewerClass) {
    for (UIViewController *walker = controller; walker; walker = walker.parentViewController) {
        if (!viewerClass || [walker isKindOfClass:viewerClass])
            return walker;
    }
    for (UIViewController *walker = controller.presentingViewController; walker; walker = walker.presentingViewController) {
        if (!viewerClass || [walker isKindOfClass:viewerClass])
            return walker;
    }
    return nil;
}

// The viewer of a story.
static UIViewController *SPKStoryViewerControllerFromOverlay(UIView *overlayView) {
    if (!overlayView)
        return nil;

    Class viewerClass = NSClassFromString(@"IGStoryViewerViewController");
    for (UIResponder *responder = overlayView; responder; responder = responder.nextResponder) {
        if (viewerClass && [responder isKindOfClass:viewerClass])
            return (UIViewController *)responder;
    }

    id ancestor = SPKObjectForSelector(overlayView, @"_viewControllerForAncestor");
    UIViewController *viewer = [ancestor isKindOfClass:[UIViewController class]]
                                   ? SPKStoryViewerControllerFromController(ancestor, viewerClass)
                                   : nil;
    if (viewer)
        return viewer;

    UIViewController *nearest = [SPKUtils nearestViewControllerForView:overlayView];
    viewer = SPKStoryViewerControllerFromController(nearest, viewerClass);
    return viewer ?: nearest;
}

static id SPKStorySectionControllerFromOverlay(UIView *overlayView, UIViewController *viewerController) {
    id sectionController = SPKStoryFirstObjectForSelectors(viewerController, @[ @"currentlyDisplayedSectionController", @"currentSectionController" ]);
    if (sectionController)
        return sectionController;

    if (!overlayView)
        return nil;
    NSArray<NSString *> *delegateSelectors = @[ @"mediaOverlayDelegate", @"retryDelegate", @"tappableOverlayDelegate", @"buttonDelegate" ];
    Class sectionControllerClass = SPKStoryFullscreenSectionControllerClass();
    for (NSString *selectorName in delegateSelectors) {
        id delegate = SPKObjectForSelector(overlayView, selectorName);
        if (!delegate)
            delegate = SPKKVCObject(overlayView, selectorName);
        if (!delegate)
            continue;
        if (!sectionControllerClass || [delegate isKindOfClass:sectionControllerClass])
            return delegate;
    }
    return nil;
}

static id SPKStoryMediaFromAnyObject(id object) {
    if (!object)
        return nil;
    id candidate = SPKStoryFirstObjectForSelectors(object, @[ @"media", @"mediaItem", @"storyItem", @"item", @"model" ]);
    return candidate ?: object;
}

static NSArray *SPKStoryItemsFromCandidate(id candidate) {
    if (!candidate)
        return nil;
    for (NSString *selectorName in @[ @"items", @"storyItems", @"reelItems", @"mediaItems", @"allItems" ]) {
        NSArray *items = SPKArrayFromCollection(SPKStoryFirstObjectForSelectors(candidate, @[ selectorName ]));
        if (items.count > 0)
            return items;
    }
    SEL cachedSelector = NSSelectorFromString(@"allItemsForTrayUsingCachedValue:");
    if ([candidate respondsToSelector:cachedSelector]) {
        @try {
            NSArray *items = SPKArrayFromCollection(((id (*)(id, SEL, BOOL))objc_msgSend)(candidate, cachedSelector, YES));
            if (items.count > 0)
                return items;
        } @catch (__unused NSException *exception) {
        }
    }
    // Searches everything the object holds.
    for (Class cls = [candidate class]; cls && cls != [NSObject class]; cls = class_getSuperclass(cls)) {
        unsigned int ivarCount = 0;
        Ivar *ivars = class_copyIvarList(cls, &ivarCount);
        for (unsigned int i = 0; i < ivarCount; i++) {
            const char *typeEncoding = ivar_getTypeEncoding(ivars[i]);
            if (typeEncoding && typeEncoding[0] == '@') {
                const char *name = ivar_getName(ivars[i]);
                id value = [SPKUtils getIvarForObj:candidate name:name];
                if ([value isKindOfClass:[NSArray class]] || [value isKindOfClass:[NSOrderedSet class]] || [value isKindOfClass:[NSSet class]]) {
                    NSArray *arr = SPKArrayFromCollection(value);
                    if (arr.count > 1) {
                        free(ivars);
                        return arr;
                    }
                }
            }
        }
        free(ivars);
    }
    return nil;
}

// The place of the story in the list. Instagram's own number can count other stories, so the
// story itself is looked for first.
static NSInteger SPKStoryCurrentIndexFromControllerOrSection(id sectionController, UIViewController *controller, id currentMedia, NSArray *allMedia) {
    if (currentMedia && allMedia.count > 0) {
        NSUInteger idx = [allMedia indexOfObjectIdenticalTo:currentMedia];
        if (idx != NSNotFound)
            return (NSInteger)idx;
        NSString *currentID = SPKStoryMediaID(currentMedia);
        if (currentID.length > 0) {
            for (NSUInteger i = 0; i < allMedia.count; i++) {
                NSString *candidateID = SPKStoryMediaID(allMedia[i]);
                if ([candidateID isEqualToString:currentID])
                    return (NSInteger)i;
            }
        }
    }
    for (id target in @[ sectionController ?: (id)NSNull.null, controller ?: (id)NSNull.null ]) {
        if (target == (id)NSNull.null)
            continue;
        for (NSString *selectorName in @[ @"currentIndex", @"currentItemIndex", @"itemIndex", @"currentPage" ]) {
            NSNumber *number = [SPKUtils numericValueForObj:target selectorName:selectorName];
            if (number && number.integerValue >= 0)
                return number.integerValue;
            id value = SPKKVCObject(target, selectorName);
            if ([value respondsToSelector:@selector(integerValue)] && [value integerValue] >= 0)
                return [value integerValue];
        }
    }
    return 0;
}

static NSString *SPKStoryMediaID(id media) {
    for (NSString *selectorName in @[ @"pk", @"id", @"mediaID", @"mediaId", @"mediaIdentifier" ]) {
        NSString *identifier = SPKStringFromValue(SPKObjectForSelector(media, selectorName));
        if (identifier.length == 0)
            identifier = SPKStringFromValue(SPKKVCObject(media, selectorName));
        if (identifier.length > 0)
            return [identifier componentsSeparatedByString:@"_"].firstObject ?: identifier;
    }
    return nil;
}

static NSURL *SPKStoryURLForMedia(id media) {
    NSString *username = SPKUsernameFromMediaObject(media);
    NSString *identifier = SPKStoryMediaID(media);
    if (username.length == 0 || identifier.length == 0)
        return nil;
    NSString *encodedUsername = [username stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLPathAllowedCharacterSet];
    NSString *encodedIdentifier = [identifier stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLPathAllowedCharacterSet];
    if (encodedUsername.length == 0 || encodedIdentifier.length == 0)
        return nil;
    return [NSURL URLWithString:[NSString stringWithFormat:@"https://www.instagram.com/stories/%@/%@/", encodedUsername, encodedIdentifier]];
}

// The answer is remembered for each story, since this is asked at every layout.
static const void *kSPKStoryContextCacheKey = &kSPKStoryContextCacheKey;

// The object that reports stories as seen.
static id SPKStoryItemSeenReporter(id sectionController) {
    if (!sectionController)
        return nil;
    id reporter = [SPKUtils getIvarForObj:sectionController name:"itemSeenReporter"];
    return [reporter respondsToSelector:@selector(reportSeenItem:sectionController:)] ? reporter : nil;
}

SPKStoryContext *SPKStoryContextFromOverlay(UIView *overlayView) {
    if (!overlayView)
        return nil;
    SPKStoryContext *context = [[SPKStoryContext alloc] init];
    context.overlayView = overlayView;
    context.viewerController = SPKStoryViewerControllerFromOverlay(overlayView);
    context.sectionController = SPKStorySectionControllerFromOverlay(overlayView, context.viewerController);

    context.markSeenTarget = SPKStoryItemSeenReporter(context.sectionController);

    id media = SPKStoryFirstObjectForSelectors(context.sectionController, @[ @"currentStoryItem", @"currentItem", @"item" ]);
    if (!media)
        media = SPKStoryFirstObjectForSelectors(context.viewerController, @[ @"currentStoryItem", @"currentItem", @"item" ]);
    id currentViewModel = SPKStoryFirstObjectForSelectors(context.viewerController, @[ @"currentViewModel" ]);
    if (!media) {
        id itemContext = SPKStoryFirstObjectForSelectors(overlayView, @[ @"currentStoryItemContext", @"_currentStoryItemContext" ]);
        media = SPKStoryFirstObjectForSelectors(itemContext, @[ @"storyItem", @"item", @"media" ]);
    }
    if (!media)
        media = SPKStoryFirstObjectForSelectors(overlayView, @[ @"currentStoryItem", @"currentItem", @"item" ]);
    context.media = SPKStoryMediaFromAnyObject(media);
    if (!context.media) {
        objc_setAssociatedObject(overlayView, kSPKStoryContextCacheKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return nil;
    }

    // Same story: the previous answer is used.
    SPKStoryContext *cached = objc_getAssociatedObject(overlayView, kSPKStoryContextCacheKey);
    if (cached && cached.media == context.media) {
        context.allMedia = cached.allMedia;
        context.currentIndex = cached.currentIndex;
        context.username = cached.username;
        context.fullName = cached.fullName;
        context.storyURL = cached.storyURL;
        return context;
    }

    NSMutableArray *resolved = [NSMutableArray array];
    NSString *currentUserPK = SPKStoryUserPKFromMediaObject(context.media);
    for (id candidate in @[ context.sectionController ?: (id)NSNull.null, currentViewModel ?: (id)NSNull.null, context.viewerController ?: (id)NSNull.null ]) {
        if (candidate == (id)NSNull.null)
            continue;
        NSArray *items = SPKStoryItemsFromCandidate(candidate);
        if (items.count == 0)
            continue;
        for (id item in items) {
            id itemMedia = SPKStoryMediaFromAnyObject(item);
            if (itemMedia) {
                if (currentUserPK) {
                    NSString *itemUserPK = SPKStoryUserPKFromMediaObject(itemMedia);
                    if ([itemUserPK isEqualToString:currentUserPK]) {
                        [resolved addObject:itemMedia];
                    }
                } else {
                    [resolved addObject:itemMedia];
                }
            }
        }
        if (resolved.count > 0)
            break;
    }
    context.allMedia = resolved.count > 0 ? resolved.copy : (context.media ? @[ context.media ] : @[]);
    context.currentIndex = SPKStoryCurrentIndexFromControllerOrSection(context.sectionController, context.viewerController, context.media, context.allMedia);
    context.username = SPKUsernameFromMediaObject(context.media);
    context.fullName = SPKStoryFullNameFromMediaObject(context.media);
    context.storyURL = SPKStoryURLForMedia(context.media);
    objc_setAssociatedObject(overlayView, kSPKStoryContextCacheKey, context, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return context;
}

SPKStoryContext *SPKStoryContextFromView(UIView *view) {
    for (UIView *walker = view; walker; walker = walker.superview) {
        if ([NSStringFromClass(walker.class) containsString:@"IGStoryFullscreenOverlayView"]) {
            return SPKStoryContextFromOverlay(walker);
        }
    }
    return SPKStoryContextFromOverlay(SPKStoryActiveOverlay());
}

SPKStoryContext *SPKStoryContextFromMedia(id media) {
    if (!media)
        return nil;
    SPKStoryContext *context = [[SPKStoryContext alloc] init];
    context.media = media;
    context.username = SPKUsernameFromMediaObject(media);
    context.fullName = SPKStoryFullNameFromMediaObject(media);
    context.storyURL = SPKStoryURLForMedia(media);
    return context;
}

BOOL SPKStoryMarkContextAsSeen(SPKStoryContext *context) {
    if (!context.markSeenTarget || !context.sectionController || !context.media)
        return NO;
    // Marks every story up to this one, the oldest first.
    NSMutableArray *itemsToMark = [NSMutableArray array];
    NSString *currentID = SPKStoryMediaID(context.media);
    NSInteger currentIndex = context.currentIndex;
    if (currentID.length > 0 && currentIndex > 0 && currentIndex < (NSInteger)context.allMedia.count &&
        [SPKStoryMediaID(context.allMedia[currentIndex]) isEqualToString:currentID]) {
        [itemsToMark addObjectsFromArray:[context.allMedia subarrayWithRange:NSMakeRange(0, currentIndex)]];
    }
    [itemsToMark addObject:context.media];

    // Those already marked, for each account.
    static NSMutableSet<NSString *> *markedKeys;
    static dispatch_once_t markedOnceToken;
    dispatch_once(&markedOnceToken, ^{
        markedKeys = [NSMutableSet set];
    });
    NSString *accountPK = [SPKUtils currentUserPK] ?: @"";

    for (id item in itemsToMark) {
        NSString *itemID = SPKStoryMediaID(item);
        NSString *markedKey = itemID.length > 0 ? [NSString stringWithFormat:@"%@|%@", accountPK, itemID] : nil;
        if (item != context.media && markedKey && [markedKeys containsObject:markedKey])
            continue;
        if (markedKey)
            [markedKeys addObject:markedKey];
        SPKForcedStorySeenMediaPK = [SPKStoryMediaIdentifier(item) copy];
        SPKForceMarkStoryAsSeen = YES;
        @try {
            ((void (*)(id, SEL, id, id))objc_msgSend)(context.markSeenTarget, @selector(reportSeenItem:sectionController:), item, context.sectionController);
        } @catch (NSException *exception) {
            SPKLog(@"Stories", @"Could not mark an earlier story as seen: %@", exception.reason);
        } @finally {
            SPKForceMarkStoryAsSeen = NO;
            SPKForcedStorySeenMediaPK = nil;
        }
    }
    return YES;
}

// The next story must be started by hand.
static void SPKStoryResumeAfterAdvance(id sectionController) {
    SEL resumeSelector = NSSelectorFromString(@"tryResumePlaybackWithReason:");
    if (![sectionController respondsToSelector:resumeSelector])
        return;
    __weak id weakSectionController = sectionController;
    void (^resume)(BOOL) = ^(BOOL onlyIfStalled) {
        id strongSectionController = weakSectionController;
        if (!strongSectionController || UIApplication.sharedApplication.applicationState != UIApplicationStateActive)
            return;
        // The next person starts alone.
        SPKStoryContext *activeContext = SPKStoryContextFromOverlay(SPKStoryActiveOverlay());
        if (activeContext.sectionController != strongSectionController)
            return;
        if (onlyIfStalled && [strongSectionController respondsToSelector:@selector(isPlaying)] &&
            ((BOOL (*)(id, SEL))objc_msgSend)(strongSectionController, @selector(isPlaying)))
            return;
        @try {
            ((void (*)(id, SEL, long long))objc_msgSend)(strongSectionController, resumeSelector, 0);
        } @catch (NSException *exception) {
            SPKLog(@"Stories", @"Could not resume after advancing: %@", exception.reason);
        }
    };
    dispatch_async(dispatch_get_main_queue(), ^{
        resume(NO);
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        resume(YES);
    });
}

void SPKStoryAdvanceContextIfNeeded(SPKStoryContext *context, NSString *advancePrefKey) {
    if (!context || advancePrefKey.length == 0 || ![SPKUtils getBoolPref:advancePrefKey])
        return;
    id sectionController = context.sectionController;
    if (!sectionController)
        return;
    SPKForceStoryAutoAdvance = YES;
    SEL advanceSelector = NSSelectorFromString(@"advanceToNextItemWithNavigationAction:");
    if ([sectionController respondsToSelector:advanceSelector]) {
        ((void (*)(id, SEL, NSInteger))objc_msgSend)(sectionController, advanceSelector, 1);
    } else {
        SEL endSelector = NSSelectorFromString(@"storyPlayerMediaViewDidPlayToEnd:");
        if ([sectionController respondsToSelector:endSelector]) {
            id mediaView = [SPKUtils getIvarForObj:sectionController name:"_mediaView"] ?: [SPKUtils getIvarForObj:context.overlayView name:"_mediaView"];
            ((void (*)(id, SEL, id))objc_msgSend)(sectionController, endSelector, mediaView);
        }
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        SPKForceStoryAutoAdvance = NO;
    });
    SPKStoryResumeAfterAdvance(sectionController);
}

NSString *SPKStoryUsernameForContext(SPKStoryContext *context) {
    return context.username ?: SPKUsernameFromMediaObject(context.media);
}

NSString *SPKStoryFullNameForContext(SPKStoryContext *context) {
    return context.fullName ?: SPKStoryFullNameFromMediaObject(context.media);
}

NSString *SPKStoryReelPKForContext(SPKStoryContext *context) {
    id viewModel = SPKStoryFirstObjectForSelectors(context.sectionController, @[ @"viewModel" ]);
    NSString *reelPK = SPKStringFromValue(SPKObjectForSelector(viewModel, @"reelPK"));
    if (reelPK.length == 0) {
        viewModel = SPKStoryFirstObjectForSelectors(context.viewerController, @[ @"currentViewModel" ]);
        reelPK = SPKStringFromValue(SPKObjectForSelector(viewModel, @"reelPK"));
    }
    return reelPK.length > 0 ? reelPK : nil;
}

BOOL SPKStoryReelPKIsHighlight(NSString *reelPK) {
    return [reelPK hasPrefix:@"highlight:"];
}

// A highlight has its own kind of link.
NSURL *SPKStoryHighlightURLForReelPK(NSString *reelPK, NSString *mediaPK) {
    if (!SPKStoryReelPKIsHighlight(reelPK))
        return nil;
    NSString *token = [[reelPK dataUsingEncoding:NSUTF8StringEncoding] base64EncodedStringWithOptions:0];
    if (token.length == 0)
        return nil;
    NSURLComponents *components = [NSURLComponents componentsWithString:@"https://www.instagram.com"];
    components.path = [NSString stringWithFormat:@"/s/%@/", token];
    NSString *bareMediaPK = [mediaPK componentsSeparatedByString:@"_"].firstObject;
    if (bareMediaPK.length > 0)
        components.queryItems = @[ [NSURLQueryItem queryItemWithName:@"story_media_id" value:bareMediaPK] ];
    return components.URL;
}

NSURL *SPKStoryURLForContext(SPKStoryContext *context) {
    // The same story can come from two places.
    NSURL *highlightURL = SPKStoryHighlightURLForReelPK(SPKStoryReelPKForContext(context), SPKStoryMediaID(context.media));
    if (highlightURL)
        return highlightURL;
    return context.storyURL ?: SPKStoryURLForMedia(context.media);
}

NSString *SPKStoryMediaIdentifierForContext(SPKStoryContext *context) {
    return SPKStoryMediaID(context.media);
}

static NSString *SPKStoryManualSeenListKey(BOOL manualSeenEnabled) {
    // One list for each mode.
    return manualSeenEnabled ? @"stories_manual_seen_excluded" : @"stories_manual_seen_included";
}

static NSString *SPKStoryNormalizeUsername(NSString *username);

static NSString *SPKStoryCleanDisplayName(NSString *name, NSString *username) {
    NSString *cleanName = [SPKStringFromValue(name) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSString *cleanUsername = SPKStoryNormalizeUsername(username);
    if (cleanName.length == 0)
        return nil;
    if ([SPKStoryNormalizeUsername(cleanName) isEqualToString:cleanUsername])
        return nil;
    if ([[cleanName stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"@"]] caseInsensitiveCompare:cleanUsername] == NSOrderedSame)
        return nil;
    return cleanName;
}

static NSDictionary<NSString *, NSString *> *SPKStoryManualSeenUserNameCache(void) {
    id storedValue = SPKPreferenceObjectForKey(kSPKStoryManualSeenUserNamesKey);
    NSDictionary *stored = [storedValue isKindOfClass:[NSDictionary class]] ? storedValue : nil;
    return [stored isKindOfClass:[NSDictionary class]] ? stored : @{};
}

static NSString *SPKStoryCachedManualSeenUserName(NSString *username) {
    NSString *normalized = SPKStoryNormalizeUsername(username);
    if (normalized.length == 0)
        return nil;
    return SPKStoryCleanDisplayName(SPKStoryManualSeenUserNameCache()[normalized], normalized);
}

static void SPKStoryRememberManualSeenUserName(NSString *username, NSString *fullName) {
    NSString *normalized = SPKStoryNormalizeUsername(username);
    NSString *cleanName = SPKStoryCleanDisplayName(fullName, normalized);
    if (normalized.length == 0 || cleanName.length == 0)
        return;

    NSMutableDictionary *names = [SPKStoryManualSeenUserNameCache() mutableCopy];
    names[normalized] = cleanName;
    SPKPreferenceSetObject(names.copy, kSPKStoryManualSeenUserNamesKey);
}

static void SPKStoryResolveAndRememberManualSeenUserName(NSString *username, void (^completion)(void)) {
    NSString *normalized = SPKStoryNormalizeUsername(username);
    if (normalized.length == 0) {
        if (completion)
            completion();
        return;
    }
    if (SPKStoryCachedManualSeenUserName(normalized).length > 0) {
        if (completion)
            completion();
        return;
    }

    [SPKInstagramAPI resolveUserForUsername:normalized
                                 completion:^(NSDictionary *user, NSError *error) {
                                    if ([user isKindOfClass:[NSDictionary class]] && !error) {
                                        NSString *resolvedUsername = SPKStringFromValue(user[@"username"]) ?: normalized;
                                        NSString *fullName = SPKStringFromValue(user[@"full_name"] ?: user[@"fullName"]);
                                        SPKStoryRememberManualSeenUserName(resolvedUsername, fullName);
                                    } 
                                    if (completion)
                                        completion();
                                }];
}

static NSString *SPKStoryFullNameFromUserObject(id user) {
    if (!user)
        return nil;
    for (NSString *selectorName in @[ @"fullName", @"full_name", @"displayName", @"name" ]) {
        NSString *name = SPKStringFromValue(SPKStoryFirstObjectForSelectors(user, @[ selectorName ]));
        if (name.length > 0)
            return name;
    }
    return nil;
}

static NSString *SPKStoryFullNameFromMediaObject(id media) {
    if (!media)
        return nil;

    NSString *name = SPKStoryFullNameFromUserObject(media);
    if (name.length > 0)
        return name;

    for (NSString *userSelector in @[ @"user", @"owner", @"author", @"sender", @"fromUser" ]) {
        id user = SPKStoryFirstObjectForSelectors(media, @[ userSelector ]);
        name = SPKStoryFullNameFromUserObject(user);
        if (name.length > 0)
            return name;
    }

    for (NSString *nestedSelector in @[ @"media", @"item", @"storyItem", @"reelShare", @"currentStoryItem", @"currentItem" ]) {
        id nested = SPKStoryFirstObjectForSelectors(media, @[ nestedSelector ]);
        if (!nested || nested == media)
            continue;
        name = SPKStoryFullNameFromMediaObject(nested);
        if (name.length > 0)
            return name;
    }

    return nil;
}

static id SPKStoryUserFromMediaObject(id media) {
    if (!media)
        return nil;
    Class userClass = NSClassFromString(@"IGUser");
    if (userClass && [media isKindOfClass:userClass]) {
        return media;
    }
    for (NSString *userSelector in @[ @"user", @"owner", @"author", @"sender", @"fromUser" ]) {
        id user = SPKStoryFirstObjectForSelectors(media, @[ userSelector ]);
        if (user)
            return user;
    }
    for (NSString *nestedSelector in @[ @"media", @"item", @"storyItem", @"currentStoryItem", @"currentItem" ]) {
        id nested = SPKStoryFirstObjectForSelectors(media, @[ nestedSelector ]);
        if (!nested || nested == media)
            continue;
        id user = SPKStoryUserFromMediaObject(nested);
        if (user)
            return user;
    }
    return nil;
}

NSString *SPKStoryUserPKFromMediaObject(id media) {
    id user = SPKStoryUserFromMediaObject(media);
    return user ? [SPKUtils pkFromIGUser:user] : nil;
}

static NSString *SPKStoryNormalizeUsername(NSString *username) {
    NSString *trimmed = [[username ?: @"" stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] lowercaseString];
    if ([trimmed hasPrefix:@"@"])
        trimmed = [trimmed substringFromIndex:1];
    return trimmed;
}

static NSArray<NSDictionary *> *SPKStoryManualSeenUserListFromRawValue(id rawStored) {
    if (![rawStored isKindOfClass:[NSArray class]])
        return @[];

    NSMutableArray<NSDictionary *> *users = [NSMutableArray array];
    NSMutableSet<NSString *> *seenPks = [NSMutableSet set];

    for (id value in (NSArray *)rawStored) {
        if ([value isKindOfClass:[NSDictionary class]]) {
            NSDictionary *dict = (NSDictionary *)value;
            NSString *pk = SPKStringFromValue(dict[@"pk"]);
            NSString *username = SPKStoryNormalizeUsername(dict[@"username"]);

            if (pk.length > 0) {
                if ([seenPks containsObject:pk])
                    continue;
                [seenPks addObject:pk];
            } else {
                continue;
            }

            NSMutableDictionary *entry = [dict mutableCopy];
            if (username.length > 0)
                entry[@"username"] = username;
            if (!entry[@"fullName"])
                entry[@"fullName"] = @"";
            [users addObject:entry.copy];
        }
    }
    return users.copy;
}

NSArray *SPKStoryManualSeenUserList(BOOL manualSeenEnabled) {
    NSString *key = SPKStoryManualSeenListKey(manualSeenEnabled);
    id rawStored = SPKPreferenceObjectForKey(key);
    return SPKStoryManualSeenUserListFromRawValue(rawStored);
}

void SPKStorySetManualSeenUserList(NSArray *users, BOOL manualSeenEnabled) {
    NSArray *normalized = SPKStoryManualSeenUserListFromRawValue(users);
    SPKPreferenceSetObject(normalized, SPKStoryManualSeenListKey(manualSeenEnabled));
    // The first person of this list turns the feature on, without a restart.
    if (!manualSeenEnabled && normalized.count == 1)
        dispatch_async(dispatch_get_main_queue(), ^{
            SPKInstallEnabledFeatureHooks();
        });
}

BOOL SPKStoryManualSeenListContainsUser(NSString *pk, BOOL manualSeenEnabled) {
    if (pk.length == 0)
        return NO;
    NSArray<NSDictionary *> *users = SPKStoryManualSeenUserList(manualSeenEnabled);
    for (NSDictionary *user in users) {
        NSString *userPk = user[@"pk"];
        if (userPk.length > 0 && [pk isEqualToString:userPk]) {
            return YES;
        }
    }
    return NO;
}

// Ends with the viewer.
static __weak UIViewController *SPKStorySeenReceiptsSessionViewer = nil;

BOOL SPKStoryManualSeenEnabled(void) {
    NSString *mode = [SPKUtils getStringPref:@"stories_manual_seen_mode"];
    return [mode isEqualToString:@"tap"] || [mode isEqualToString:@"toggle"];
}

BOOL SPKStoryEyeButtonTogglesSeenReceipts(void) {
    return [[SPKUtils getStringPref:@"stories_manual_seen_mode"] isEqualToString:@"toggle"];
}

BOOL SPKStorySeenReceiptsSessionEnabled(void) {
    return SPKStorySeenReceiptsSessionViewer != nil && SPKStoryEyeButtonTogglesSeenReceipts();
}

void SPKStorySetSeenReceiptsSessionViewer(UIViewController *viewer) {
    SPKStorySeenReceiptsSessionViewer = viewer;
}

void SPKStoryEndSeenReceiptsSessionForViewer(UIViewController *viewer) {
    if (viewer && SPKStorySeenReceiptsSessionViewer == viewer)
        SPKStorySeenReceiptsSessionViewer = nil;
}

BOOL SPKStoryManualSeenAppliesToContext(SPKStoryContext *context) {
    BOOL manualSeenEnabled = SPKStoryManualSeenEnabled();
    NSString *pk = SPKStoryUserPKFromMediaObject(context.media);
    BOOL listed = SPKStoryManualSeenListContainsUser(pk, manualSeenEnabled);
    return manualSeenEnabled ? !listed : listed;
}

static void SPKStoryEnrichManualSeenUserEntryIfNeeded(NSDictionary *entry, BOOL manualSeenEnabled) {
    NSString *pk = SPKStringFromValue(entry[@"pk"]);
    NSString *username = SPKStringFromValue(entry[@"username"]);
    NSString *profilePicUrl = SPKStringFromValue(entry[@"profilePicUrl"]);
    if (pk.length == 0 || username.length == 0)
        return;
    if (profilePicUrl.length > 0)
        return; // already complete

    [SPKInstagramAPI resolveUserForUsername:username
                                 completion:^(NSDictionary *resolvedUser, NSError *error) {
                                    if (![resolvedUser isKindOfClass:[NSDictionary class]] || error) {
                                        return;
                                    }

                                    NSString *resolvedUsername = SPKStringFromValue(resolvedUser[@"username"]) ?: username;
                                    NSString *fullName = SPKStoryCleanDisplayName(SPKStringFromValue(resolvedUser[@"full_name"] ?: resolvedUser[@"fullName"]), resolvedUsername) ?: SPKStringFromValue(entry[@"fullName"]) ?
                                                                                                                                                                                                                           : @"";
                                    NSString *profilePic = SPKStringFromValue(resolvedUser[@"profile_pic_url"] ?: resolvedUser[@"profile_pic_url_hd"]);
                                    if (profilePic.length == 0)
                                        return;

                                    dispatch_async(dispatch_get_main_queue(), ^{
                                        NSArray *users = SPKStoryManualSeenUserList(manualSeenEnabled);
                                        NSMutableArray *newUsers = [users mutableCopy];
                                        for (NSUInteger i = 0; i < newUsers.count; i++) {
                                            NSDictionary *u = newUsers[i];
                                            if ([u[@"pk"] isEqualToString:pk]) {
                                                NSMutableDictionary *mutU = [u mutableCopy];
                                                mutU[@"username"] = resolvedUsername;
                                                mutU[@"fullName"] = fullName;
                                                mutU[@"profilePicUrl"] = profilePic;
                                                newUsers[i] = mutU.copy;
                                                break;
                                            }
                                        }
                                        SPKStorySetManualSeenUserList(newUsers.copy, manualSeenEnabled);
                                    });
                                }];
}

void SPKStoryToggleUserForCurrentManualSeenMode(NSString *pk, NSString *username, NSString *fullName, NSString *profilePicUrl) {
    if (pk.length == 0)
        return;
    BOOL manualSeenEnabled = SPKStoryManualSeenEnabled();
    NSString *normalized = SPKStoryNormalizeUsername(username);

    NSArray<NSDictionary *> *users = SPKStoryManualSeenUserList(manualSeenEnabled);
    NSMutableArray<NSDictionary *> *newUsers = [users mutableCopy];

    NSInteger existingIndex = -1;
    for (NSInteger idx = 0; idx < (NSInteger)newUsers.count; idx++) {
        NSDictionary *user = newUsers[idx];
        NSString *userPk = user[@"pk"];
        if (userPk.length > 0 && [pk isEqualToString:userPk]) {
            existingIndex = idx;
            break;
        }
    }

    if (existingIndex >= 0) {
        [newUsers removeObjectAtIndex:existingIndex];
    } else {
        NSMutableDictionary *entry = [NSMutableDictionary dictionary];
        entry[@"pk"] = pk;
        if (username.length > 0)
            entry[@"username"] = normalized;
        entry[@"fullName"] = fullName ?: @"";
        if (profilePicUrl.length > 0)
            entry[@"profilePicUrl"] = profilePicUrl;
        entry[@"addedAt"] = @([[NSDate date] timeIntervalSince1970]);
        [newUsers addObject:entry.copy];
        [newUsers sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
            NSString *aName = a[@"username"] ?: @"";
            NSString *bName = b[@"username"] ?: @"";
            return [aName localizedCaseInsensitiveCompare:bName];
        }];
        SPKStoryEnrichManualSeenUserEntryIfNeeded(entry.copy, manualSeenEnabled);
    }
    SPKStorySetManualSeenUserList(newUsers.copy, manualSeenEnabled);
}

NSString *SPKStoryManualSeenListTitle(BOOL manualSeenEnabled) {
    return manualSeenEnabled ? @"Excluded people" : @"Included people";
}

static NSString *SPKStoryManualSeenListModeTitle(BOOL manualSeenEnabled) {
    return manualSeenEnabled ? @"Excluded" : @"Included";
}

static NSString *SPKStoryManualSeenListHelpText(BOOL manualSeenEnabled) {
    return manualSeenEnabled
               ? @"These people always see that you watched their stories."
               : @"Only these people don't see that you watched, until you mark their story as seen.";
}

#pragma mark - Manual-seen users list

@interface SPKStoryManualSeenUsersViewController : SPKUserListViewController
@property (nonatomic, assign) BOOL manualSeenEnabled;
@end

@implementation SPKStoryManualSeenUsersViewController

- (instancetype)init {
    if ((self = [super init])) {
        _manualSeenEnabled = SPKStoryManualSeenEnabled();
        self.title = SPKStoryManualSeenListTitle(_manualSeenEnabled);
        self.showsAddButton = YES;
        self.infoText = SPKStoryManualSeenListHelpText(_manualSeenEnabled);
        self.emptyTitle = @"No one yet";
        self.emptySubtitle = _manualSeenEnabled
                                 ? @"Add the people who should always see that you watched their stories."
                                 : @"Add the people who should not see that you watched, until you tap the eye button.";
    }
    return self;
}

- (NSArray<SPKUserListItem *> *)buildItems {
    NSArray<NSDictionary *> *users = SPKStoryManualSeenUserList(self.manualSeenEnabled);
    NSMutableArray<SPKUserListItem *> *items = [NSMutableArray array];
    for (NSDictionary *entry in users) {
        NSString *username = entry[@"username"];
        NSString *fullName = entry[@"fullName"];
        if (fullName.length == 0)
            fullName = SPKStoryCachedManualSeenUserName(username);

        NSString *pk = [entry[@"pk"] isKindOfClass:[NSString class]] ? entry[@"pk"] : nil;
        NSString *profilePicUrl = entry[@"profilePicUrl"];
        if (profilePicUrl.length == 0 && pk.length)
            profilePicUrl = spkDirectUserResolverProfilePicURLStringForPK(pk);

        SPKUserListItem *item = [SPKUserListItem new];
        item.pk = pk;
        item.title = username.length ? [@"@" stringByAppendingString:username] : @"Unknown user";
        item.subtitle = fullName.length ? fullName : nil;
        item.avatarURLString = profilePicUrl;
        item.representedObject = entry;
        [items addObject:item];
    }
    return items;
}

- (void)listDidUpdateItemCount:(NSUInteger)count {
    self.title = [NSString stringWithFormat:@"%lu %@", (unsigned long)count, SPKStoryManualSeenListModeTitle(self.manualSeenEnabled)];
}

- (void)didDeleteItem:(SPKUserListItem *)item {
    NSDictionary *entry = item.representedObject;
    NSString *pk = [entry[@"pk"] isKindOfClass:[NSString class]] ? entry[@"pk"] : nil;
    if (pk.length == 0)
        return;
    NSString *username = entry[@"username"];

    NSMutableArray<NSDictionary *> *users = [SPKStoryManualSeenUserList(self.manualSeenEnabled) mutableCopy];
    for (NSUInteger idx = 0; idx < users.count; idx++) {
        if ([users[idx][@"pk"] isEqualToString:pk]) {
            [users removeObjectAtIndex:idx];
            break;
        }
    }
    SPKStorySetManualSeenUserList(users, self.manualSeenEnabled);
    SPKNotify(kSPKNotificationStorySeenUserRule,
              [NSString stringWithFormat:@"Removed @%@", username],
              SPKStoryManualSeenListTitle(self.manualSeenEnabled),
              @"user_unfollow",
              SPKNotificationToneSuccess);
    [self reloadItems];
}

- (void)presentError:(NSString *)message {
    [SPKDialog presentFromController:self
                                                  title:@"Could not add this person"
                                                message:message
                                                actions:@[ [SPKDialogAction actionWithTitle:@"OK" style:SPKDialogActionStyleCancel handler:nil] ]];
}

- (void)didTapAdd {
    __weak typeof(self) weakSelf = self;
    [SPKDialog presentTextInputFromController:self
                                                           title:@"Add someone"
                                                         message:@"Enter the Instagram username to add."
                                                     placeholder:@"username"
                                                     initialText:nil
                                                 autocapitalized:NO
                                                    confirmTitle:@"Search"
                                                     cancelTitle:@"Cancel"
                                                    confirmStyle:SPKDialogActionStyleDefault
                                                    confirmBlock:^(NSString *text) {
                                                        [weakSelf lookupUsername:text];
                                                    }
                                                     cancelBlock:nil];
}

- (void)lookupUsername:(NSString *)rawUsername {
    NSString *username = [SPKUtils usernameFromUserInput:rawUsername];
    if (username.length == 0) {
        [self presentError:@"Invalid username"];
        return;
    }

    __weak typeof(self) weakSelf = self;
    [SPKInstagramAPI resolveUserForUsername:username
                                  completion:^(NSDictionary *user, NSError *error) {
                                      __strong typeof(weakSelf) strongSelf = weakSelf;
                                      if (!strongSelf)
                                          return;
                                      if (![user isKindOfClass:[NSDictionary class]] || error) {
                                          [strongSelf presentError:[NSString stringWithFormat:@"User '%@' was not found.", username]];
                                          return;
                                      }
                                      NSString *pk = SPKStringFromValue(user[@"pk"] ?: user[@"id"]);
                                      NSString *resolvedUsername = SPKStringFromValue(user[@"username"]) ?: username;
                                      NSString *fullName = SPKStringFromValue(user[@"full_name"] ?: user[@"fullName"]) ?: @"";
                                      NSString *profilePicUrl = SPKStringFromValue(user[@"profile_pic_url"] ?: user[@"profile_pic_url_hd"]);
                                      if (pk.length == 0) {
                                          [strongSelf presentError:@"Instagram did not find this account."];
                                          return;
                                      }

                                      NSString *message = fullName.length > 0
                                                              ? [NSString stringWithFormat:@"@%@ (%@)", resolvedUsername, fullName]
                                                              : [@"@" stringByAppendingString:resolvedUsername];

                                      [SPKDialog presentFromController:strongSelf
                                                                                    title:@"Add to list"
                                                                                  message:message
                                                                                  actions:@[
                                                                                      [SPKDialogAction actionWithTitle:@"Cancel"
                                                                                                                  style:SPKDialogActionStyleCancel
                                                                                                                handler:nil],
                                                                                      [SPKDialogAction actionWithTitle:@"Add"
                                                                                                                  style:SPKDialogActionStyleDefault
                                                                                                                handler:^{
                                                                                                                    [strongSelf addResolvedUserPK:pk username:resolvedUsername fullName:fullName profilePicUrl:profilePicUrl];
                                                                                                                }],
                                                                                  ]];
                                  }];
}

- (void)addResolvedUserPK:(NSString *)pk username:(NSString *)username fullName:(NSString *)fullName profilePicUrl:(NSString *)profilePicUrl {
    NSMutableArray<NSDictionary *> *users = [SPKStoryManualSeenUserList(self.manualSeenEnabled) mutableCopy];
    for (NSDictionary *u in users) {
        if ([u[@"pk"] isEqualToString:pk] || [u[@"username"] isEqualToString:username])
            return; // already there
    }
    NSMutableDictionary *entry = [NSMutableDictionary dictionary];
    entry[@"pk"] = pk;
    entry[@"username"] = username;
    entry[@"fullName"] = fullName ?: @"";
    if (profilePicUrl.length > 0)
        entry[@"profilePicUrl"] = profilePicUrl;
    entry[@"addedAt"] = @([[NSDate date] timeIntervalSince1970]);
    [users addObject:entry.copy];
    [users sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [(a[@"username"] ?: @"") localizedCaseInsensitiveCompare:(b[@"username"] ?: @"")];
    }];
    SPKStorySetManualSeenUserList(users, self.manualSeenEnabled);
    SPKNotify(kSPKNotificationStorySeenUserRule,
              [NSString stringWithFormat:@"Added @%@", username],
              SPKStoryManualSeenListTitle(self.manualSeenEnabled),
              @"user_follow",
              SPKNotificationToneSuccess);
    [self reloadItems];
}

@end

UIViewController *SPKStoryManualSeenListViewController(void) {
    return [[SPKStoryManualSeenUsersViewController alloc] init];
}

static BOOL SPKStoryCurrentUserRuleState(SPKStoryContext *context, NSString **outUsername, NSString **outListTitle, BOOL *outListed, BOOL *outManualSeenEnabled) {
    NSString *username = SPKStoryUsernameForContext(context);
    if (username.length == 0)
        return NO;

    BOOL manualSeenEnabled = SPKStoryManualSeenEnabled();
    NSString *pk = SPKStoryUserPKFromMediaObject(context.media);
    BOOL listed = SPKStoryManualSeenListContainsUser(pk, manualSeenEnabled);
    NSString *listTitle = SPKStoryManualSeenListTitle(manualSeenEnabled);

    if (outUsername)
        *outUsername = username;
    if (outListTitle)
        *outListTitle = listTitle;
    if (outListed)
        *outListed = listed;
    if (outManualSeenEnabled)
        *outManualSeenEnabled = manualSeenEnabled;
    return YES;
}

NSString *SPKStoryCurrentUserRuleActionTitle(SPKStoryContext *context) {
    NSString *username = nil;
    if (!SPKStoryCurrentUserRuleState(context, &username, NULL, NULL, NULL))
        return nil;
    BOOL applies = SPKStoryManualSeenAppliesToContext(context);
    return applies ? @"Mark stories as seen" : @"Stop marking stories";
}

NSString *SPKStoryCurrentUserRuleConfirmationTitle(SPKStoryContext *context) {
    NSString *username = nil;
    if (!SPKStoryCurrentUserRuleState(context, &username, NULL, NULL, NULL))
        return nil;
    BOOL applies = SPKStoryManualSeenAppliesToContext(context);
    return applies ? @"Mark stories as seen" : @"Stop marking stories";
}

NSString *SPKStoryCurrentUserRuleConfirmationMessage(SPKStoryContext *context) {
    NSString *username = nil;
    if (!SPKStoryCurrentUserRuleState(context, &username, NULL, NULL, NULL))
        return nil;
    BOOL applies = SPKStoryManualSeenAppliesToContext(context);
    return applies
               ? [NSString stringWithFormat:@"Stories from @%@ are marked as seen from now on.", username]
               : [NSString stringWithFormat:@"Stories from @%@ stop being marked as seen.", username];
}

void SPKStoryToggleUserRuleForPK(NSString *pk, NSString *username, NSString *fullName, NSString *profilePicUrl) {
    if (pk.length == 0)
        return;
    BOOL manualSeenEnabled = SPKStoryManualSeenEnabled();
    BOOL listed = SPKStoryManualSeenListContainsUser(pk, manualSeenEnabled);
    SPKStoryToggleUserForCurrentManualSeenMode(pk, username, fullName, profilePicUrl);
    if (!listed) {
        if (username.length > 0 && fullName.length > 0) {
            SPKStoryRememberManualSeenUserName(username, fullName);
        }
        if (username.length > 0 && SPKStoryCleanDisplayName(fullName, username).length == 0) {
            SPKStoryResolveAndRememberManualSeenUserName(username, nil);
        }
    }
}

BOOL SPKStoryToggleCurrentUserRule(SPKStoryContext *context, NSString **notificationTitle, NSString **notificationSubtitle) {
    NSString *username = nil;
    NSString *listTitle = nil;
    BOOL listed = NO;
    BOOL manualSeenEnabled = NO;
    if (!SPKStoryCurrentUserRuleState(context, &username, &listTitle, &listed, &manualSeenEnabled))
        return NO;

    BOOL applies = SPKStoryManualSeenAppliesToContext(context);

    id user = SPKStoryUserFromMediaObject(context.media);
    NSString *pk = SPKStoryUserPKFromMediaObject(context.media);
    if (pk.length == 0) {
        pk = spkDirectUserResolverPKFromUser(user);
    }
    NSString *fullName = SPKStoryFullNameForContext(context);

    NSString *profilePicUrl = spkDirectUserResolverProfilePicURLStringForPK(pk);
    if (profilePicUrl.length == 0) {
        profilePicUrl = spkDirectUserResolverProfilePicURLStringFromUser(user);
    }

    SPKStoryToggleUserRuleForPK(pk, username, fullName, profilePicUrl);

    if (notificationTitle) {
        *notificationTitle = applies
                                 ? [NSString stringWithFormat:@"Stories seen on for @%@", username]
                                 : [NSString stringWithFormat:@"Stories seen off for @%@", username];
    }
    if (notificationSubtitle)
        *notificationSubtitle = listTitle;
    return YES;
}
