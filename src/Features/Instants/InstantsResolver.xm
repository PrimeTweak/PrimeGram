#import <AVFoundation/AVFoundation.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <substrate.h>

#import "../../Shared/ActionButton/ActionButtonCore.h"
#import "../../Shared/ActionButton/ActionButtonLookupUtils.h"
#import "../../Shared/Account/SPKAccountManager.h"
#import "../../Utils.h"
#import "InstantsManualSeen.h"
#import "InstantsResolver.h"

// MARK: - Model Implementations

@implementation SPKInstantsResolvedSnap
- (NSURL *)url {
    return self.sparkleMediaURL;
}
- (NSURL *)imageURL {
    return self.sparklePhotoURL ?: self.sparkleMediaURL;
}
- (NSURL *)videoURL {
    return self.sparkleVideoURL;
}
- (NSDate *)takenAt {
    return self.importPostedDate;
}
- (id)media {
    return self.backingMedia;
}
@end

@implementation SPKInstantsResolverResult
@end

// MARK: - Service Cache Module

static NSArray *sCachedTimeOrderedSnaps = nil;
static NSArray *sCachedPeekPreviewSnaps = nil;

/// The last lists of the visit. Instagram removes an Instant from them when it comes on screen,
/// so the missing one is the current one.
static NSArray *sObservedTimeOrderedSnaps = nil;
static NSArray *sObservedPeekPreviewSnaps = nil;
static id sTrackedActiveMedia = nil;
/// The Instant that follows the current one, to know its place when it was removed too early.
static NSString *sTrackedActiveSuccessorKey = nil;
static BOOL sConsumptionSessionActive = NO;
/// Changes with each visit, so a late check cannot clear the next one.
static uint64_t sConsumptionSessionGeneration = 0;

/// Every Instant of the visit, in order. Instagram forgets them one by one; Expand and Download
/// all still need them.
static NSMutableArray *sSessionMedia = nil;
/// The Instants already read, in no special order.
static NSMutableArray<SPKInstantsResolvedSnap *> *sSessionResolvedSnaps = nil;
/// YES after a change of account, so the next visit starts from nothing.
static BOOL sAccountBoundaryPendingViewer = NO;

/// Instagram's Instants service, used to read its full list.
static id sQuickSnapServiceInstance = nil;

/// Finds it through the session.
static id SPKInstantsLocateQuickSnapService(void) {
    @try {
        SEL sharedQSSel = NSSelectorFromString(@"sharedQuickSnapService");
        // The session is found through the app's windows.
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class])
                continue;
            for (UIWindow *window in ((UIWindowScene *)scene).windows) {
                if (![window respondsToSelector:@selector(userSession)])
                    continue;
                id session = SPKKVCObject(window, @"userSession");
                if (!session)
                    continue;
                if ([session respondsToSelector:sharedQSSel]) {
                    id service = ((id (*)(id, SEL))objc_msgSend)(session, sharedQSSel);
                    if (service)
                        return service;
                }
            }
        }
    } @catch (__unused NSException *e) {
    }
    return nil;
}

static NSArray *SPKInstantsStoreSnapshot(void);
static NSArray *SPKInstantsUnionMediaLists(NSArray *primary, NSArray *secondary);
static NSSet<NSString *> *SPKInstantsIdentityKeysForMedia(id media);
static void SPKInstantsRegisterMediaList(NSArray *mediaList);
static NSInteger SPKInstantsFindSnapIndexByPK(NSArray<SPKInstantsResolvedSnap *> *snaps, NSString *pk);
static id SPKInstantsBackingObjectFromView(UIView *view, NSInteger depth);
static NSInteger SPKInstantsVisualActiveIndex(UIView *stackView, NSArray *currentImages);
static NSString *SPKInstantsMediaPKForObject(id object, NSInteger depth);
static UIView *SPKInstantsActiveSnapViewInWindow(UIView *viewInHierarchy);

/// The number of an Instant. The same one everywhere, or the same Instant would appear twice.
static NSString *SPKInstantsCacheMediaPK(id media) {
    return SPKInstantsMediaPKForObject(media, 0);
}

static NSString *SPKInstantsServiceObservationKey(id media) {
    NSString *pk = SPKInstantsCacheMediaPK(media);
    if (pk.length > 0)
        return [@"pk:" stringByAppendingString:pk];

    NSArray<NSString *> *identityKeys = [SPKInstantsIdentityKeysForMedia(media).allObjects
        sortedArrayUsingSelector:@selector(compare:)];
    NSString *identityKey = identityKeys.firstObject;
    return identityKey.length > 0 ? [@"cdn:" stringByAppendingString:identityKey] : nil;
}

static BOOL SPKInstantsServiceMediaIsVideo(id media);

static void SPKInstantsAppendSessionMedia(NSArray *mediaList) {
    if (!sConsumptionSessionActive || mediaList.count == 0)
        return;
    if (!sSessionMedia)
        sSessionMedia = [NSMutableArray array];

    // An Instant leaves the lists as it is shown, so it is noted here.
    SPKInstantsManualSeenNoteServiceMedia(mediaList);

    NSMutableDictionary<NSString *, NSNumber *> *knownIndexes =
        [NSMutableDictionary dictionaryWithCapacity:sSessionMedia.count];
    [sSessionMedia enumerateObjectsUsingBlock:^(id existing, NSUInteger idx, __unused BOOL *stop) {
        NSString *key = SPKInstantsServiceObservationKey(existing);
        if (key.length > 0 && !knownIndexes[key])
            knownIndexes[key] = @(idx);
    }];
    for (id media in mediaList) {
        NSString *key = SPKInstantsServiceObservationKey(media);
        NSNumber *knownIndex = key.length > 0 ? knownIndexes[key] : nil;
        if (knownIndex) {
            // The same Instant can come back with more details: the place stays, the object
            // changes.
            NSUInteger idx = knownIndex.unsignedIntegerValue;
            id existing = sSessionMedia[idx];
            if (existing != media && !SPKInstantsServiceMediaIsVideo(existing) &&
                SPKInstantsServiceMediaIsVideo(media)) {
                sSessionMedia[idx] = media;
            }
            continue;
        }
        if (key.length == 0 && [sSessionMedia containsObject:media])
            continue;
        if (key.length > 0)
            knownIndexes[key] = @(sSessionMedia.count);
        [sSessionMedia addObject:media];
    }
}

/// Adds an Instant that was missing: before the one that follows it, or first.
static void SPKInstantsInsertSessionMedia(id media, NSString *successorKey) {
    if (!sConsumptionSessionActive || !media)
        return;
    if (!sSessionMedia)
        sSessionMedia = [NSMutableArray array];

    SPKInstantsManualSeenNoteServiceMedia(@[ media ]);

    NSString *mediaKey = SPKInstantsServiceObservationKey(media);
    for (NSUInteger i = 0; i < sSessionMedia.count; i++) {
        id existing = sSessionMedia[i];
        NSString *existingKey = SPKInstantsServiceObservationKey(existing);
        if ((mediaKey.length > 0 && [existingKey isEqualToString:mediaKey]) ||
            (mediaKey.length == 0 && existing == media)) {
            // Already there, but this one may have the video.
            if (existing != media && !SPKInstantsServiceMediaIsVideo(existing) &&
                SPKInstantsServiceMediaIsVideo(media)) {
                sSessionMedia[i] = media;
            }
            return;
        }
    }

    NSUInteger insertionIndex = 0;
    if (successorKey.length > 0) {
        for (NSUInteger i = 0; i < sSessionMedia.count; i++) {
            NSString *existingKey = SPKInstantsServiceObservationKey(sSessionMedia[i]);
            if ([existingKey isEqualToString:successorKey]) {
                insertionIndex = i;
                break;
            }
        }
    }
    [sSessionMedia insertObject:media atIndex:insertionIndex];
}

/// The Instant that has just left the list is the one on screen. The order of the views cannot
/// tell, since it never changes.
static BOOL SPKInstantsObserveServiceList(NSArray *newList,
                                          NSArray *__strong *observedList,
                                          BOOL shouldTrackRemoval) {
    if (!newList || !observedList)
        return NO;

    NSArray *previousList = *observedList;
    *observedList = [newList copy];
    if (!sConsumptionSessionActive || previousList.count == 0)
        return NO;

    // The previous list is noted first: the current Instant is only there.
    SPKInstantsAppendSessionMedia(previousList);

    NSMutableSet<NSString *> *newKeys = [NSMutableSet setWithCapacity:newList.count];
    for (id media in newList) {
        NSString *key = SPKInstantsServiceObservationKey(media);
        if (key.length > 0)
            [newKeys addObject:key];
    }

    // When several left at once, the last one is on screen.
    id removedMedia = nil;
    NSUInteger removedIndex = NSNotFound;
    for (NSUInteger i = 0; i < previousList.count; i++) {
        id media = previousList[i];
        NSString *key = SPKInstantsServiceObservationKey(media);
        if (key.length == 0 || [newKeys containsObject:key])
            continue;
        removedMedia = media;
        removedIndex = i;
    }
    if (!removedMedia)
        return NO;

    if (!shouldTrackRemoval)
        return YES;

    sTrackedActiveMedia = removedMedia;
    sTrackedActiveSuccessorKey = nil;
    if (removedIndex != NSNotFound) {
        for (NSUInteger i = removedIndex + 1; i < previousList.count; i++) {
            NSString *key = SPKInstantsServiceObservationKey(previousList[i]);
            if (key.length > 0 && [newKeys containsObject:key]) {
                sTrackedActiveSuccessorKey = [key copy];
                break;
            }
        }
    }
    return YES;
}

/// Keeps the lists that have something. They become empty while the Instants are watched, and
/// an empty one must not erase the rest.
void SPKInstantsCacheServiceSnaps(id timeOrdered, id peekPreview) {
    BOOL hadMedia = (sCachedTimeOrderedSnaps.count > 0 || sCachedPeekPreviewSnaps.count > 0);
    NSArray *timeOrderedArr = SPKArrayFromCollection(timeOrdered);
    NSArray *peekPreviewArr = SPKArrayFromCollection(peekPreview);
    // An empty list still tells that the last Instant is on screen.
    BOOL trackedTimeOrderedRemoval = NO;
    if (timeOrdered != nil && timeOrderedArr) {
        trackedTimeOrderedRemoval = SPKInstantsObserveServiceList(timeOrderedArr,
                                                                  &sObservedTimeOrderedSnaps,
                                                                  YES);
    }
    if (peekPreview != nil && peekPreviewArr) {
        SPKInstantsObserveServiceList(peekPreviewArr,
                                      &sObservedPeekPreviewSnaps,
                                      !trackedTimeOrderedRemoval);
    }
    if (timeOrderedArr.count > 0) {
        sCachedTimeOrderedSnaps = timeOrderedArr;
        SPKInstantsRegisterMediaList(timeOrderedArr);
        SPKInstantsAppendSessionMedia(timeOrderedArr);
    }
    if (peekPreviewArr.count > 0) {
        sCachedPeekPreviewSnaps = peekPreviewArr;
        SPKInstantsRegisterMediaList(peekPreviewArr);
        SPKInstantsAppendSessionMedia(peekPreviewArr);
    }

    // The first Instants have arrived: the buttons at the top are placed again.
    BOOL hasMedia = (sCachedTimeOrderedSnaps.count > 0 || sCachedPeekPreviewSnaps.count > 0);
    if (!hadMedia && hasMedia) {
        dispatch_async(dispatch_get_main_queue(), ^{
            Class headerClass = objc_getClass("_TtC45IGQuickSnapNavigationV3HeaderButtonController39IGQuickSnapNavigationV3HeaderButtonView");
            if (!headerClass)
                return;
            for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
                if (![scene isKindOfClass:UIWindowScene.class])
                    continue;
                for (UIWindow *window in ((UIWindowScene *)scene).windows) {
                    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:window];
                    NSUInteger idx = 0;
                    while (idx < queue.count) {
                        UIView *view = queue[idx++];
                        if ([view isKindOfClass:headerClass]) {
                            [view setNeedsLayout];
                            [view layoutIfNeeded];
                        }
                        for (UIView *sub in view.subviews)
                            [queue addObject:sub];
                    }
                }
            }
        });
    }
}

