#import <objc/message.h>
#import <objc/runtime.h>
#import <substrate.h>

#import "../../InstagramHeaders.h"
#import "../../Utils.h"

// Hides the recent searches and stops Instagram from saving new ones.

static BOOL SPKHideRecentSearchesPreferenceEnabled(void) {
    return [SPKUtils getBoolPref:@"general_no_recent_searches"];
}

#pragma mark - IGSearchEntityRouter (gate recents at the source)

static id (*orig_searchRouterInit3)(id, SEL, id, id, BOOL) = NULL;
static id replaced_searchRouterInit3(id self, SEL _cmd, id session, id module, BOOL shouldAddToRecents) {
    if (SPKHideRecentSearchesPreferenceEnabled()) {
        shouldAddToRecents = NO;
    }
    return orig_searchRouterInit3(self, _cmd, session, module, shouldAddToRecents);
}

static id (*orig_searchRouterInit4)(id, SEL, id, id, BOOL, long long) = NULL;
static id replaced_searchRouterInit4(id self, SEL _cmd, id session, id module, BOOL shouldAddToRecents, long long mode) {
    if (SPKHideRecentSearchesPreferenceEnabled()) {
        shouldAddToRecents = NO;
    }
    return orig_searchRouterInit4(self, _cmd, session, module, shouldAddToRecents, mode);
}

#pragma mark - IGRecentSearchStore (most in-app search bars)

static BOOL (*orig_recentStoreAddItem)(id, SEL, id) = NULL;
static BOOL replaced_recentStoreAddItem(id self, SEL _cmd, id item) {
    if (SPKHideRecentSearchesPreferenceEnabled()) {
        return NO;
    }
    return orig_recentStoreAddItem(self, _cmd, item);
}

// Searches already saved are hidden, not deleted.
static id (*orig_recentStoreRecentItems)(id, SEL) = NULL;
static id replaced_recentStoreRecentItems(id self, SEL _cmd) {
    if (SPKHideRecentSearchesPreferenceEnabled()) {
        return @[];
    }
    return orig_recentStoreRecentItems(self, _cmd);
}

static id (*orig_recentStoreAllItems)(id, SEL) = NULL;
static id replaced_recentStoreAllItems(id self, SEL _cmd) {
    if (SPKHideRecentSearchesPreferenceEnabled()) {
        return @[];
    }
    return orig_recentStoreAllItems(self, _cmd);
}

static id (*orig_recentStoreSetOfAllItems)(id, SEL) = NULL;
static id replaced_recentStoreSetOfAllItems(id self, SEL _cmd) {
    if (SPKHideRecentSearchesPreferenceEnabled()) {
        return [NSMutableOrderedSet orderedSet];
    }
    return orig_recentStoreSetOfAllItems(self, _cmd);
}

#pragma mark - IGBlendedSearchRecentItemsOrderStore (main search null state)

// The main search reads its list from here.
static id (*orig_blendedStoreRecentItems)(id, SEL) = NULL;
static id replaced_blendedStoreRecentItems(id self, SEL _cmd) {
    if (SPKHideRecentSearchesPreferenceEnabled()) {
        return @[];
    }
    return orig_blendedStoreRecentItems(self, _cmd);
}

#pragma mark - IGDirectRecipientRecentSearchStorage (DM recipient search bar)

static void (*orig_directProcessRecents)(id, SEL, id) = NULL;
static void replaced_directProcessRecents(id self, SEL _cmd, id recipients) {
    if (SPKHideRecentSearchesPreferenceEnabled()) {
        return;
    }
    orig_directProcessRecents(self, _cmd, recipients);
}

// The recent people of the message search.
static BOOL (*orig_directIsEmpty)(id, SEL) = NULL;
static BOOL replaced_directIsEmpty(id self, SEL _cmd) {
    if (SPKHideRecentSearchesPreferenceEnabled()) {
        return YES;
    }
    return orig_directIsEmpty(self, _cmd);
}

#pragma mark - IGAudioSearchResultsViewController (music search)

// Instagram asks its server for the recent music searches, unless this value is off.
static void (*orig_audioSearchViewDidLoad)(id, SEL) = NULL;
static void replaced_audioSearchViewDidLoad(id self, SEL _cmd) {
    Ivar enabled = SPKHideRecentSearchesPreferenceEnabled() ? class_getInstanceVariable(object_getClass(self), "_recentsEnabled") : NULL;
    if (enabled)
        *(BOOL *)((uint8_t *)(__bridge void *)self + ivar_getOffset(enabled)) = NO;
    orig_audioSearchViewDidLoad(self, _cmd);
}

