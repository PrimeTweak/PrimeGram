#import <objc/message.h>
#import <objc/runtime.h>
#import <substrate.h>

#import "../../Shared/ActionButton/ActionButtonLookupUtils.h"
#import "../../Utils.h"
#import "InstantsManualSeen.h"

// MARK: - Constants

/// Where Instagram saves the Instants that were seen.
static NSString *const kSPKInstantsSeenStateDefaultsKey = @"kIGQuickSnapSeenStateKey";

/// A limit, since old Instants expire anyway.
static const NSUInteger kSPKInstantsManualSeenHeldLimit = 500;

/// The Instants marked by hand, by account. Kept after a restart, or they would come back.
static NSString *const kSPKInstantsManualSeenReleasedKey = @"instants_manual_seen_released";

/// A limit, the oldest first, since old Instants expire anyway.
static const NSUInteger kSPKInstantsManualSeenReleasedLimit = 500;

// MARK: - State

/// The Instants kept unseen, the latest last.
static NSMutableOrderedSet<NSString *> *sProtectedPKs = nil;
/// The Instants marked by hand, the oldest first. They are written again in the seen list at
/// every pass.
static NSMutableOrderedSet<NSString *> *sReleasedPKs = nil;
/// Refreshing calls this feature again, which would never end.
static BOOL sRefreshing = NO;
/// YES while the viewer is on screen: only the saved list changes then.
static BOOL sViewerOpen = NO;

BOOL SPKInstantsManualSeenIsEnabled(void) {
    return [SPKUtils getBoolPref:@"instants_manual_seen"];
}

static void SPKInstantsManualSeenPersistReleased(void) {
    while (sReleasedPKs.count > kSPKInstantsManualSeenReleasedLimit)
        [sReleasedPKs removeObjectAtIndex:0];
    SPKPreferenceSetObject(sReleasedPKs.array, kSPKInstantsManualSeenReleasedKey);
}

static void SPKInstantsManualSeenEnsureState(void) {
    if (!sProtectedPKs)
        sProtectedPKs = [NSMutableOrderedSet orderedSet];
    if (sReleasedPKs)
        return;
    sReleasedPKs = [NSMutableOrderedSet orderedSet];
    id stored = SPKPreferenceObjectForKey(kSPKInstantsManualSeenReleasedKey);
    if (![stored isKindOfClass:NSArray.class])
        return;
    for (id pk in (NSArray *)stored) {
        if ([pk isKindOfClass:NSString.class] && ((NSString *)pk).length > 0)
            [sReleasedPKs addObject:pk];
    }
}

// MARK: - Service Lookup

/// Instagram's Instants service, kept from its first call or found through the session.
static __weak id sCachedService = nil;

static id SPKInstantsManualSeenLocateService(void) {
    id cached = sCachedService;
    if (cached)
        return cached;
    @try {
        SEL sharedQSSel = NSSelectorFromString(@"sharedQuickSnapService");
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class])
                continue;
            for (UIWindow *window in ((UIWindowScene *)scene).windows) {
                if (![window respondsToSelector:@selector(userSession)])
                    continue;
                id session = SPKObjectForSelector(window, @"userSession");
                if (![session respondsToSelector:sharedQSSel])
                    continue;
                id service = ((id (*)(id, SEL))objc_msgSend)(session, sharedQSSel);
                if (service) {
                    sCachedService = service;
                    return service;
                }
            }
        }
    } @catch (__unused NSException *e) {
    }
    return nil;
}

// MARK: - Session Defaults Access

/// Instagram can save the seen list later, through an object that keeps its own copy. Without
/// that object it saves at once, so both sides read the same list.
static void SPKInstantsManualSeenSaveAtOnce(id service) {
    id store = [SPKUtils getIvarForObj:service name:"quickSnapStore"];
    if ([SPKUtils getIvarForObj:store name:"offMainDefaults"])
        [SPKUtils setIvarForObj:store name:"offMainDefaults" value:nil];
}