#pragma mark - Seen-Media Registry

/// The Instants of this visit, by image name. Instagram forgets an Instant as soon as it is
/// shown, while it can still be saved or expanded. Cleared when the viewer closes.
static NSMutableDictionary<NSString *, id> *sMediaByIdentityKey = nil;
static const NSUInteger kSPKInstantsMediaRegistryLimit = 400;

/// The number of each Instant by image name, until the app closes. An Instant read from the
/// screen has no number, and would be saved twice without this.
static NSMutableDictionary<NSString *, NSString *> *sPKByIdentityKey = nil;

/// Notes every image name of these Instants.
static void SPKInstantsRegisterMediaList(NSArray *mediaList) {
    if (!mediaList.count)
        return;
    if (!sMediaByIdentityKey)
        sMediaByIdentityKey = [NSMutableDictionary dictionary];

    if (!sPKByIdentityKey)
        sPKByIdentityKey = [NSMutableDictionary dictionary];

    for (id media in mediaList) {
        NSString *pk = SPKInstantsMediaPKForObject(media, 0);
        for (NSString *key in SPKInstantsIdentityKeysForMedia(media)) {
            if (!sMediaByIdentityKey[key])
                sMediaByIdentityKey[key] = media;
            if (pk.length > 0 && !sPKByIdentityKey[key])
                sPKByIdentityKey[key] = pk;
        }
    }

    if (sPKByIdentityKey.count > kSPKInstantsMediaRegistryLimit * 4)
        [sPKByIdentityKey removeAllObjects];

    // Too many: starts again from nothing.
    if (sMediaByIdentityKey.count > kSPKInstantsMediaRegistryLimit) {
        [sMediaByIdentityKey removeAllObjects];
    }
}

/// The Instant with this image name, or nil.
static id SPKInstantsMediaForIdentityKey(NSString *key) {
    return key.length > 0 ? sMediaByIdentityKey[key] : nil;
}

/// The number of the Instant with this image name, or nil.
static NSString *SPKInstantsPKForIdentityKey(NSString *key) {
    return key.length > 0 ? sPKByIdentityKey[key] : nil;
}

/// At the end of a visit, or when the account changes.
static void SPKInstantsResetMediaRegistry(void) {
    [sMediaByIdentityKey removeAllObjects];
}

/// Both lists in one, without duplicates.
NSArray *SPKInstantsMergedMediaList(void) {
    NSArray *timeOrdered = sCachedTimeOrderedSnaps;
    NSArray *peekPreview = sCachedPeekPreviewSnaps;

    if (!timeOrdered.count && !peekPreview.count)
        return @[];
    if (!peekPreview.count)
        return timeOrdered ?: @[];
    if (!timeOrdered.count)
        return peekPreview ?: @[];

    // The main list first.
    NSMutableOrderedSet *seenPKs = [NSMutableOrderedSet orderedSet];
    NSMutableArray *merged = [NSMutableArray arrayWithCapacity:timeOrdered.count + peekPreview.count];

    for (id media in timeOrdered) {
        NSString *pk = SPKInstantsCacheMediaPK(media);
        if (pk.length > 0) {
            if ([seenPKs containsObject:pk])
                continue;
            [seenPKs addObject:pk];
        }
        [merged addObject:media];
    }

    for (id media in peekPreview) {
        NSString *pk = SPKInstantsCacheMediaPK(media);
        if (pk.length > 0) {
            if ([seenPKs containsObject:pk])
                continue;
            [seenPKs addObject:pk];
        }
        [merged addObject:media];
    }

    return [merged copy];
}

/// What Instagram still has to show, which can be nothing.
static NSArray *SPKInstantsCurrentServiceMediaList(void) {
    BOOL hasLiveObservation = (sObservedTimeOrderedSnaps != nil || sObservedPeekPreviewSnaps != nil);
    if (!hasLiveObservation)
        return SPKInstantsMergedMediaList();

    return SPKInstantsUnionMediaLists(sObservedTimeOrderedSnaps ?: @[],
                                      sObservedPeekPreviewSnaps ?: @[]);
}

#pragma mark - Media-to-Snap Conversion

/// Reads a value in every way Instagram allows.
static id SPKInstantsObjectIvarValue(id target, NSString *key) {
    if (!target || key.length == 0)
        return nil;
    Ivar ivar = class_getInstanceVariable(object_getClass(target), key.UTF8String);
    if (!ivar && ![key hasPrefix:@"_"]) {
        NSString *underscored = [@"_" stringByAppendingString:key];
        ivar = class_getInstanceVariable(object_getClass(target), underscored.UTF8String);
    }
    if (!ivar)
        return nil;
    const char *type = ivar_getTypeEncoding(ivar);
    if (!type || (type[0] != '@' && type[0] != '#'))
        return nil;
    id value = nil;
    @try {
        value = object_getIvar(target, ivar);
    } @catch (__unused NSException *e) {
    }
    return value && ![value isKindOfClass:NSNull.class] ? value : nil;
}

static id SPKInstantsSwiftIvarValue(id target, NSString *key) {
    if (!target || key.length == 0)
        return nil;
    for (NSString *candidateKey in @[ key, [@"_" stringByAppendingString:key] ]) {
        id value = nil;
        @try {
            value = [SPKUtils getIvarForObj:target name:candidateKey.UTF8String];
        }
        @catch (__unused NSException *e) {
            value = nil;
        }
        if (value && ![value isKindOfClass:NSNull.class])
            return value;
    }
    return nil;
}

/// Reads a whole number that Instagram gives no other access to.
static NSInteger SPKInstantsIntegerIvarValue(id target, NSString *key, NSInteger defaultValue) {
    if (!target || key.length == 0)
        return defaultValue;

    Ivar ivar = class_getInstanceVariable(object_getClass(target), key.UTF8String);
    if (!ivar && ![key hasPrefix:@"_"]) {
        NSString *underscored = [@"_" stringByAppendingString:key];
        ivar = class_getInstanceVariable(object_getClass(target), underscored.UTF8String);
    }
    if (!ivar)
        return defaultValue;

    const char *type = ivar_getTypeEncoding(ivar);
    if (!type)
        return defaultValue;

    ptrdiff_t offset = ivar_getOffset(ivar);
    const void *slot = (const void *)((const uint8_t *)(__bridge const void *)target + offset);
    switch (type[0]) {
        case 'q':
        case 'l':
            return (NSInteger)*(const int64_t *)slot;
        case 'Q':
        case 'L':
            return (NSInteger)*(const uint64_t *)slot;
        case 'i':
            return (NSInteger)*(const int32_t *)slot;
        case 'I':
            return (NSInteger)*(const uint32_t *)slot;
        default:
            return defaultValue;
    }
}

/// The first of these names that exists.
static id SPKInstantsObjectValue(id target, NSArray<NSString *> *keys) {
    if (!target)
        return nil;
    // A dictionary is read by key.
    if ([target isKindOfClass:NSDictionary.class]) {
        for (NSString *key in keys) {
            id value = ((NSDictionary *)target)[key];
            if (value && ![value isKindOfClass:NSNull.class])
                return value;
        }
        return nil;
    }
    for (NSString *key in keys) {
        id value = SPKObjectForSelector(target, key);
        if (!value)
            value = SPKInstantsSwiftIvarValue(target, key);
        if (!value)
            value = SPKInstantsObjectIvarValue(target, key);
        if (value && ![value isKindOfClass:NSNull.class])
            return value;
    }
    return nil;
}

static double SPKInstantsDoubleValue(id target, NSArray<NSString *> *keys) {
    id value = SPKInstantsObjectValue(target, keys);
    if ([value respondsToSelector:@selector(doubleValue)])
        return [value doubleValue];
    return 0.0;
}

static BOOL SPKInstantsURLLooksVideo(NSURL *url) {
    NSString *extension = url.pathExtension.lowercaseString ?: @"";
    return [@[ @"mp4", @"mov", @"m4v", @"webm", @"hevc", @"m3u8" ] containsObject:extension];
}

/// The address of the largest image.
static NSURL *SPKInstantsBestCandidateURL(id candidates) {
    NSArray *items = SPKArrayFromCollection(candidates);
    NSURL *bestURL = nil;
    NSInteger bestWidth = 0;
    for (id item in items) {
        NSURL *url = nil;
        NSInteger width = 0;
        if ([item isKindOfClass:NSDictionary.class]) {
            url = SPKURLFromValue(((NSDictionary *)item)[@"url"] ?: ((NSDictionary *)item)[@"urlString"]);
            width = [((NSDictionary *)item)[@"width"] integerValue];
        } else {
            url = SPKURLFromValue(SPKInstantsObjectValue(item, @[ @"url", @"urlString", @"uri" ]));
            id widthValue = SPKInstantsObjectValue(item, @[ @"width" ]);
            if ([widthValue respondsToSelector:@selector(integerValue)])
                width = [widthValue integerValue];
        }
        if (url && (!bestURL || width > bestWidth)) {
            bestURL = url;
            bestWidth = width;
        }
    }
    return bestURL;
}

#pragma mark - Typed IGMedia Fast Path

/// An Instant from the service is an ordinary post object.
static BOOL SPKInstantsIsServiceMedia(id object) {
    static Class mediaClass = Nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        mediaClass = NSClassFromString(@"IGMedia");
    });
    return mediaClass && [object isKindOfClass:mediaClass];
}

/// A video can be announced as a photo, so its files decide.
static BOOL SPKInstantsServiceMediaIsVideo(id media) {
    id type = SPKObjectForSelector(media, @"mediaType");
    if ([type respondsToSelector:@selector(integerValue)] && [type integerValue] == 2)
        return YES;
    id versions = SPKObjectForSelector(media, @"videoVersions");
    if ([versions respondsToSelector:@selector(count)] && [versions count] > 0)
        return YES;
    return NO;
}

static NSArray<NSString *> *SPKInstantsNestedKeys(void) {
    return @[
        @"asIGQuickSnapMedia", @"asMSHQuickSnapMedia", @"media", @"item", @"model",
        @"viewModel", @"quickSnapInfo", @"snap", @"asIGQuickSnapVideoFragment"
    ];
}

static NSURL *SPKInstantsVideoURLForObject(id object);
static NSURL *SPKInstantsPhotoURLForObject(id object);

/// Whether it is a video.
static BOOL SPKInstantsObjectLooksVideo(id object) {
    if (!object)
        return NO;
    if (SPKInstantsIsServiceMedia(object))
        return SPKInstantsServiceMediaIsVideo(object);

    NSString *mediaType = SPKStringFromValue(SPKInstantsObjectValue(object, @[ @"computedMediaType", @"mediaType", @"productType", @"type" ])).lowercaseString;
    if ([mediaType containsString:@"video"])
        return YES;
    if ([mediaType isEqualToString:@"2"])
        return YES;
    if (SPKInstantsDoubleValue(object, @[ @"videoDuration", @"duration" ]) > 0.0)
        return YES;
    if (SPKInstantsObjectValue(object, @[ @"videoVersions", @"video_versions" ]))
        return YES;

    // The video part of what Instagram's servers send.
    id videoFragment = SPKInstantsObjectValue(object, @[ @"asIGQuickSnapVideoFragment" ]);
    if (!videoFragment || videoFragment == object)
        return NO;
    return SPKInstantsVideoURLForObject(videoFragment) ||
           SPKInstantsDoubleValue(videoFragment, @[ @"videoDuration", @"duration" ]) > 0.0 ||
           SPKInstantsObjectValue(videoFragment, @[ @"videoVersions", @"video_versions" ]);
}