// The other design of this page: the recent searches come first, then the moods. What is between
// their two titles is hidden, and the rest moves up.
static void (*orig_audioNullStateLayout)(id, SEL) = NULL;
static void replaced_audioNullStateLayout(id self, SEL _cmd) {
    orig_audioNullStateLayout(self, _cmd);
    if (!SPKHideRecentSearchesPreferenceEnabled())
        return;

    UIView *title = [SPKUtils getIvarForObj:self name:"recentsHeader"];
    UIView *nextTitle = [SPKUtils getIvarForObj:self name:"vibesHeader"];
    if (![title isKindOfClass:UIView.class] || !title.superview)
        return;

    CGFloat top = CGRectGetMinY(title.frame);
    CGFloat bottom = CGFLOAT_MAX;
    if ([nextTitle isKindOfClass:UIView.class] && nextTitle.superview == title.superview && !nextTitle.hidden) {
        bottom = CGRectGetMinY(nextTitle.frame);
        if (bottom <= top + 0.5)
            return;
    }

    for (UIView *view in title.superview.subviews) {
        CGRect frame = view.frame;
        if (CGRectGetMinY(frame) < top)
            continue;
        if (CGRectGetMinY(frame) < bottom) {
            view.hidden = YES;
        } else {
            frame.origin.y -= bottom - top;
            view.frame = frame;
        }
    }
}

#pragma mark - Installation

static void SPKHookIfPresent(Class cls, NSString *selectorName, IMP replacement, void *origStore) {
    if (!cls)
        return;
    SEL selector = NSSelectorFromString(selectorName);
    if (!class_getInstanceMethod(cls, selector))
        return;
    MSHookMessageEx(cls, selector, replacement, (IMP *)origStore);
}

void SPKInstallHideRecentSearchesHooksIfEnabled(void) {
    if (!SPKHideRecentSearchesPreferenceEnabled())
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        // A search is never added to the recents.
        Class routerClass = SPKResolveIGClass(@"IGSearchEntityRouter.IGSearchEntityRouter");
        SPKHookIfPresent(routerClass,
                         @"initWithUserSession:analyticsModule:shouldAddToRecents:",
                         (IMP)replaced_searchRouterInit3, &orig_searchRouterInit3);
        SPKHookIfPresent(routerClass,
                         @"initWithUserSession:analyticsModule:shouldAddToRecents:mode:",
                         (IMP)replaced_searchRouterInit4, &orig_searchRouterInit4);

        // New searches are not saved.
        Class recentStoreClass = SPKResolveIGClass(@"IGRecentSearchStore.IGRecentSearchStore");
        SPKHookIfPresent(recentStoreClass, @"addItem:",
                         (IMP)replaced_recentStoreAddItem, &orig_recentStoreAddItem);
        SPKHookIfPresent(recentStoreClass, @"recentItems",
                         (IMP)replaced_recentStoreRecentItems, &orig_recentStoreRecentItems);
        SPKHookIfPresent(recentStoreClass, @"allItems",
                         (IMP)replaced_recentStoreAllItems, &orig_recentStoreAllItems);
        SPKHookIfPresent(recentStoreClass, @"setOfAllItems",
                         (IMP)replaced_recentStoreSetOfAllItems, &orig_recentStoreSetOfAllItems);

        // The list shown before typing.
        Class blendedStoreClass = SPKResolveIGClass(@"IGRecentSearchStores.IGBlendedSearchRecentItemsOrderStore");
        SPKHookIfPresent(blendedStoreClass, @"recentItems",
                         (IMP)replaced_blendedStoreRecentItems, &orig_blendedStoreRecentItems);

        // Recent people in messages are not saved.
        Class directStorageClass = NSClassFromString(@"IGDirectRecipientRecentSearchStorage");
        SPKHookIfPresent(directStorageClass, @"_processRecentlySelectedRecipients:",
                         (IMP)replaced_directProcessRecents, &orig_directProcessRecents);
        SPKHookIfPresent(directStorageClass, @"isEmpty",
                         (IMP)replaced_directIsEmpty, &orig_directIsEmpty);

        // Recent music searches are not shown.
        SPKHookIfPresent(NSClassFromString(@"IGAudioSearchResultsViewController"), @"viewDidLoad",
                         (IMP)replaced_audioSearchViewDidLoad, &orig_audioSearchViewDidLoad);
        SPKHookIfPresent(SPKResolveIGClass(@"IGAudioBrowserSearch.IGAudioBrowserSearchNullStateViewController"), @"viewDidLayoutSubviews",
                         (IMP)replaced_audioNullStateLayout, &orig_audioNullStateLayout);
    });
}