/// Where the seen list is saved.
static id SPKInstantsManualSeenSessionDefaults(id service) {
    if (!service)
        return nil;
    SPKInstantsManualSeenSaveAtOnce(service);
    id defaults = [SPKUtils getIvarForObj:service name:"sessionUserDefaults"];
    if (!defaults) {
        id store = [SPKUtils getIvarForObj:service name:"quickSnapStore"];
        if (store)
            defaults = [SPKUtils getIvarForObj:store name:"sessionUserDefaults"];
    }
    if (![defaults respondsToSelector:@selector(objectForKey:)] ||
        ![defaults respondsToSelector:@selector(setObject:forKey:)]) {
        return nil;
    }
    return defaults;
}

/// The saved seen list. Instagram stores an array; a set is accepted too.
static NSArray<NSString *> *SPKInstantsManualSeenStateList(id defaults) {
    id value = nil;
    @try {
        value = [defaults objectForKey:kSPKInstantsSeenStateDefaultsKey];
    } @catch (__unused NSException *e) {
        return nil;
    }
    if ([value isKindOfClass:NSArray.class])
        return (NSArray *)value;
    if ([value isKindOfClass:NSSet.class])
        return ((NSSet *)value).allObjects;
    if ([value isKindOfClass:NSOrderedSet.class])
        return ((NSOrderedSet *)value).array;
    return nil;
}

static BOOL SPKInstantsManualSeenWriteStateList(id defaults, NSArray<NSString *> *list) {
    @try {
        [defaults setObject:list forKey:kSPKInstantsSeenStateDefaultsKey];
        return YES;
    } @catch (__unused NSException *e) {
        return NO;
    }
}

/// Also changes the list Instagram has in memory. It is written only when its format is the
/// expected one, since anything else would damage the memory.
static BOOL SPKInstantsManualSeenRewriteMemorySet(id service, NSArray<NSString *> *list) {
    Class bridge = NSClassFromString(@"SPKInstantsSeenStateBridge");
    id store = [SPKUtils getIvarForObj:service name:"quickSnapStore"];
    if (!bridge || !store)
        return NO;
    Ivar ivar = class_getInstanceVariable(object_getClass(store), "seenSnapPks");
    if (!ivar)
        return NO;
    void *address = (uint8_t *)(__bridge void *)store + ivar_getOffset(ivar);

    // Two marks that mean another format.
    uintptr_t word = *(uintptr_t *)address;
    if (word == 0 || (word >> 62) != 0)
        return NO;
    // A set of texts, or the empty set.
    NSString *storageClass = NSStringFromClass(object_getClass((__bridge id)(void *)word));
    if (![storageClass hasPrefix:@"_TtGCs11_SetStorageSS_"] &&
        [storageClass rangeOfString:@"EmptySetSingleton"].location == NSNotFound) {
        return NO;
    }

    NSMutableArray<NSString *> *values = [NSMutableArray arrayWithCapacity:list.count];
    for (id pk in list) {
        if ([pk isKindOfClass:NSString.class])
            [values addObject:pk];
    }
    ((void (*)(id, SEL, void *, NSArray *))objc_msgSend)(bridge, @selector(replaceStringSetAtAddress:with:),
                                                           address, values);
    return YES;
}

/// Puts the saved list in memory, then tells Instagram. `announceAsNew` makes the inbox draw it
/// again.
static void SPKInstantsManualSeenReloadState(id service, BOOL announceAsNew) {
    if (sRefreshing)
        return;
    sRefreshing = YES;
    SEL announce = @selector(announceSnapStateUpdateWithDidReceiveNewSnaps:);
    @try {
        // Without a saved list, every Instant would become unseen.
        id defaults = SPKInstantsManualSeenSessionDefaults(service);
        if (defaults)
            SPKInstantsManualSeenRewriteMemorySet(service, SPKInstantsManualSeenStateList(defaults) ?: @[]);
        if ([service respondsToSelector:announce])
            ((void (*)(id, SEL, BOOL))objc_msgSend)(service, announce, announceAsNew);
    } @catch (__unused NSException *e) {
    }
    sRefreshing = NO;
}