/// The address of the best video.
static NSURL *SPKInstantsVideoURLForObject(id object) {
    if (!object)
        return nil;
    if (SPKInstantsIsServiceMedia(object))
        return [SPKUtils getVideoUrlForMedia:object];

    NSURL *directURL = SPKURLFromValue(object);
    if (SPKInstantsURLLooksVideo(directURL))
        return directURL;

    NSURL *url = SPKURLFromValue(SPKInstantsObjectValue(object, @[ @"sparkleVideoURL", @"videoURL", @"videoUrl", @"video_url", @"playableURL", @"playableUrl", @"playable_url" ]));
    if (url)
        return url;

    id videoVersions = SPKInstantsObjectValue(object, @[ @"videoVersions", @"video_versions" ]);
    url = SPKInstantsBestCandidateURL(videoVersions);
    if (url)
        return url;

    id videoFragment = SPKInstantsObjectValue(object, @[ @"asIGQuickSnapVideoFragment" ]);
    if (videoFragment && videoFragment != object) {
        url = SPKInstantsVideoURLForObject(videoFragment);
        if (url)
            return url;
    }

    id nested = SPKInstantsObjectValue(object, SPKInstantsNestedKeys());
    if (nested && nested != object)
        return SPKInstantsVideoURLForObject(nested);

    return nil;
}

/// The address of the best photo.
static NSURL *SPKInstantsPhotoURLForObject(id object) {
    if (!object)
        return nil;
    if (SPKInstantsIsServiceMedia(object))
        return [SPKUtils getPhotoUrlForMedia:object];

    NSURL *directURL = SPKURLFromValue(object);
    if (directURL && !SPKInstantsURLLooksVideo(directURL))
        return directURL;

    NSURL *url = SPKURLFromValue(SPKInstantsObjectValue(object, @[ @"sparklePhotoURL", @"displayUri", @"mediaURLString", @"previewURLString", @"url", @"imageURL", @"imageUrl", @"thumbnailURL", @"squareCrop" ]));
    if (url && !SPKInstantsURLLooksVideo(url))
        return url;

    id imageVersions = SPKInstantsObjectValue(object, @[ @"imageVersions2", @"image_versions2", @"imageVersions" ]);
    id candidates = SPKInstantsObjectValue(imageVersions, @[ @"candidates" ]);
    url = SPKInstantsBestCandidateURL(candidates ?: imageVersions);
    if (url)
        return url;

    id mediaFragment = SPKInstantsObjectValue(object, @[ @"asIGQuickSnapMedia", @"asMSHQuickSnapMedia" ]);
    if (mediaFragment && mediaFragment != object) {
        url = SPKInstantsPhotoURLForObject(mediaFragment);
        if (url)
            return url;
    }

    id nested = SPKInstantsObjectValue(object, SPKInstantsNestedKeys());
    if (nested && nested != object)
        return SPKInstantsPhotoURLForObject(nested);

    return nil;
}

/// The number of the Instant.
static NSString *SPKInstantsMediaPKForObject(id object, NSInteger depth) {
    if (!object || depth > 3)
        return nil;
    // Both names give the same number here.
    if (SPKInstantsIsServiceMedia(object)) {
        for (NSString *key in @[ @"pk", @"graphQLID", @"mediaId" ]) {
            NSString *value = SPKStringFromValue(SPKObjectForSelector(object, key));
            if (value.length > 0)
                return value;
        }
        return nil;
    }
    for (NSString *key in @[ @"graphQLID", @"mediaId", @"mediaID", @"pk", @"mediaPk", @"id" ]) {
        NSString *value = SPKStringFromValue(SPKInstantsObjectValue(object, @[ key ]));
        if (value.length > 0)
            return value;
    }
    id nested = SPKInstantsObjectValue(object, SPKInstantsNestedKeys());
    if (nested && nested != object)
        return SPKInstantsMediaPKForObject(nested, depth + 1);
    return nil;
}

/// The date of the Instant.
static NSDate *SPKInstantsPostedDateForObject(id object, NSInteger depth) {
    if (!object || depth > 3)
        return nil;
    NSArray<NSString *> *dateKeys =
        SPKInstantsIsServiceMedia(object)
            ? @[ @"takenAt" ]
            : @[
                @"takenAt", @"taken_at", @"takenAtDate", @"device_timestamp", @"deviceTimestamp",
                @"created_at", @"createdAt", @"upload_time", @"uploadTime", @"published_time",
                @"publishedTime"
            ];
    for (NSString *key in dateKeys) {
        id value = SPKInstantsObjectValue(object, @[ key ]);
        if (!value)
            continue;
        if ([value isKindOfClass:NSDate.class])
            return value;
        if ([value respondsToSelector:@selector(doubleValue)]) {
            double raw = [value doubleValue];
            if (raw > 1e15)
                raw /= 1000000.0;
            else if (raw > 1e12)
                raw /= 1000.0;
            if (raw > 0.0)
                return [NSDate dateWithTimeIntervalSince1970:raw];
        }
    }
    if (SPKInstantsIsServiceMedia(object))
        return nil;
    id nested = SPKInstantsObjectValue(object, SPKInstantsNestedKeys());
    if (nested && nested != object)
        return SPKInstantsPostedDateForObject(nested, depth + 1);
    return nil;
}

/// Everything about an Instant, ready to be used. nil without an address.
static SPKInstantsResolvedSnap *SPKInstantsResolvedSnapFromMedia(id media) {
    if (!media)
        return nil;

    NSString *username = SPKUsernameFromMediaObject(media);
    NSString *pk = SPKInstantsMediaPKForObject(media, 0);
    NSDate *postedDate = SPKInstantsPostedDateForObject(media, 0);

    NSURL *videoURL = SPKInstantsVideoURLForObject(media);
    NSURL *photoURL = SPKInstantsPhotoURLForObject(media);
    BOOL looksVideo = SPKInstantsObjectLooksVideo(media);
    BOOL isVideo = looksVideo && videoURL != nil;

    NSURL *mediaURL = isVideo ? videoURL : (photoURL ?: videoURL);

    if (!mediaURL)
        return nil;

    SPKInstantsResolvedSnap *snap = [[SPKInstantsResolvedSnap alloc] init];
    snap.sourceUsername = username;
    snap.sourceMediaPK = pk;
    snap.importPostedDate = postedDate;
    snap.sparkleIsVideo = isVideo;
    snap.sparkleMediaURL = mediaURL;
    snap.sparklePhotoURL = photoURL;
    snap.sparkleVideoURL = isVideo ? videoURL : nil;
    snap.sourceMediaURLString = mediaURL.absoluteString;
    snap.backingMedia = media;

    return snap;
}

#pragma mark - Active Index Detection (Hook-Based Tracker)

/// The position of the Instant on screen, noted at each tap. 0 at the start of a visit.
static NSInteger sTrackedActiveIndex = 0;
/// How many Instants there were at the start, to keep the position valid.
static NSUInteger sTrackedDisplayCount = 0;
/// YES once the position is known.
static BOOL sTrackedIndexValid = NO;

/// Reads the first position.
static void SPKInstantsInitTracking(UIView *stackView) {
    if (sTrackedIndexValid)
        return;
    if (!stackView)
        return;

    // The views of the Instants.
    NSArray *currentImages = nil;
    @try {
        currentImages = SPKArrayFromCollection(SPKKVCObject(stackView, @"currentImages"));
    } @catch (__unused NSException *e) {
    }
    if (!currentImages.count) {
        currentImages = SPKArrayFromCollection(SPKInstantsObjectIvarValue(stackView, @"currentImages"));
    }
    if (!currentImages.count) {
        Class singleSnapClass = NSClassFromString(@"_TtC40IGQuickSnapImmersiveViewerSingleSnapView40IGQuickSnapImmersiveViewerSingleSnapView");
        if (singleSnapClass) {
            NSMutableArray *snapViews = [NSMutableArray array];
            for (UIView *sub in stackView.subviews) {
                if ([sub isKindOfClass:singleSnapClass])
                    [snapViews addObject:sub];
            }
            if (snapViews.count > 0)
                currentImages = [snapViews copy];
        }
    }

    sTrackedDisplayCount = currentImages.count;

    // Instagram's own position works before the first tap.
    NSInteger initialIndex = 0;
    id state = SPKInstantsObjectValue(stackView, @[ @"state" ]);
    if (state && [state isKindOfClass:NSObject.class]) {
        @try {
            id val = SPKKVCObject(state, @"currentlyDisplayingQuickSnapIndex");
            if ([val respondsToSelector:@selector(integerValue)]) {
                initialIndex = [val integerValue];
            }
        } @catch (__unused NSException *e) {
        }
    }

    // Otherwise, the view in front decides.
    if (initialIndex == 0 || !state) {
        NSInteger visualIndex = SPKInstantsVisualActiveIndex(stackView, currentImages);
        if (visualIndex >= 0) {
            initialIndex = visualIndex;
        }
    }

    sTrackedActiveIndex = initialIndex;
    sTrackedIndexValid = YES;
}

static void SPKInstantsResetTracking(void) {
    sTrackedActiveIndex = 0;
    sTrackedDisplayCount = 0;
    sTrackedIndexValid = NO;
}

/// The position of the view in front: the last visible one that is not moving away. -1 when
/// unknown.
static NSInteger SPKInstantsVisualActiveIndex(UIView *stackView, NSArray *currentImages) {
    if (!stackView || !currentImages.count)
        return -1;

    Class singleSnapClass = NSClassFromString(@"_TtC40IGQuickSnapImmersiveViewerSingleSnapView40IGQuickSnapImmersiveViewerSingleSnapView");

    NSArray<UIView *> *subviews = stackView.subviews;
    UIView *activeView = nil;

    for (NSInteger i = (NSInteger)subviews.count - 1; i >= 0; i--) {
        UIView *sub = subviews[i];
        if (sub.hidden || sub.alpha < 0.3)
            continue;
        if (sub.bounds.size.width < 20 || sub.bounds.size.height < 20)
            continue;

        BOOL isSnapView = NO;
        if (singleSnapClass && [sub isKindOfClass:singleSnapClass]) {
            isSnapView = YES;
        } else {
            // Recognized by name
            NSString *cn = NSStringFromClass(sub.class);
            if ([cn containsString:@"SingleSnapView"])
                isSnapView = YES;
        }
        if (!isSnapView)
            continue;

        // A view that moves away is turned or smaller.
        CGAffineTransform t = sub.transform;
        BOOL isIdentityish = (fabs(t.a - 1.0) < 0.15 && fabs(t.d - 1.0) < 0.15 &&
                              fabs(t.b) < 0.15 && fabs(t.c) < 0.15);

        if (isIdentityish) {
            activeView = sub;
            break;
        }
    }

    if (!activeView) {
        // All of them are moving: takes the last visible one.
        for (NSInteger i = (NSInteger)subviews.count - 1; i >= 0; i--) {
            UIView *sub = subviews[i];
            if (sub.hidden || sub.alpha < 0.1)
                continue;
            BOOL isSnapView = NO;
            if (singleSnapClass && [sub isKindOfClass:singleSnapClass])
                isSnapView = YES;
            else if ([NSStringFromClass(sub.class) containsString:@"SingleSnapView"])
                isSnapView = YES;
            if (isSnapView) {
                activeView = sub;
                break;
            }
        }
    }

    if (!activeView) {
        return -1;
    }

    for (NSUInteger i = 0; i < currentImages.count; i++) {
        if (currentImages[i] == activeView) {
            return (NSInteger)i;
        }
    }

    // The view can have been replaced, so the numbers are compared.
    NSString *activePK = nil;
    id backingMedia = SPKInstantsBackingObjectFromView(activeView, 0);
    if (backingMedia)
        activePK = SPKInstantsMediaPKForObject(backingMedia, 0);
    if (activePK.length > 0) {
        for (NSUInteger i = 0; i < currentImages.count; i++) {
            id item = currentImages[i];
            if (![item isKindOfClass:UIView.class])
                continue;
            id itemMedia = SPKInstantsBackingObjectFromView((UIView *)item, 0);
            if (itemMedia) {
                NSString *itemPK = SPKInstantsMediaPKForObject(itemMedia, 0);
                if ([activePK isEqualToString:itemPK])
                    return (NSInteger)i;
            }
        }
    }

    // The views are in the same order.
    NSUInteger snapViewIndex = 0;
    for (UIView *sub in subviews) {
        BOOL isSnapView = NO;
        if (singleSnapClass && [sub isKindOfClass:singleSnapClass])
            isSnapView = YES;
        else if ([NSStringFromClass(sub.class) containsString:@"SingleSnapView"])
            isSnapView = YES;
        if (!isSnapView)
            continue;
        if (sub == activeView) {
            return (NSInteger)snapViewIndex < (NSInteger)currentImages.count ? (NSInteger)snapViewIndex : -1;
        }
        snapViewIndex++;
    }

    return -1;
}

