#import "../../InstagramHeaders.h"
#import "../../Utils.h"

#import <objc/runtime.h>
#import <substrate.h>

// Hides recent highlights and suggested accounts from the stories, each with its own option.
// They are recognized by their type or their name. A profile's highlights stay.

static NSString *const kSPKHighlightRewindPrefix = @"highlightRewind:";
static NSInteger const kSPKHighlightTrayViewModelType = 11;

static BOOL SPKHideRecentHighlightsEnabled(void) {
    return [SPKUtils getBoolPref:@"stories_hide_recent_highlights"];
}

static BOOL SPKHideSuggestedStoriesEnabled(void) {
    return [SPKUtils getBoolPref:@"stories_hide_suggested_accounts"];
}

static NSNumber *SPKTrayItemType(id obj) {
    @try {
        NSNumber *type = [obj valueForKey:@"type"];
        return [type isKindOfClass:[NSNumber class]] ? type : nil;
    } @catch (__unused NSException *exception) {
        // This value may be missing.
        return nil;
    }
}

static BOOL SPKIsTrayViewModel(id obj) {
    Class trayViewModelClass = objc_getClass("IGStoryTrayViewModel");
    return trayViewModelClass != nil && [obj isKindOfClass:trayViewModelClass];
}

static BOOL SPKIsResurfacedHighlightTrayItem(id obj) {
    if (!SPKIsTrayViewModel(obj))
        return NO;

    if ([SPKTrayItemType(obj) isEqual:@(kSPKHighlightTrayViewModelType)])
        return YES;

    @try {
        if (![obj respondsToSelector:@selector(diffIdentifier)])
            return NO;

        NSString *identifier = [[obj diffIdentifier] description];
        if ([identifier isKindOfClass:[NSString class]] &&
            [identifier hasPrefix:kSPKHighlightRewindPrefix])
            return YES;
    } @catch (__unused NSException *exception) {
    }

    return NO;
}

// The types Instagram uses for a suggested account.
static BOOL SPKIsSuggestedUserTrayItem(id obj) {
    if (!SPKIsTrayViewModel(obj))
        return NO;

    NSNumber *type = SPKTrayItemType(obj);
    return [type isEqual:@8] || [type isEqual:@9] || [type isEqual:@13];
}

#pragma mark - Suggested reel memory

// The viewer does not say which accounts are suggested, so the ones seen in the row of stories
// are remembered. An account followed since is forgotten.

static NSMutableSet<NSString *> *SPKSuggestedReelKeys(void) {
    static NSMutableSet<NSString *> *keys;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        keys = [NSMutableSet set];
    });
    return keys;
}

static void SPKCollectTrayReelKeys(id obj, NSMutableSet<NSString *> *keys) {
    @try {
        id pk = [obj valueForKey:@"pk"];
        if ([pk isKindOfClass:[NSString class]] && [(NSString *)pk length] > 0)
            [keys addObject:pk];
        else if ([pk isKindOfClass:[NSNumber class]])
            [keys addObject:[pk stringValue]];
    } @catch (__unused NSException *exception) {
    }

    @try {
        if ([obj respondsToSelector:@selector(diffIdentifier)]) {
            NSString *identifier = [[obj diffIdentifier] description];
            if ([identifier isKindOfClass:[NSString class]] && identifier.length > 0)
                [keys addObject:identifier];
        }
    } @catch (__unused NSException *exception) {
    }
}

static void SPKRememberSuggestedTrayItems(NSArray *objects) {
    NSMutableSet<NSString *> *suggested = [NSMutableSet set];
    NSMutableSet<NSString *> *ordinary = [NSMutableSet set];
    for (id obj in objects) {
        if (!SPKIsTrayViewModel(obj))
            continue;
        SPKCollectTrayReelKeys(obj, SPKIsSuggestedUserTrayItem(obj) ? suggested : ordinary);
    }

    NSMutableSet<NSString *> *keys = SPKSuggestedReelKeys();
    @synchronized(keys) {
        [keys minusSet:ordinary];
        [keys unionSet:suggested];
    }
}

static BOOL SPKIsRememberedSuggestedReelKey(id value) {
    if (![value isKindOfClass:[NSString class]])
        return NO;

    NSMutableSet<NSString *> *keys = SPKSuggestedReelKeys();
    @synchronized(keys) {
        return [keys containsObject:value];
    }
}

static BOOL SPKHasRememberedSuggestedReels(void) {
    NSMutableSet<NSString *> *keys = SPKSuggestedReelKeys();
    @synchronized(keys) {
        return keys.count > 0;
    }
}

#pragma mark - Tray filtering

static BOOL SPKShouldDropTrayItem(id obj, BOOL hideHighlights, BOOL hideSuggested) {
    return (hideHighlights && SPKIsResurfacedHighlightTrayItem(obj)) ||
           (hideSuggested && SPKIsSuggestedUserTrayItem(obj));
}