/// Asks for the Instants again, which brings them back unseen. Forced, since Instagram limits
/// how often it asks.
static void SPKInstantsManualSeenRefetchSnaps(id service) {
    SEL forced = @selector(fetchQuickSnapsOnSuccess:onFailure:forceRefetch:);
    if ([service respondsToSelector:forced]) {
        @try {
            ((void (*)(id, SEL, id, id, BOOL))objc_msgSend)(service, forced, nil, nil, YES);
            return;
        } @catch (__unused NSException *e) {
        }
    }
    SEL initial = @selector(fetchInitialQuickSnaps);
    if ([service respondsToSelector:initial]) {
        @try {
            ((void (*)(id, SEL))objc_msgSend)(service, initial);
        } @catch (__unused NSException *e) {
        }
        return;
    }
}

// MARK: - Public

void SPKInstantsManualSeenNoteServiceMedia(NSArray *mediaList) {
    if (mediaList.count == 0 || !SPKInstantsManualSeenIsEnabled())
        return;
    SPKInstantsManualSeenEnsureState();

    for (id media in mediaList) {
        NSString *pk = SPKStringFromValue(SPKObjectForSelector(media, @"pk"));
        if (pk.length == 0)
            pk = SPKStringFromValue(SPKObjectForSelector(media, @"graphQLID"));
        if (pk.length == 0 || [sReleasedPKs containsObject:pk])
            continue;
        // Moved to the end, so the oldest ones leave first.
        [sProtectedPKs removeObject:pk];
        [sProtectedPKs addObject:pk];
    }

    while (sProtectedPKs.count > kSPKInstantsManualSeenHeldLimit)
        [sProtectedPKs removeObjectAtIndex:0];
}

static void SPKInstantsManualSeenReloadStateUnlessViewing(id service);

void SPKInstantsManualSeenHoldUnseen(id service) {
    if (sRefreshing || !SPKInstantsManualSeenIsEnabled())
        return;
    SPKInstantsManualSeenEnsureState();
    // After a restart, nothing is kept yet, but the ones marked by hand still have to be
    // written.
    if (sProtectedPKs.count == 0 && sReleasedPKs.count == 0)
        return;

    if (service)
        sCachedService = service;
    id defaults = SPKInstantsManualSeenSessionDefaults(service);
    if (!defaults)
        return;

    NSArray<NSString *> *seen = SPKInstantsManualSeenStateList(defaults) ?: @[];
    if (seen.count == 0 && sReleasedPKs.count == 0)
        return;

    NSMutableArray<NSString *> *kept = [NSMutableArray arrayWithCapacity:seen.count];
    NSUInteger removed = 0;
    for (NSString *pk in seen) {
        if ([pk isKindOfClass:NSString.class] && [sProtectedPKs containsObject:pk]) {
            removed++;
            continue;
        }
        [kept addObject:pk];
    }

    // Instagram does not know about them, so they are written again.
    NSUInteger reasserted = 0;
    for (NSString *pk in sReleasedPKs) {
        if (![kept containsObject:pk]) {
            [kept addObject:pk];
            reasserted++;
        }
    }
    if (removed == 0 && reasserted == 0)
        return;

    if (!SPKInstantsManualSeenWriteStateList(defaults, kept))
        return;
    SPKInstantsManualSeenReloadStateUnlessViewing(service);
}

/// Not while the viewer is open: every Instant would lose its seen state at once.
static void SPKInstantsManualSeenReloadStateUnlessViewing(id service) {
    if (sViewerOpen)
        return;
    SPKInstantsManualSeenReloadState(service, NO);
}

void SPKInstantsManualSeenSetViewerOpen(BOOL open) {
    sViewerOpen = open;
}

void SPKInstantsManualSeenEndViewerSession(id service) {
    sViewerOpen = NO;
    if (!SPKInstantsManualSeenIsEnabled())
        return;
    SPKInstantsManualSeenEnsureState();
    if (sProtectedPKs.count == 0)
        return;

    // Removes what Instagram wrote while closing, then puts the list in memory.
    SPKInstantsManualSeenHoldUnseen(service);

    // A moment later, once the viewer is gone, or the inbox would keep its previous list.
    __weak id weakService = service ?: SPKInstantsManualSeenLocateService();
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        id liveService = weakService ?: SPKInstantsManualSeenLocateService();
        if (!liveService)
            return;
        if (sViewerOpen) {
            // Another viewer opened in the meantime: its own end will do it.
            return;
        }
        SPKInstantsManualSeenReloadState(liveService, YES);
        SPKInstantsManualSeenRefetchSnaps(liveService);
    });
}