/// The position of the Instant on screen: the view in front, else the position noted at the
/// last tap.
static NSInteger SPKInstantsActiveIndex(UIView *stackView) {
    SPKInstantsInitTracking(stackView);

    NSArray *currentImages = nil;
    @try {
        currentImages = SPKArrayFromCollection(SPKKVCObject(stackView, @"currentImages"));
    } @catch (__unused NSException *e) {
    }
    if (!currentImages.count) {
        currentImages = SPKArrayFromCollection(SPKInstantsObjectIvarValue(stackView, @"currentImages"));
    }
    if (!currentImages.count) {
        Class singleSnapClass = NSClassFromString(@"_TtC40IGQuickSnapImmersiveViewerSingleSnapView40IGQuickSnapImmersiveViewerSingleSnapView");
        if (singleSnapClass) {
            NSMutableArray *snapViews = [NSMutableArray array];
            for (UIView *sub in stackView.subviews) {
                if ([sub isKindOfClass:singleSnapClass])
                    [snapViews addObject:sub];
            }
            if (snapViews.count > 0)
                currentImages = [snapViews copy];
        }
    }

    NSInteger visual = SPKInstantsVisualActiveIndex(stackView, currentImages);
    if (visual >= 0)
        return visual;

    // The noted position
    if (sTrackedIndexValid && sTrackedDisplayCount > 0) {
        NSInteger clamped = sTrackedActiveIndex;
        if (clamped >= (NSInteger)sTrackedDisplayCount)
            clamped = (NSInteger)sTrackedDisplayCount - 1;
        if (clamped < 0)
            clamped = 0;
        return clamped;
    }

    return 0;
}

/// The window of a view, or the one in use.
static UIWindow *SPKInstantsWindowForHeader(UIView *header) {
    if (header.window)
        return header.window;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class])
            continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window.isKeyWindow)
                return window;
        }
    }
    return nil;
}

/// The view that holds the Instants. An older empty one can still be there.
static UIView *SPKInstantsSnapStackViewForHeader(UIView *header) {
    UIWindow *window = SPKInstantsWindowForHeader(header);
    if (!window)
        return nil;

    UIView *activeSnapView = SPKInstantsActiveSnapViewInWindow(header);
    for (UIView *ancestor = activeSnapView.superview; ancestor; ancestor = ancestor.superview) {
        NSString *className = NSStringFromClass(ancestor.class);
        if ([className containsString:@"IGQuickSnapImmersiveViewerAnimatingSnapStackView"] &&
            ![className containsString:@"PanHandler"] &&
            ![className containsString:@"State"]) {
            return ancestor;
        }
    }

    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:window];
    UIView *fallback = nil;
    NSUInteger idx = 0;
    while (idx < queue.count) {
        UIView *view = queue[idx++];
        NSString *className = NSStringFromClass(view.class);
        if ([className containsString:@"IGQuickSnapImmersiveViewerAnimatingSnapStackView"] &&
            ![className containsString:@"PanHandler"] &&
            ![className containsString:@"State"]) {
            // A visible one, else the first one found.
            if (!view.hidden && view.alpha > 0.05 && view.window == window &&
                view.bounds.size.width >= 20.0 && view.bounds.size.height >= 20.0) {
                return view;
            }
            if (!fallback)
                fallback = view;
        }
        for (UIView *sub in view.subviews) {
            [queue addObject:sub];
        }
    }
    return fallback;
}

#pragma mark - View-Based Fallback (for active/seen snaps not in service cache)

/// YES for what is drawn over an Instant: buttons, pictures of people, stickers.
static BOOL SPKInstantsIsOverlayOrPromptView(UIView *view, UIView *rootSnapView) {
    if (!view || view == rootSnapView)
        return NO;

    UIView *curr = view;
    while (curr && curr != rootSnapView) {
        if ([curr isKindOfClass:UIButton.class] || [curr isKindOfClass:UIControl.class])
            return YES;

        NSString *className = NSStringFromClass(curr.class);
        if (className.length > 0) {
            if ([className containsString:@"Prompt"] ||
                [className containsString:@"AddYours"] ||
                [className containsString:@"CTA"] ||
                [className containsString:@"Sticker"] ||
                [className containsString:@"Avatar"] ||
                [className containsString:@"Badge"] ||
                [className containsString:@"ProfilePicture"] ||
                [className containsString:@"IconButton"] ||
                [className containsString:@"AuthorText"] ||
                [className containsString:@"HeaderButton"]) {
                return YES;
            }
        }
        curr = curr.superview;
    }
    return NO;
}

/// The largest image of an Instant.
static UIImageView *SPKInstantsImageViewInSnap(UIView *snap) {
    if (!snap)
        return nil;
    Class igImageViewClass = NSClassFromString(@"IGImageView");
    UIImageView *bestImageView = nil;
    CGFloat maxArea = 0.0;
    UIImageView *fallbackImageView = nil;
    CGFloat fallbackMaxArea = 0.0;

    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:snap];
    NSUInteger idx = 0;
    while (idx < queue.count) {
        UIView *view = queue[idx++];
        if (view.hidden || view.alpha < 0.05)
            continue;

        if (SPKInstantsIsOverlayOrPromptView(view, snap))
            continue;

        CGFloat width = view.bounds.size.width;
        CGFloat height = view.bounds.size.height;
        CGFloat area = width * height;

        BOOL isImageView = [view isKindOfClass:UIImageView.class] ||
                           (igImageViewClass && [view isKindOfClass:igImageViewClass]);
        if (isImageView) {
            UIImageView *imageView = (UIImageView *)view;
            BOOL hasImage = (imageView.image != nil);
            NSURL *specURL = nil;
            if (!hasImage) {
                id spec = nil;
                @try {
                    spec = SPKKVCObject(imageView, @"imageSpecifier");
                } @catch (__unused NSException *e) {
                }
                specURL = SPKURLFromValue(SPKObjectForSelector(spec, @"url") ?: SPKKVCObject(spec, @"url"));
            }

            if (hasImage || specURL) {
                if (width >= 80.0 && height >= 80.0 && area > maxArea) {
                    maxArea = area;
                    bestImageView = imageView;
                } else if (area > fallbackMaxArea) {
                    fallbackMaxArea = area;
                    fallbackImageView = imageView;
                }
            }
        }

        for (UIView *s in view.subviews) {
            [queue addObject:s];
        }
    }
    return bestImageView ?: fallbackImageView;
}

/// The address an image was loaded from. It is stored under a name that depends on the kind of
/// image.
static NSURL *SPKInstantsURLForImageView(UIImageView *imageView) {
    if (!imageView)
        return nil;

    id spec = SPKInstantsObjectValue(imageView, @[ @"imageSpecifier" ]);
    if (spec) {
        // The most common one first.
        for (NSString *key in @[ @"_remoteImage_imageURL",
                                 @"_prefetchedAdaptiveRemoteImageDEPRECATED_imageURL",
                                 @"_externalImage_imageURL",
                                 @"_userInterfaceStyleDependentRemoteImage_lightURL",
                                 @"_userInterfaceStyleDependentRemoteImage_darkURL" ]) {
            id imageURL = SPKInstantsObjectIvarValue(spec, key);
            if (!imageURL)
                continue;
            // The address can be inside another object.
            NSURL *url = SPKURLFromValue(SPKInstantsObjectValue(imageURL, @[ @"url" ]) ?: imageURL);
            if (url)
                return url;
        }
    }

    return SPKURLFromValue(SPKObjectForSelector(imageView, @"url") ?: SPKKVCObject(imageView, @"url"));
}

/// The name of the image file. The same Instant has several sizes with different addresses but
/// the same name.
static NSString *SPKInstantsURLIdentityKey(NSURL *url) {
    NSString *filename = url.lastPathComponent;
    if (filename.length == 0)
        return nil;
    // Without its extension, which can change.
    NSString *stem = filename.stringByDeletingPathExtension;
    return stem.length > 0 ? stem : filename;
}

/// The image names of each Instant, found once.
static NSMapTable<id, NSSet<NSString *> *> *sIdentityKeyCache = nil;

static NSSet<NSString *> *SPKInstantsComputeIdentityKeysForMedia(id media);

static NSSet<NSString *> *SPKInstantsIdentityKeysForMedia(id media) {
    if (!media)
        return nil;
    if (!sIdentityKeyCache) {
        sIdentityKeyCache = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsWeakMemory |
                                                               NSPointerFunctionsObjectPointerPersonality
                                                  valueOptions:NSPointerFunctionsStrongMemory];
    }
    NSSet<NSString *> *cached = [sIdentityKeyCache objectForKey:media];
    if (cached)
        return cached.count > 0 ? cached : nil;

    NSSet<NSString *> *computed = SPKInstantsComputeIdentityKeysForMedia(media);
    [sIdentityKeyCache setObject:computed ?: [NSSet set] forKey:media];
    return computed;
}

static NSSet<NSString *> *SPKInstantsComputeIdentityKeysForMedia(id media) {
    if (!media)
        return nil;
    NSMutableSet<NSString *> *keys = [NSMutableSet set];

    void (^addURL)(NSURL *) = ^(NSURL *url) {
        NSString *key = SPKInstantsURLIdentityKey(url);
        if (key)
            [keys addObject:key];
    };

    id imageVersions = SPKInstantsObjectValue(media, @[ @"imageVersions2", @"image_versions2" ]);
    id candidates = SPKInstantsObjectValue(imageVersions, @[ @"candidates" ]);
    for (id candidate in SPKArrayFromCollection(candidates ?: imageVersions)) {
        if ([candidate isKindOfClass:NSDictionary.class])
            addURL(SPKURLFromValue(((NSDictionary *)candidate)[@"url"] ?: ((NSDictionary *)candidate)[@"urlString"]));
        else
            addURL(SPKURLFromValue(SPKInstantsObjectValue(candidate, @[ @"url", @"urlString", @"uri" ])));
    }

    for (id version in SPKArrayFromCollection(SPKInstantsObjectValue(media, @[ @"videoVersions", @"video_versions" ]))) {
        if ([version isKindOfClass:NSDictionary.class])
            addURL(SPKURLFromValue(((NSDictionary *)version)[@"url"] ?: ((NSDictionary *)version)[@"urlString"]));
        else
            addURL(SPKURLFromValue(SPKInstantsObjectValue(version, @[ @"url", @"urlString", @"uri" ])));
    }

    addURL(SPKInstantsPhotoURLForObject(media));
    addURL(SPKInstantsVideoURLForObject(media));

    return keys.count > 0 ? [keys copy] : nil;
}