// Most of the time there is nothing to remove, so the same list is returned.
static id SPKFilteredTrayItems(id items) {
    if (![items isKindOfClass:[NSArray class]])
        return items;

    BOOL hideHighlights = SPKHideRecentHighlightsEnabled();
    BOOL hideSuggested = SPKHideSuggestedStoriesEnabled();
    if (!hideHighlights && !hideSuggested)
        return items;

    NSArray *objects = (NSArray *)items;
    if (hideSuggested)
        SPKRememberSuggestedTrayItems(objects);

    BOOL hasMatch = NO;
    for (id obj in objects) {
        if (SPKShouldDropTrayItem(obj, hideHighlights, hideSuggested)) {
            hasMatch = YES;
            break;
        }
    }
    if (!hasMatch)
        return objects;

    NSMutableArray *filtered = [NSMutableArray arrayWithCapacity:objects.count];
    for (id obj in objects) {
        if (!SPKShouldDropTrayItem(obj, hideHighlights, hideSuggested))
            [filtered addObject:obj];
    }

    return [filtered copy];
}

%group SPKHideRecentHighlightsTrayHooks

%hook IGInFeedStoryTrayDataSource

- (id)allItemsForTrayUsingCachedValue:(BOOL)cached {
    return SPKFilteredTrayItems(%orig(cached));
}

%end

%hook IGMainStoryTrayDataSource

- (id)allItemsForTrayUsingCachedValue:(BOOL)cached {
    return SPKFilteredTrayItems(%orig(cached));
}

%end

%hook IGFollowingStoryTrayDataSource

- (id)allItemsForTrayUsingCachedValue:(BOOL)cached {
    return SPKFilteredTrayItems(%orig(cached));
}

%end

%end

#pragma mark - Story viewer

// The viewer has its own list, with more highlights than the row of stories.

static BOOL SPKStringHasRewindPrefix(id value) {
    return [value isKindOfClass:[NSString class]] &&
           [(NSString *)value hasPrefix:kSPKHighlightRewindPrefix];
}

static BOOL SPKIsResurfacedHighlightViewModel(id model) {
    @try {
        if ([model respondsToSelector:@selector(reelPK)] &&
            SPKStringHasRewindPrefix([model reelPK]))
            return YES;

        // The same name, for the entries without the first one.
        if ([model respondsToSelector:@selector(diffIdentifier)] &&
            SPKStringHasRewindPrefix([[model diffIdentifier] description]))
            return YES;
    } @catch (__unused NSException *exception) {
    }

    return NO;
}

static BOOL SPKIsSuggestedUserViewModel(id model) {
    @try {
        if ([model respondsToSelector:@selector(reelPK)] &&
            SPKIsRememberedSuggestedReelKey([model reelPK]))
            return YES;
    } @catch (__unused NSException *exception) {
    }

    return NO;
}

static BOOL SPKShouldDropViewerModel(id model, BOOL hideHighlights, BOOL hideSuggested) {
    return (hideHighlights && SPKIsResurfacedHighlightViewModel(model)) ||
           (hideSuggested && SPKIsSuggestedUserViewModel(model));
}

static id SPKViewerItemsWithoutHighlights(id items) {
    if (![items isKindOfClass:[NSArray class]])
        return items;

    BOOL hideHighlights = SPKHideRecentHighlightsEnabled();
    BOOL hideSuggested = SPKHideSuggestedStoriesEnabled() && SPKHasRememberedSuggestedReels();
    if (!hideHighlights && !hideSuggested)
        return items;

    NSArray *models = (NSArray *)items;

    BOOL hasMatch = NO;
    for (id model in models) {
        if (SPKShouldDropViewerModel(model, hideHighlights, hideSuggested)) {
            hasMatch = YES;
            break;
        }
    }
    if (!hasMatch)
        return models;

    NSMutableArray *filtered = [NSMutableArray arrayWithCapacity:models.count];
    for (id model in models) {
        if (!SPKShouldDropViewerModel(model, hideHighlights, hideSuggested))
            [filtered addObject:model];
    }

    // Never an empty list: a highlight opened from a profile must still open.
    if (filtered.count == 0) {
        return models;
    }

    return [filtered copy];
}

%group SPKHideRecentHighlightsViewerHooks

%hook IGStoryViewerViewController

- (id)modelItems {
    return SPKViewerItemsWithoutHighlights(%orig);
}

- (void)setModelItems:(id)items {
    %orig(SPKViewerItemsWithoutHighlights(items));
}

- (void)applyModelItems:(id)items animated:(BOOL)animated completion:(id)completion {
    %orig(SPKViewerItemsWithoutHighlights(items), animated, completion);
}

%end

#pragma mark - Viewer paging store

// A swipe to the next person uses this other list. Both must match, or an empty story would
// open.

%hook IGStoryViewerDataStore

- (void)replaceModelItems:(id)items {
    %orig(SPKViewerItemsWithoutHighlights(items));
}

- (id)modelItems {
    return SPKViewerItemsWithoutHighlights(%orig);
}

- (void)replaceModelItems:(id)items maxCount:(long long)count {
    %orig(SPKViewerItemsWithoutHighlights(items), count);
}

%end

%end

void SPKInstallHideRecentHighlightsHooksIfEnabled(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKHideRecentHighlightsTrayHooks,
              IGInFeedStoryTrayDataSource = SPKResolveIGClass(@"IGInFeedStoryTrayDataSource.IGInFeedStoryTrayDataSource"),
              IGMainStoryTrayDataSource = SPKResolveIGClass(@"IGMainStoryTrayDataSource.IGMainStoryTrayDataSource"),
              IGFollowingStoryTrayDataSource = SPKResolveIGClass(@"IGFollowingStoryTrayDataSource.IGFollowingStoryTrayDataSource"));
        %init(SPKHideRecentHighlightsViewerHooks);
    });
}