void SPKInstantsManualSeenMarkMediaPK(NSString *mediaPK) {
    if (mediaPK.length == 0)
        return;
    SPKInstantsManualSeenEnsureState();

    // First, or the next pass would undo it.
    [sProtectedPKs removeObject:mediaPK];
    [sReleasedPKs removeObject:mediaPK];
    [sReleasedPKs addObject:mediaPK];
    SPKInstantsManualSeenPersistReleased();

    id service = SPKInstantsManualSeenLocateService();
    id defaults = SPKInstantsManualSeenSessionDefaults(service);
    if (!defaults) {
        return;
    }

    NSArray<NSString *> *seen = SPKInstantsManualSeenStateList(defaults) ?: @[];
    if ([seen containsObject:mediaPK]) {
        // Not removed yet, so nothing else to do.
        SPKInstantsManualSeenReloadStateUnlessViewing(service);
        return;
    }
    NSMutableArray<NSString *> *next = [seen mutableCopy];
    [next addObject:mediaPK];
    if (!SPKInstantsManualSeenWriteStateList(defaults, next))
        return;
    SPKInstantsManualSeenReloadStateUnlessViewing(service);
}

// MARK: - Seen Sync Block

/// Instagram tells its server what was seen, and the server would then hide the Instant for
/// good.
typedef void (*SPKInstantsSyncSeenIMP)(id, SEL, id, id, id);
static SPKInstantsSyncSeenIMP orig_instantsSyncSeenSnaps = NULL;

static void replaced_instantsSyncSeenSnaps(id self, SEL _cmd, id sessionId, id onSuccess, id onFailure) {
    if (SPKInstantsManualSeenIsEnabled()) {
        sCachedService = self;
        // The answers are not called: their format is unknown, and Instagram simply tries again
        // later.
        return;
    }
    if (orig_instantsSyncSeenSnaps)
        orig_instantsSyncSeenSnaps(self, _cmd, sessionId, onSuccess, onFailure);
}

// MARK: - Seen Request Filter

/// Every such request starts here, so its list is emptied.
typedef id (*SPKInstantsSeenRequestInitIMP)(id, SEL, id);
static SPKInstantsSeenRequestInitIMP orig_seenRequestInitWithMediaIds = NULL;

static id SPKInstantsManualSeenFilteredMediaIds(id ids) {
    if (!SPKInstantsManualSeenIsEnabled() || ![ids isKindOfClass:NSArray.class] || [(NSArray *)ids count] == 0)
        return ids;
    return @[];
}

static id replaced_seenRequestInitWithMediaIds(id self, SEL _cmd, id ids) {
    return orig_seenRequestInitWithMediaIds(self, _cmd, SPKInstantsManualSeenFilteredMediaIds(ids));
}

static void SPKInstallInstantsSeenRequestFilter(void) {
    Class requestClass = objc_getClass("ITASXDTMarkQuickSnapSeenRequest");
    if (!requestClass) {
        return;
    }
    if (class_getInstanceMethod(requestClass, @selector(initWithMediaIds:)))
        MSHookMessageEx(requestClass, @selector(initWithMediaIds:), (IMP)replaced_seenRequestInitWithMediaIds,
                        (IMP *)&orig_seenRequestInitWithMediaIds);
}

void SPKInstallInstantsManualSeenHooksIfEnabled(void) {
    static BOOL sInstalled = NO;
    if (sInstalled)
        return;
    sInstalled = YES;

    // Always installed, since the option is read each time.
    SPKInstallInstantsSeenRequestFilter();
    Class serviceClass = objc_getClass("_TtC18IGQuickSnapService18IGQuickSnapService");
    SEL sel = @selector(syncSeenSnapsWithServerWithDirectSessionId:onSuccess:onFailure:);
    if (!serviceClass || !class_getInstanceMethod(serviceClass, sel)) {
        return;
    }
    MSHookMessageEx(serviceClass, sel, (IMP)replaced_instantsSyncSeenSnaps,
                    (IMP *)&orig_instantsSyncSeenSnaps);
}