static NSSet<NSString *> *SPKInstantsIdentityKeysForResolvedSnap(SPKInstantsResolvedSnap *snap) {
    if (!snap)
        return nil;
    NSMutableSet<NSString *> *keys = [NSMutableSet set];
    [keys unionSet:SPKInstantsIdentityKeysForMedia(snap.backingMedia) ?: [NSSet set]];
    void (^addURL)(NSURL *) = ^(NSURL *url) {
        NSString *key = SPKInstantsURLIdentityKey(url);
        if (key.length > 0)
            [keys addObject:key];
    };
    addURL(snap.sparkleMediaURL);
    addURL(snap.sparklePhotoURL);
    addURL(snap.sparkleVideoURL);
    return keys.count > 0 ? [keys copy] : nil;
}

static BOOL SPKInstantsResolvedSnapsMatch(SPKInstantsResolvedSnap *left,
                                          SPKInstantsResolvedSnap *right) {
    if (!left || !right)
        return NO;
    if (left.sourceMediaPK.length > 0 &&
        [left.sourceMediaPK isEqualToString:right.sourceMediaPK]) {
        return YES;
    }
    NSSet<NSString *> *leftKeys = SPKInstantsIdentityKeysForResolvedSnap(left);
    NSSet<NSString *> *rightKeys = SPKInstantsIdentityKeysForResolvedSnap(right);
    return leftKeys.count > 0 && rightKeys.count > 0 && [leftKeys intersectsSet:rightKeys];
}

/// Adds or completes an Instant already read. The order comes from the list of the visit.
static void SPKInstantsRememberResolvedSnap(SPKInstantsResolvedSnap *snap) {
    if (!sConsumptionSessionActive || !snap || !snap.sparkleMediaURL)
        return;
    if (!sSessionResolvedSnaps)
        sSessionResolvedSnaps = [NSMutableArray array];

    for (NSUInteger i = 0; i < sSessionResolvedSnaps.count; i++) {
        SPKInstantsResolvedSnap *existing = sSessionResolvedSnaps[i];
        if (!SPKInstantsResolvedSnapsMatch(existing, snap))
            continue;
        if (!existing.backingMedia && snap.backingMedia) {
            if (!snap.sourceUsername.length)
                snap.sourceUsername = existing.sourceUsername;
            sSessionResolvedSnaps[i] = snap;
        } else if (!existing.sourceUsername.length && snap.sourceUsername.length) {
            existing.sourceUsername = snap.sourceUsername;
        }
        return;
    }
    [sSessionResolvedSnaps addObject:snap];
}

static NSString *SPKInstantsObservationKeyForResolvedSnap(SPKInstantsResolvedSnap *snap) {
    if (!snap)
        return nil;
    if (snap.sourceMediaPK.length > 0)
        return [@"pk:" stringByAppendingString:snap.sourceMediaPK];

    NSArray<NSString *> *identityKeys = [SPKInstantsIdentityKeysForResolvedSnap(snap).allObjects
        sortedArrayUsingSelector:@selector(compare:)];
    NSString *identityKey = identityKeys.firstObject;
    return identityKey.length > 0 ? [@"cdn:" stringByAppendingString:identityKey] : nil;
}

static BOOL SPKInstantsResolvedSnapMatchesMedia(SPKInstantsResolvedSnap *snap, id media) {
    if (!snap || !media)
        return NO;
    NSString *mediaPK = SPKInstantsCacheMediaPK(media);
    if (snap.sourceMediaPK.length > 0 &&
        [snap.sourceMediaPK isEqualToString:mediaPK]) {
        return YES;
    }
    NSSet<NSString *> *snapKeys = SPKInstantsIdentityKeysForResolvedSnap(snap);
    NSSet<NSString *> *mediaKeys = SPKInstantsIdentityKeysForMedia(media);
    return snapKeys.count > 0 && mediaKeys.count > 0 && [snapKeys intersectsSet:mediaKeys];
}

static NSUInteger SPKInstantsInsertionIndexBeforeSuccessor(NSArray<SPKInstantsResolvedSnap *> *snaps,
                                                            NSString *successorKey) {
    if (successorKey.length > 0) {
        for (NSUInteger i = 0; i < snaps.count; i++) {
            NSString *key = SPKInstantsObservationKeyForResolvedSnap(snaps[i]);
            if ([key isEqualToString:successorKey])
                return i;
        }
    }
    return 0;
}

/// The Instants of the visit, in order. One that left too early goes before the one that
/// follows it.
static NSMutableArray<SPKInstantsResolvedSnap *> *SPKInstantsOrderedSessionSnaps(
    SPKInstantsResolvedSnap *activeSnap,
    NSString *activeSuccessorKey) {
    NSArray<SPKInstantsResolvedSnap *> *cachedSnaps = [sSessionResolvedSnaps copy] ?: @[];
    NSMutableIndexSet *usedCacheIndexes = [NSMutableIndexSet indexSet];
    NSMutableArray<SPKInstantsResolvedSnap *> *ordered = [NSMutableArray array];

    for (id media in [sSessionMedia copy]) {
        SPKInstantsResolvedSnap *probe = SPKInstantsResolvedSnapFromMedia(media);
        if (!probe)
            continue;

        SPKInstantsResolvedSnap *resolved = probe;
        for (NSUInteger i = 0; i < cachedSnaps.count; i++) {
            if ([usedCacheIndexes containsIndex:i])
                continue;
            SPKInstantsResolvedSnap *cached = cachedSnaps[i];
            if (!SPKInstantsResolvedSnapsMatch(cached, probe))
                continue;
            resolved = cached;
            [usedCacheIndexes addIndex:i];
            break;
        }

        BOOL duplicate = NO;
        for (SPKInstantsResolvedSnap *existing in ordered) {
            if (SPKInstantsResolvedSnapsMatch(existing, resolved)) {
                duplicate = YES;
                break;
            }
        }
        if (!duplicate)
            [ordered addObject:resolved];
    }

    for (NSUInteger i = 0; i < cachedSnaps.count; i++) {
        if ([usedCacheIndexes containsIndex:i])
            continue;
        SPKInstantsResolvedSnap *cached = cachedSnaps[i];

        BOOL duplicate = NO;
        for (SPKInstantsResolvedSnap *existing in ordered) {
            if (SPKInstantsResolvedSnapsMatch(existing, cached)) {
                duplicate = YES;
                break;
            }
        }
        if (duplicate)
            continue;

        if (activeSnap && SPKInstantsResolvedSnapsMatch(cached, activeSnap)) {
            NSUInteger insertionIndex = SPKInstantsInsertionIndexBeforeSuccessor(ordered,
                                                                                 activeSuccessorKey);
            [ordered insertObject:cached atIndex:insertionIndex];
        } else {
            // Its place is unknown, so it goes last.
            [ordered addObject:cached];
        }
    }

    return ordered;
}

/// The video player of an Instant.
static UIView *SPKInstantsVideoViewInSnap(UIView *snap) {
    if (!snap)
        return nil;
    id direct = SPKInstantsObjectValue(snap, @[ @"videoView", @"_videoView" ]);
    if ([direct isKindOfClass:UIView.class])
        return (UIView *)direct;

    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:snap];
    NSUInteger idx = 0;
    while (idx < queue.count) {
        UIView *view = queue[idx++];
        if (view.hidden || view.alpha < 0.05)
            continue;

        if (SPKInstantsIsOverlayOrPromptView(view, snap))
            continue;

        NSString *className = NSStringFromClass(view.class);
        if ([className containsString:@"IGAssetPlayerView"] || [className containsString:@"Video"])
            return view;

        for (UIView *s in view.subviews)
            [queue addObject:s];
    }
    return nil;
}

/// The address of the video being played.
static NSURL *SPKInstantsVideoURLFromPlayerLike(id playerLike, NSInteger depth) {
    if (!playerLike || depth > 4)
        return nil;
    NSURL *url = SPKURLFromValue(playerLike);
    if (url)
        return url;

    id currentItem = SPKObjectForSelector(playerLike, @"currentItem") ?: SPKKVCObject(playerLike, @"currentItem");
    if (currentItem && currentItem != playerLike) {
        id asset = SPKObjectForSelector(currentItem, @"asset") ?: SPKKVCObject(currentItem, @"asset");
        if ([asset isKindOfClass:[AVURLAsset class]])
            return ((AVURLAsset *)asset).URL;
        NSURL *assetURL = SPKURLFromValue(SPKObjectForSelector(asset, @"URL") ?: SPKKVCObject(asset, @"URL"));
        if (assetURL)
            return assetURL;
    }

    id asset = SPKObjectForSelector(playerLike, @"asset") ?: SPKKVCObject(playerLike, @"asset");
    if ([asset isKindOfClass:[AVURLAsset class]])
        return ((AVURLAsset *)asset).URL;
    NSURL *assetURL = SPKURLFromValue(SPKObjectForSelector(asset, @"URL") ?: SPKKVCObject(asset, @"URL"));
    if (assetURL)
        return assetURL;

    for (NSString *key in @[ @"player", @"avPlayer", @"queuePlayer", @"currentPlayer", @"playerController", @"playbackController", @"videoPlayer" ]) {
        id nested = SPKInstantsObjectValue(playerLike, @[ key ]);
        if (!nested || nested == playerLike)
            continue;
        url = SPKInstantsVideoURLFromPlayerLike(nested, depth + 1);
        if (url)
            return url;
    }
    return nil;
}

/// The address of an Instant's video.
static NSURL *SPKInstantsVideoURLFromSnapPlayback(UIView *snap) {
    UIView *videoView = SPKInstantsVideoViewInSnap(snap);
    if (!videoView)
        return nil;
    NSURL *url = SPKInstantsVideoURLFromPlayerLike(videoView, 0);
    if (url)
        return url;

    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:videoView];
    NSUInteger idx = 0;
    while (idx < queue.count) {
        UIView *view = queue[idx++];
        url = SPKInstantsVideoURLFromPlayerLike(view, 0);
        if (url)
            return url;
        for (UIView *s in view.subviews)
            [queue addObject:s];
    }
    return nil;
}

/// The data behind a view.
static id SPKInstantsBackingObjectFromView(UIView *view, NSInteger depth) {
    if (!view || depth > 3)
        return nil;
    if (SPKInstantsIsOverlayOrPromptView(view, nil))
        return nil;

    for (NSString *key in @[ @"media", @"item", @"model", @"viewModel", @"quickSnapInfo", @"snap" ]) {
        id value = SPKObjectForSelector(view, key);
        if (!value)
            value = SPKKVCObject(view, key);
        if (value) {
            if (SPKInstantsMediaPKForObject(value, 0).length > 0 ||
                SPKInstantsPhotoURLForObject(value) != nil ||
                SPKInstantsVideoURLForObject(value) != nil) {
                return value;
            }
        }
    }
    if (depth < 2) {
        for (UIView *subview in view.subviews) {
            if (SPKInstantsIsOverlayOrPromptView(subview, nil))
                continue;
            id result = SPKInstantsBackingObjectFromView(subview, depth + 1);
            if (result)
                return result;
        }
    }
    return nil;
}

/// Saves an image to a temporary file.
static NSURL *SPKInstantsTempURLForImage(UIImage *image) {
    if (!image)
        return nil;
    NSData *data = UIImageJPEGRepresentation(image, 1.0);
    if (!data)
        return nil;
    NSString *name = [NSString stringWithFormat:@"primegram-instant-%@.jpg", NSUUID.UUID.UUIDString];
    NSURL *url = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:name]];
    if (![data writeToURL:url options:NSDataWritingAtomic error:nil])
        return nil;
    return url;
}

/// Reads an Instant from its view, when Instagram has already forgotten it.
static SPKInstantsResolvedSnap *SPKInstantsResolvedSnapFromView(UIView *snap);
static NSString *SPKInstantsCurrentAuthorUsername(UIView *header);

/// The view of the Instant on screen. Searched among all the views, since Instagram keeps the
/// current Instant nowhere else.
static UIView *SPKInstantsFindFrontmostSnapView(UIView *container, Class singleSnapClass, UIView **fallback) {
    NSArray<UIView *> *subviews = container.subviews;
    for (NSInteger i = (NSInteger)subviews.count - 1; i >= 0; i--) {
        UIView *sub = subviews[(NSUInteger)i];
        if (sub.hidden || sub.alpha < 0.3)
            continue;

        BOOL isSnapView = (singleSnapClass && [sub isKindOfClass:singleSnapClass]) ||
                          [NSStringFromClass(sub.class) containsString:@"IGQuickSnapImmersiveViewerSingleSnapView"];
        if (isSnapView && sub.bounds.size.width >= 20 && sub.bounds.size.height >= 20) {
            CGAffineTransform t = sub.transform;
            BOOL isIdentityish = (fabs(t.a - 1.0) < 0.15 && fabs(t.d - 1.0) < 0.15 &&
                                  fabs(t.b) < 0.15 && fabs(t.c) < 0.15);
            if (isIdentityish)
                return sub;
            if (fallback && !*fallback)
                *fallback = sub;
        }

        UIView *nested = SPKInstantsFindFrontmostSnapView(sub, singleSnapClass, fallback);
        if (nested)
            return nested;
    }
    return nil;
}

static UIView *SPKInstantsActiveSnapViewInWindow(UIView *viewInHierarchy) {
    // The whole window, since an older empty viewer can still be there.
    UIWindow *window = SPKInstantsWindowForHeader(viewInHierarchy);
    if (!window)
        return nil;

    Class singleSnapClass = NSClassFromString(@"_TtC40IGQuickSnapImmersiveViewerSingleSnapView40IGQuickSnapImmersiveViewerSingleSnapView");

    UIView *fallback = nil;
    return SPKInstantsFindFrontmostSnapView(window, singleSnapClass, &fallback) ?: fallback;
}

/// Finds the Instant with this image name. The original has a better quality than the image on
/// screen.
static SPKInstantsResolvedSnap *SPKInstantsStoreSnapMatchingIdentityKey(NSString *key) {
    if (key.length == 0)
        return nil;

    NSArray *storeMedia = SPKInstantsStoreSnapshot();
    NSArray *cacheMedia = SPKInstantsMergedMediaList();
    NSArray *fullMedia = storeMedia.count > 0 ? SPKInstantsUnionMediaLists(storeMedia, cacheMedia) : cacheMedia;

    for (id media in fullMedia) {
        NSSet<NSString *> *keys = SPKInstantsIdentityKeysForMedia(media);
        if (![keys containsObject:key])
            continue;
        SPKInstantsResolvedSnap *resolved = SPKInstantsResolvedSnapFromMedia(media);
        if (resolved) {
            return resolved;
        }
    }

    // Instants already watched are kept here.
    id registryMedia = SPKInstantsMediaForIdentityKey(key);
    if (registryMedia) {
        SPKInstantsResolvedSnap *resolved = SPKInstantsResolvedSnapFromMedia(registryMedia);
        if (resolved) {
            return resolved;
        }
    }
    return nil;
}

SPKInstantsResolvedSnap *SPKInstantsResolveActiveSnapInView(UIView *viewInHierarchy) {
    sConsumptionSessionActive = YES;
    UIView *activeView = SPKInstantsActiveSnapViewInWindow(viewInHierarchy);
    NSString *visualIdentityKey = activeView
                                      ? SPKInstantsURLIdentityKey(SPKInstantsURLForImageView(SPKInstantsImageViewInSnap(activeView)))
                                      : nil;

    // The Instant that has just left the list comes first, since the view in front can be the
    // first one of the visit.
    BOOL trackedMatchesView = !sTrackedActiveMedia || visualIdentityKey.length == 0 ||
                              [SPKInstantsIdentityKeysForMedia(sTrackedActiveMedia) containsObject:visualIdentityKey];
    SPKInstantsResolvedSnap *snap = (sTrackedActiveMedia && trackedMatchesView)
                                        ? SPKInstantsResolvedSnapFromMedia(sTrackedActiveMedia)
                                        : nil;

    if (!activeView && !snap)
        return nil;

    // The original rather than the image on screen.
    if (!snap)
        snap = SPKInstantsStoreSnapMatchingIdentityKey(visualIdentityKey);
    if (!snap && activeView) {
        snap = SPKInstantsResolvedSnapFromView(activeView);
    }
    if (!snap)
        return nil;

    if (snap.backingMedia)
        sTrackedActiveMedia = snap.backingMedia;

    if (!snap.sourceUsername.length) {
        NSString *author = SPKInstantsCurrentAuthorUsername(activeView);
        if (author.length > 0) {
            snap.sourceUsername = author;
        }
    }
    SPKInstantsRememberResolvedSnap(snap);
    return snap;
}

static SPKInstantsResolvedSnap *SPKInstantsResolvedSnapFromView(UIView *snap) {
    if (!snap)
        return nil;
    UIImageView *imageView = SPKInstantsImageViewInSnap(snap);
    id backingMedia = SPKInstantsBackingObjectFromView(snap, 0);
    if (!backingMedia)
        backingMedia = SPKInstantsBackingObjectFromView(imageView, 0);

    // From the data behind the view
    NSURL *videoURL = SPKInstantsVideoURLForObject(backingMedia);
    NSURL *photoURL = SPKInstantsPhotoURLForObject(backingMedia);

    // From the player or the image
    if (!videoURL)
        videoURL = SPKInstantsVideoURLFromSnapPlayback(snap);
    if (!photoURL)
        photoURL = SPKInstantsURLForImageView(imageView);
    if (!photoURL && imageView.image)
        photoURL = SPKInstantsTempURLForImage(imageView.image);

    BOOL looksVideo = NO;
    if (backingMedia)
        looksVideo = SPKInstantsObjectLooksVideo(backingMedia);
    if (!looksVideo)
        looksVideo = (SPKInstantsVideoViewInSnap(snap) != nil);
    BOOL isVideo = looksVideo && videoURL != nil;

    NSURL *mediaURL = isVideo ? videoURL : (photoURL ?: videoURL);
    if (!mediaURL)
        return nil;

    NSString *username = backingMedia ? SPKUsernameFromMediaObject(backingMedia) : nil;
    NSString *pk = backingMedia ? SPKInstantsMediaPKForObject(backingMedia, 0) : nil;
    NSDate *postedDate = backingMedia ? SPKInstantsPostedDateForObject(backingMedia, 0) : nil;

    // Finds its number by image name, or it would be saved a second time.
    if (pk.length == 0) {
        NSString *identityKey = SPKInstantsURLIdentityKey(photoURL ?: videoURL);
        pk = SPKInstantsPKForIdentityKey(identityKey);
    }

    SPKInstantsResolvedSnap *resolved = [[SPKInstantsResolvedSnap alloc] init];
    resolved.sourceUsername = username;
    resolved.sourceMediaPK = pk;
    resolved.importPostedDate = postedDate;
    resolved.sparkleIsVideo = isVideo;
    resolved.sparkleMediaURL = mediaURL;
    resolved.sparklePhotoURL = photoURL;
    resolved.sparkleVideoURL = isVideo ? videoURL : nil;
    resolved.sourceMediaURLString = mediaURL.absoluteString;
    resolved.backingMedia = backingMedia;
    return resolved;
}

/// The author shown on screen.
static NSString *SPKInstantsCurrentAuthorUsername(UIView *header) {
    UIWindow *window = SPKInstantsWindowForHeader(header);
    if (!window)
        return nil;

    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:window];
    NSUInteger idx = 0;
    while (idx < queue.count) {
        UIView *view = queue[idx++];
        if (view.hidden || view.alpha < 0.05) {
            for (UIView *s in view.subviews)
                [queue addObject:s];
            continue;
        }
        NSString *className = NSStringFromClass(view.class);
        if ([className containsString:@"IGQuickSnapConsumptionAuthorTextView"]) {
            id currentUsername = SPKObjectForSelector(view, @"currentUsername") ?: SPKKVCObject(view, @"currentUsername");
            NSString *username = SPKStringFromValue(currentUsername);
            if (username.length > 0 && username.length <= 30)
                return username;
            id label = SPKObjectForSelector(view, @"usernameLabel") ?: SPKKVCObject(view, @"usernameLabel");
            if (!label)
                label = [SPKUtils getIvarForObj:view name:"usernameLabel"];
            if ([label isKindOfClass:UILabel.class]) {
                username = ((UILabel *)label).text;
                if ([username hasPrefix:@"@"])
                    username = [username substringFromIndex:1];
                if (username.length > 0 && username.length <= 30)
                    return username;
            }
        }
        for (UIView *s in view.subviews)
            [queue addObject:s];
    }
    return nil;
}

NSString *SPKInstantsResolveCurrentAuthorUsername(UIView *viewInHierarchy) {
    return SPKInstantsCurrentAuthorUsername(viewInHierarchy);
}

#pragma mark - Store-Backed Full List

/// A copy of Instagram's list at the start of the visit, since it gets shorter as Instants are
/// watched.
static NSArray *sStoreSnapshot = nil;
/// YES once the copy is made.
static BOOL sStoreSnapshotTaken = NO;

/// Makes the copy once per visit. nil when the list cannot be read.
static NSArray *SPKInstantsStoreSnapshot(void) {
    if (sStoreSnapshotTaken && sStoreSnapshot)
        return sStoreSnapshot;

    id service = sQuickSnapServiceInstance;
    if (!service) {
        service = SPKInstantsLocateQuickSnapService();
        if (service)
            sQuickSnapServiceInstance = service;
    }
    if (!service) {
        return sStoreSnapshot;
    }

    id store = [SPKUtils getIvarForObj:service name:"quickSnapStore"];
    if (!store)
        store = SPKInstantsSwiftIvarValue(service, @"quickSnapStore");
    if (!store) {
        return sStoreSnapshot;
    }

    id timeOrdered = [SPKUtils getIvarForObj:store name:"timeOrderedQuicksnaps"];
    if (!timeOrdered)
        timeOrdered = SPKInstantsSwiftIvarValue(store, @"timeOrderedQuicksnaps");
    NSArray *full = SPKArrayFromCollection(timeOrdered);

    if (full.count > 0) {
        // Notes their image names before Instagram forgets them.
        SPKInstantsRegisterMediaList(full);
        if (!sStoreSnapshotTaken) {
            sStoreSnapshot = [full copy];
            sStoreSnapshotTaken = YES;
        } else if (full.count > sStoreSnapshot.count) {
            // new Instants arrived
            sStoreSnapshot = [full copy];
        }
    }

    return sStoreSnapshot;
}

void SPKInstantsResetStoreSnapshot(void) {
    sStoreSnapshot = nil;
    sStoreSnapshotTaken = NO;
}

/// Both lists, the first one in front, without duplicates.
static NSArray *SPKInstantsUnionMediaLists(NSArray *primary, NSArray *secondary) {
    if (!primary.count)
        return secondary ?: @[];
    if (!secondary.count)
        return primary;

    NSMutableOrderedSet *seenPKs = [NSMutableOrderedSet orderedSet];
    NSMutableArray *merged = [NSMutableArray arrayWithCapacity:primary.count + secondary.count];
    for (id media in primary) {
        NSString *pk = SPKInstantsCacheMediaPK(media);
        if (pk.length > 0)
            [seenPKs addObject:pk];
        [merged addObject:media];
    }
    for (id media in secondary) {
        NSString *pk = SPKInstantsCacheMediaPK(media);
        if (pk.length > 0 && [seenPKs containsObject:pk])
            continue;
        if (pk.length > 0)
            [seenPKs addObject:pk];
        [merged addObject:media];
    }
    return [merged copy];
}

/// The position of the Instant with this number, or -1.
static NSInteger SPKInstantsFindSnapIndexByPK(NSArray<SPKInstantsResolvedSnap *> *snaps, NSString *pk) {
    if (!pk.length || !snaps.count)
        return -1;
    for (NSUInteger i = 0; i < snaps.count; i++) {
        if ([snaps[i].sourceMediaPK isEqualToString:pk])
            return (NSInteger)i;
    }
    return -1;
}

#pragma mark - Main Resolution Entry Point

/// Finds the Instants of the visit and the one on screen. Called when an action runs.
SPKInstantsResolverResult *SPKInstantsResolveForHeader(UIView *header) {
    sConsumptionSessionActive = YES;
    // Starts with what Instagram had before the viewer opened.
    SPKInstantsAppendSessionMedia(SPKInstantsStoreSnapshot());
    SPKInstantsAppendSessionMedia(SPKInstantsMergedMediaList());
    SPKInstantsAppendSessionMedia(SPKInstantsCurrentServiceMediaList());
    // The list gathers every Instant of the visit. The one on screen is then found in it by
    // number.
    UIView *stackView = SPKInstantsSnapStackViewForHeader(header);

    // 1. The views on screen
    id state = stackView ? SPKInstantsObjectValue(stackView, @[ @"state" ]) : nil;
    if (state && ![state isKindOfClass:NSObject.class])
        state = nil;

    NSArray *currentImages = nil;
    NSArray *modelItems = nil;

    if (stackView) {
        @try {
            currentImages = SPKArrayFromCollection(SPKKVCObject(stackView, @"currentImages"));
        } @catch (__unused NSException *e) {
        }
        if (!currentImages.count) {
            currentImages = SPKArrayFromCollection(SPKInstantsObjectIvarValue(stackView, @"currentImages"));
        }
        if (!currentImages.count) {
            Class singleSnapClass = NSClassFromString(@"_TtC40IGQuickSnapImmersiveViewerSingleSnapView40IGQuickSnapImmersiveViewerSingleSnapView");
            if (singleSnapClass) {
                NSMutableArray *snapViews = [NSMutableArray array];
                for (UIView *sub in stackView.subviews) {
                    if ([sub isKindOfClass:singleSnapClass])
                        [snapViews addObject:sub];
                }
                if (snapViews.count > 0) {
                    currentImages = [snapViews copy];
                }
            }
        }
    }

    if (state) {
        id viewModel = SPKInstantsObjectValue(state, @[ @"viewModel" ]);
        modelItems = SPKArrayFromCollection(viewModel);
        if (!modelItems.count) {
            modelItems = SPKArrayFromCollection(SPKInstantsObjectValue(viewModel,
                                                                       @[ @"items", @"medias", @"media", @"snaps", @"timeOrderedQuicksnaps", @"viewModels", @"children" ]));
        }
    }

    // The one in front
    if (stackView && !sTrackedIndexValid)
        SPKInstantsInitTracking(stackView);
    NSInteger displayIndex = stackView ? SPKInstantsActiveIndex(stackView) : 0;

    // The image name of the Instant on screen, which finds the original.
    UIView *activeSnapView = nil;
    if (displayIndex >= 0 && displayIndex < (NSInteger)currentImages.count) {
        id candidate = currentImages[(NSUInteger)displayIndex];
        if ([candidate isKindOfClass:UIView.class])
            activeSnapView = (UIView *)candidate;
    }
    if (!activeSnapView)
        activeSnapView = SPKInstantsActiveSnapViewInWindow(header);

    NSString *activeViewURLKey = nil;
    if (activeSnapView) {
        UIImageView *activeImageView = SPKInstantsImageViewInSnap(activeSnapView);
        activeViewURLKey = SPKInstantsURLIdentityKey(SPKInstantsURLForImageView(activeImageView));
    }

    // Found by image name, since the views on screen do not follow the list.
    SPKInstantsResolvedSnap *activeSnap = nil;
    NSString *activePK = nil;
    BOOL trackedMatchesView = !sTrackedActiveMedia || activeViewURLKey.length == 0 ||
                              [SPKInstantsIdentityKeysForMedia(sTrackedActiveMedia) containsObject:activeViewURLKey];
    if (sTrackedActiveMedia && trackedMatchesView) {
        activeSnap = SPKInstantsResolvedSnapFromMedia(sTrackedActiveMedia);
        if (activeSnap) {
            activePK = activeSnap.sourceMediaPK;
        }
    }

    // Works even when both lists have different lengths.
    if (!activeSnap && activeViewURLKey.length > 0) {
        activeSnap = SPKInstantsStoreSnapMatchingIdentityKey(activeViewURLKey);
        if (activeSnap)
            activePK = activeSnap.sourceMediaPK;
    }

    // The position only counts when both lists have the same length.
    BOOL modelSharesDisplayIndexSpace = modelItems.count > 0 &&
                                        modelItems.count == currentImages.count;
    if (!activeSnap && modelSharesDisplayIndexSpace &&
        displayIndex >= 0 && displayIndex < (NSInteger)modelItems.count) {
        activeSnap = SPKInstantsResolvedSnapFromMedia(modelItems[(NSUInteger)displayIndex]);
        if (activeSnap) {
            activePK = activeSnap.sourceMediaPK;
        }
    }
    if (!activeSnap && activeSnapView) {
        activeSnap = SPKInstantsResolvedSnapFromView(activeSnapView);
        if (activeSnap)
            activePK = activeSnap.sourceMediaPK;
    }

    // 2. The Instants of the visit. The current one never changes their order.
    BOOL activeMatchesTrackedOrder = activeSnap && sTrackedActiveMedia &&
                                     SPKInstantsResolvedSnapMatchesMedia(activeSnap,
                                                                        sTrackedActiveMedia);
    NSString *activeOrderSuccessorKey = activeMatchesTrackedOrder
                                            ? sTrackedActiveSuccessorKey
                                            : nil;
    if (activeSnap.backingMedia) {
        SPKInstantsInsertSessionMedia(activeSnap.backingMedia,
                                      activeOrderSuccessorKey);
    }
    for (id media in [sSessionMedia copy]) {
        SPKInstantsResolvedSnap *snap = SPKInstantsResolvedSnapFromMedia(media);
        if (snap) {
            SPKInstantsRememberResolvedSnap(snap);
        }
    }
    SPKInstantsRememberResolvedSnap(activeSnap);

    NSMutableArray<SPKInstantsResolvedSnap *> *snaps =
        SPKInstantsOrderedSessionSnaps(activeSnap, activeOrderSuccessorKey);
    NSMutableArray *snapIdentityKeys = [NSMutableArray arrayWithCapacity:snaps.count];
    for (SPKInstantsResolvedSnap *snap in snaps) {
        NSSet<NSString *> *keys = SPKInstantsIdentityKeysForResolvedSnap(snap);
        [snapIdentityKeys addObject:keys ?: (id)NSNull.null];
    }

    // 3. Finds the current one among them
    if (snaps.count > 0 || activeSnap) {
        NSInteger activeIndex = -1;

        // The view often has no number at first, but the data at the same position does.
        NSString *activeModelPK = nil;
        if (displayIndex >= 0 && displayIndex < (NSInteger)modelItems.count) {
            activeModelPK = SPKInstantsMediaPKForObject(modelItems[(NSUInteger)displayIndex], 0);
        }

        // By number
        if (activePK.length > 0) {
            activeIndex = SPKInstantsFindSnapIndexByPK(snaps, activePK);
        }
        if (activeIndex < 0 && activeModelPK.length > 0) {
            activeIndex = SPKInstantsFindSnapIndexByPK(snaps, activeModelPK);
        }

        // By the image on screen: the small and the large version have the same file name.
        if (activeIndex < 0 && activeViewURLKey.length > 0) {
            for (NSUInteger i = 0; i < snaps.count; i++) {
                id keys = snapIdentityKeys[i];
                if (keys == (id)NSNull.null)
                    continue;
                if ([(NSSet *)keys containsObject:activeViewURLKey]) {
                    activeIndex = (NSInteger)i;
                    break;
                }
            }
        }

        // Not in the list any more: it was seen and removed. A position would give another
        // Instant, so it is looked for among those already seen, then on screen.
        if (activeIndex < 0) {
            SPKInstantsResolvedSnap *recovered = activeSnap;
            id registryMedia = recovered.backingMedia ?: SPKInstantsMediaForIdentityKey(activeViewURLKey);
            if (!recovered && registryMedia) {
                recovered = SPKInstantsResolvedSnapFromMedia(registryMedia);
            }

            if (!recovered && activeSnapView) {
                recovered = SPKInstantsResolvedSnapFromView(activeSnapView);
            }

            // Only when everything else failed.
            if (recovered && recovered.sparkleMediaURL) {
                if (recovered.backingMedia) {
                    SPKInstantsInsertSessionMedia(recovered.backingMedia,
                                                  activeOrderSuccessorKey);
                }
                NSUInteger insertionIndex = SPKInstantsInsertionIndexBeforeSuccessor(
                    snaps,
                    activeOrderSuccessorKey);
                [snaps insertObject:recovered atIndex:insertionIndex];
                [snapIdentityKeys insertObject:SPKInstantsIdentityKeysForResolvedSnap(recovered) ?: (id)NSNull.null
                                       atIndex:insertionIndex];
                activeIndex = (NSInteger)insertionIndex;
                activeSnap = recovered;
                SPKInstantsRememberResolvedSnap(recovered);
            }
        }

        if (activeIndex < 0) {
            return nil;
        }
        if (activeIndex >= (NSInteger)snaps.count)
            activeIndex = (NSInteger)snaps.count - 1;

        // This is the one on screen, with all its sizes.
        if (activeIndex < (NSInteger)snaps.count) {
            SPKInstantsResolvedSnap *sessionSnap = snaps[(NSUInteger)activeIndex];
            if (sessionSnap && sessionSnap.sparkleMediaURL) {
                if (!sessionSnap.sourceUsername.length && activeSnap.sourceUsername.length) {
                    sessionSnap.sourceUsername = activeSnap.sourceUsername;
                }
                activeSnap = sessionSnap;
            }
        }

        if (activeSnap.backingMedia)
            sTrackedActiveMedia = activeSnap.backingMedia;

        // The username written on screen, when it is missing.
        if (activeSnap && !activeSnap.sourceUsername.length) {
            NSString *visibleAuthor = SPKInstantsCurrentAuthorUsername(header);
            if (visibleAuthor.length > 0) {
                activeSnap.sourceUsername = visibleAuthor;
            }
        }

        SPKInstantsResolverResult *result = [[SPKInstantsResolverResult alloc] init];
        result.snaps = [snaps copy];
        result.activeIndex = activeIndex;
        result.activeSnap = activeSnap;

        return result;
    }

    // 4. No list: only what is on screen
    NSUInteger displayCount = modelItems.count > 0 ? modelItems.count : currentImages.count;
    if (displayCount > 0) {
        NSMutableArray<SPKInstantsResolvedSnap *> *displaySnaps = [NSMutableArray arrayWithCapacity:displayCount];
        for (NSUInteger i = 0; i < displayCount; i++) {
            SPKInstantsResolvedSnap *resolved = nil;
            if (i < modelItems.count) {
                resolved = SPKInstantsResolvedSnapFromMedia(modelItems[i]);
            }
            if (!resolved && i < currentImages.count) {
                id imageItem = currentImages[i];
                if ([imageItem isKindOfClass:UIView.class]) {
                    resolved = SPKInstantsResolvedSnapFromView((UIView *)imageItem);
                }
                if (!resolved) {
                    resolved = SPKInstantsResolvedSnapFromMedia(imageItem);
                }
            }
            if (resolved)
                [displaySnaps addObject:resolved];
        }
        if (displaySnaps.count > 0) {
            NSInteger activeIndex = displayIndex;
            if (activeIndex >= (NSInteger)displaySnaps.count)
                activeIndex = (NSInteger)displaySnaps.count - 1;
            if (activeIndex < 0)
                activeIndex = 0;
            SPKInstantsResolvedSnap *displayActive = activeSnap ?: displaySnaps[(NSUInteger)activeIndex];

            if (displayActive.backingMedia)
                sTrackedActiveMedia = displayActive.backingMedia;

            // The username written on screen, for the name of the file.
            if (displayActive && !displayActive.sourceUsername.length) {
                NSString *visibleAuthor = SPKInstantsCurrentAuthorUsername(header);
                if (visibleAuthor.length > 0) {
                    displayActive.sourceUsername = visibleAuthor;
                }
            }

            SPKInstantsResolverResult *result = [[SPKInstantsResolverResult alloc] init];
            result.snaps = [displaySnaps copy];
            result.activeIndex = activeIndex;
            result.activeSnap = displayActive;
            return result;
        }
    }

    // Nothing was found
    return nil;
}

#pragma mark - Hook Installation

typedef void (*SPKInstantsServiceUpdateIMP)(id, SEL, id, id, BOOL);
static SPKInstantsServiceUpdateIMP orig_instantsServiceListenerUpdate = NULL;
static SPKInstantsServiceUpdateIMP orig_instantsBadgeManagerServiceUpdate = NULL;

typedef id (*SPKInstantsServiceSnapsIMP)(id, SEL);

static void replaced_instantsServiceListenerUpdate(id self, SEL _cmd, id timeOrdered, id peekPreview, BOOL didReceive) {
    if (orig_instantsServiceListenerUpdate)
        orig_instantsServiceListenerUpdate(self, _cmd, timeOrdered, peekPreview, didReceive);
    SPKInstantsCacheServiceSnaps(timeOrdered, peekPreview);
    // Keeps the Instants unseen at each update, since Instagram marks them one by one.
    SPKInstantsManualSeenNoteServiceMedia(SPKArrayFromCollection(timeOrdered));
    SPKInstantsManualSeenHoldUnseen(sQuickSnapServiceInstance ?: SPKInstantsLocateQuickSnapService());
}

static void replaced_instantsBadgeManagerServiceUpdate(id self, SEL _cmd, id timeOrdered, id peekPreview, BOOL didReceive) {
    if (orig_instantsBadgeManagerServiceUpdate)
        orig_instantsBadgeManagerServiceUpdate(self, _cmd, timeOrdered, peekPreview, didReceive);
    SPKInstantsCacheServiceSnaps(timeOrdered, peekPreview);
}

static void SPKInstantsHookInstanceMethod(const char *className, SEL selector, IMP replacement, IMP *original) {
    Class cls = objc_getClass(className);
    Method method = cls ? class_getInstanceMethod(cls, selector) : NULL;
    if (!cls || !method) {
        return;
    }
    MSHookMessageEx(cls, selector, replacement, original);
}

// The viewer opens and closes. The list is copied first, before one is marked as seen.
typedef void (*SPKInstantsVCLifecycleIMP)(id, SEL, BOOL);
static SPKInstantsVCLifecycleIMP orig_consumptionVCViewWillAppear = NULL;
typedef SPKInstantsVCLifecycleIMP SPKInstantsVCDisappearIMP;
static SPKInstantsVCDisappearIMP orig_consumptionVCViewDidDisappear = NULL;

/// Forgets the visit. With another account, forgets everything.
static void SPKInstantsResetResolverState(BOOL accountBoundary) {
    SPKInstantsResetStoreSnapshot();
    SPKInstantsResetTracking();
    SPKInstantsResetMediaRegistry();
    sCachedTimeOrderedSnaps = nil;
    sCachedPeekPreviewSnaps = nil;
    sObservedTimeOrderedSnaps = nil;
    sObservedPeekPreviewSnaps = nil;
    sTrackedActiveMedia = nil;
    sTrackedActiveSuccessorKey = nil;
    sSessionMedia = nil;
    sSessionResolvedSnaps = nil;
    sConsumptionSessionActive = NO;

    if (accountBoundary) {
        sQuickSnapServiceInstance = nil;
        [sPKByIdentityKey removeAllObjects];
        sPKByIdentityKey = nil;
    }

}

// Follows the taps. The position is read again after each one, since a tap can also close the
// viewer.
typedef void (*SPKInstantsDidPressIMP)(id, SEL, id);
static SPKInstantsDidPressIMP orig_tapControllerDidPress = NULL;

static void replaced_tapControllerDidPress(id self, SEL _cmd, id recognizer) {
    if (orig_tapControllerDidPress)
        orig_tapControllerDidPress(self, _cmd, recognizer);

    id state = SPKInstantsObjectValue(self, @[ @"state" ]);
    if (state) {
        NSInteger index = SPKInstantsIntegerIvarValue(state, @"currentlyDisplayingQuickSnapIndex", NSNotFound);
        if (index != NSNotFound && index >= 0) {
            sTrackedActiveIndex = index;
            sTrackedIndexValid = YES;
        }
    }

    // The position is not read from the screen, whose first view never changes.
}

static void replaced_consumptionVCViewWillAppear(id self, SEL _cmd, BOOL animated) {
    if (sAccountBoundaryPendingViewer) {
        SPKInstantsResetResolverState(YES);
        sAccountBoundaryPendingViewer = NO;
    }

    // The first Instant can leave the list early, so it is copied before.
    SPKInstantsManualSeenSetViewerOpen(YES);

    if (!sConsumptionSessionActive) {
        sConsumptionSessionActive = YES;
        sConsumptionSessionGeneration++;
        NSArray *snapshot = SPKInstantsStoreSnapshot();
        SPKInstantsAppendSessionMedia(snapshot);
    }

    if (orig_consumptionVCViewWillAppear)
        orig_consumptionVCViewWillAppear(self, _cmd, animated);
}

/// YES when the viewer has really closed, not only when something is over it.
static BOOL SPKInstantsConsumptionVCHasLeft(UIViewController *viewController) {
    if (!viewController)
        return YES;
    return viewController.presentedViewController == nil &&
           viewController.presentingViewController == nil &&
           viewController.parentViewController == nil &&
           viewController.viewIfLoaded.window == nil;
}

static void replaced_consumptionVCViewDidDisappear(id self, SEL _cmd, BOOL animated) {
    if (orig_consumptionVCViewDidDisappear)
        orig_consumptionVCViewDidDisappear(self, _cmd, animated);

    // Also called when something covers the viewer, which does not count.
    UIViewController *viewController = [self isKindOfClass:UIViewController.class] ? (UIViewController *)self : nil;
    if (viewController) {
        BOOL leaving = viewController.isBeingDismissed || viewController.isMovingFromParentViewController;
        if (!leaving && !SPKInstantsConsumptionVCHasLeft(viewController)) {
            // Checked again after the animation.
            __weak UIViewController *weakVC = viewController;
            uint64_t generation = sConsumptionSessionGeneration;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                UIViewController *strongVC = weakVC;
                if (generation != sConsumptionSessionGeneration)
                    return;
                if (strongVC && !SPKInstantsConsumptionVCHasLeft(strongVC))
                    return;
                SPKInstantsManualSeenEndViewerSession(sQuickSnapServiceInstance);
                SPKInstantsResetResolverState(NO);
            });
            return;
        }
    }

    // Closed: the Instants become unseen again. Earlier, one would come back in the open
    // viewer.
    SPKInstantsManualSeenEndViewerSession(sQuickSnapServiceInstance);

    SPKInstantsResetResolverState(NO);
}

void SPKInstallInstantsResolverHooks(void) {
    static BOOL sInstalled = NO;
    if (sInstalled)
        return;
    sInstalled = YES;

    Class listenerClass = objc_getClass("_TtC30IGQuickSnapServiceListenerImpl30IGQuickSnapServiceListenerImpl");
    Class badgeClass = objc_getClass("IGBadgeManager");
    Class serviceClass = objc_getClass("_TtC18IGQuickSnapService18IGQuickSnapService");

    if (!listenerClass && !badgeClass && !serviceClass) {
        return;
    }

    // Another account starts from nothing.
    [[NSNotificationCenter defaultCenter] addObserverForName:SPKAccountDidChangeNotification
                                                      object:nil
                                                       queue:NSOperationQueue.mainQueue
                                                  usingBlock:^(NSNotification *note) {
                                                      SPKInstantsResetResolverState(YES);
                                                      sAccountBoundaryPendingViewer = YES;
                                                  }];

    SPKInstantsHookInstanceMethod("_TtC30IGQuickSnapServiceListenerImpl30IGQuickSnapServiceListenerImpl",
                                  @selector(quickSnapServiceDidUpdateSnapsWithTimeOrderedQuicksnaps:peekPreviewSnaps:didReceiveNewSnaps:),
                                  (IMP)replaced_instantsServiceListenerUpdate,
                                  (IMP *)&orig_instantsServiceListenerUpdate);
    SPKInstantsHookInstanceMethod("IGBadgeManager",
                                  @selector(quickSnapServiceDidUpdateSnapsWithTimeOrderedQuicksnaps:peekPreviewSnaps:didReceiveNewSnaps:),
                                  (IMP)replaced_instantsBadgeManagerServiceUpdate,
                                  (IMP *)&orig_instantsBadgeManagerServiceUpdate);
    // Found now, in case Instagram never asks for it again.
    if (!sQuickSnapServiceInstance) {
        id service = SPKInstantsLocateQuickSnapService();
        if (service) {
            sQuickSnapServiceInstance = service;
        }
    }

    // Copies the list before the first Instant is marked as seen.
    SPKInstantsHookInstanceMethod("_TtC26IGQuickSnapConsumptionCore36IGQuickSnapConsumptionViewController",
                                  @selector(viewWillAppear:),
                                  (IMP)replaced_consumptionVCViewWillAppear,
                                  (IMP *)&orig_consumptionVCViewWillAppear);
    SPKInstantsHookInstanceMethod("_TtC26IGQuickSnapConsumptionCore36IGQuickSnapConsumptionViewController",
                                  @selector(viewDidDisappear:),
                                  (IMP)replaced_consumptionVCViewDidDisappear,
                                  (IMP *)&orig_consumptionVCViewDidDisappear);

    // Follows the taps.
    static const char *kTapControllerClass =
        "_TtC39IGQuickSnapImmersiveViewerSnapStackView61IGQuickSnapImmersiveViewerAnimatingSnapStackViewTapController";
    Class tapControllerClass = objc_getClass(kTapControllerClass);
    if (tapControllerClass && class_getInstanceMethod(tapControllerClass, @selector(didPressWithGestureRecognizer:))) {
        SPKInstantsHookInstanceMethod(kTapControllerClass,
                                      @selector(didPressWithGestureRecognizer:),
                                      (IMP)replaced_tapControllerDidPress,
                                      (IMP *)&orig_tapControllerDidPress);
    }

}
