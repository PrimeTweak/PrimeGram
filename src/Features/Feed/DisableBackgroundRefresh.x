// Keeps the feed from refreshing by itself, or when its tab is tapped again.

#import "../../InstagramHeaders.h"
#import "../../Utils.h"
#import <objc/runtime.h>
#import <substrate.h>

static BOOL spkDisableBgRefresh(void) {
    return [SPKUtils getBoolPref:@"feed_disable_bg_refresh"];
}

static BOOL spkDisableHomeRefresh(void) {
    return [SPKUtils getBoolPref:@"feed_disable_home_refresh"];
}

static BOOL spkDisableReelsRefresh(void) {
    return [SPKUtils getBoolPref:@"reels_disable_tab_refresh"];
}

// A very long delay when the option is on, -1 to keep Instagram's.
static double spkOverrideInterval(void) {
    if (spkDisableBgRefresh())
        return 999999.0;
    return -1.0;
}

// MARK: - Delay between refreshes

static double (*orig_wsRefresh)(id, SEL, id, id);
static double new_wsRefresh(id self, SEL _cmd, id config, id store) {
    double override = spkOverrideInterval();
    return override > 0.0 ? override : orig_wsRefresh(self, _cmd, config, store);
}

static double (*orig_wsBgRefresh)(id, SEL, id, id);
static double new_wsBgRefresh(id self, SEL _cmd, id config, id store) {
    double override = spkOverrideInterval();
    return override > 0.0 ? override : orig_wsBgRefresh(self, _cmd, config, store);
}

static double (*orig_peakWsRefresh)(id, SEL, double, id, id);
static double new_peakWsRefresh(id self, SEL _cmd, double interval, id config, id store) {
    double override = spkOverrideInterval();
    return override > 0.0 ? override : orig_peakWsRefresh(self, _cmd, interval, config, store);
}

static double (*orig_peakWsBgRefresh)(id, SEL, id, id);
static double new_peakWsBgRefresh(id self, SEL _cmd, id config, id store) {
    double override = spkOverrideInterval();
    return override > 0.0 ? override : orig_peakWsBgRefresh(self, _cmd, config, store);
}

static void SPKHookRefreshInterval(Class metaClass, SEL selector, IMP replacement, IMP *original) {
    if (class_getInstanceMethod(metaClass, selector))
        MSHookMessageEx(metaClass, selector, replacement, original);
}

static void SPKInstallRefreshUtilityHooks(void) {
    Class refreshUtilityClass = NSClassFromString(@"IGMainFeedViewModelUtility.IGMainFeedRefreshUtility");
    if (!refreshUtilityClass)
        return;
    Class metaClass = object_getClass(refreshUtilityClass);
    SPKHookRefreshInterval(metaClass, @selector(warmStartRefreshIntervalWithMobileConfig:feedRefreshInstructionsStore:),
                           (IMP)new_wsRefresh, (IMP *)&orig_wsRefresh);
    SPKHookRefreshInterval(metaClass, @selector(warmStartBackgroundRefreshIntervalWithMobileConfig:feedRefreshInstructionsStore:),
                           (IMP)new_wsBgRefresh, (IMP *)&orig_wsBgRefresh);
    SPKHookRefreshInterval(metaClass, @selector(onPeakWarmStartRefreshIntervalWithWarmStartFetchInterval:mobileConfig:feedRefreshInstructionsStore:),
                           (IMP)new_peakWsRefresh, (IMP *)&orig_peakWsRefresh);
    SPKHookRefreshInterval(metaClass, @selector(onPeakWarmStartBackgroundRefreshIntervalWithMobileConfig:feedRefreshInstructionsStore:),
                           (IMP)new_peakWsBgRefresh, (IMP *)&orig_peakWsBgRefresh);
}

// MARK: - Coming back to the app

%group SPKHotStartRefreshHooks

// Coming back after a short time has its own refresh, which does not use the delays above.
%hook IGMainFeedViewModel
- (BOOL)shouldRefreshFeedOnHotStart {
    return spkDisableBgRefresh() ? NO : %orig;
}

- (void)fetchFeedOnHotStartIfNeededWithTimeSinceBackground:(double)seconds didResetToFeed:(BOOL)didReset willResetToFeed:(BOOL)willReset isOnMainFeedTimeline:(BOOL)onFeed {
    if (!spkDisableBgRefresh())
        %orig;
}
%end

%hook IGTempHCImmersiveFeedViewModel
- (BOOL)shouldRefreshFeedOnHotStart {
    return spkDisableBgRefresh() ? NO : %orig;
}

- (void)fetchFeedOnHotStartIfNeededWithTimeSinceBackground:(double)seconds didResetToFeed:(BOOL)didReset willResetToFeed:(BOOL)willReset isOnMainFeedTimeline:(BOOL)onFeed {
    if (!spkDisableBgRefresh())
        %orig;
}
%end

%end

// MARK: - Tapping a tab again

// Instagram has several home pages, depending on the account.
static BOOL spkIsHomeFeed(UIViewController *controller) {
    NSString *name = controller ? NSStringFromClass([controller class]) : @"";
    return [name containsString:@"MainFeed"] || [name containsString:@"HomeFeed"] ||
           [name containsString:@"HomeSundialFeed"] || [name containsString:@"ImmersiveFeedHome"];
}

%group SPKTabRetapHooks

%hook IGTabBarController

- (void)_timelineButtonPressed {
    if (!spkDisableHomeRefresh()) {
        %orig;
        return;
    }

    UIViewController *selected = nil;
    if ([self respondsToSelector:@selector(selectedViewController)]) {
        selected = [self valueForKey:@"selectedViewController"];
    }

    UIViewController *top = [selected isKindOfClass:[UINavigationController class]]
                                ? [(UINavigationController *)selected topViewController]
                                : selected;
    if (!spkIsHomeFeed(top)) {
        %orig;
        return;
    }

    NSMutableArray *queue = [NSMutableArray array];
    if (top.view)
        [queue addObject:top.view];
    NSInteger scanned = 0;
    while (queue.count > 0 && scanned < 40) {
        UIView *current = queue.firstObject;
        [queue removeObjectAtIndex:0];
        scanned++;

        if ([current isKindOfClass:[UICollectionView class]]) {
            UIScrollView *scrollView = (UIScrollView *)current;
            CGPoint topOffset = CGPointMake(0.0, -scrollView.adjustedContentInset.top);
            [scrollView setContentOffset:topOffset animated:YES];
            return;
        }

        [queue addObjectsFromArray:current.subviews];
    }
}

- (void)_discoverVideoButtonPressed {
    if (!spkDisableReelsRefresh()) {
        %orig;
        return;
    }

    UIViewController *selected = nil;
    if ([self respondsToSelector:@selector(selectedViewController)]) {
        selected = [self valueForKey:@"selectedViewController"];
    }

    UIViewController *top = [selected isKindOfClass:[UINavigationController class]]
                                ? [(UINavigationController *)selected topViewController]
                                : selected;
    NSString *topClass = top ? NSStringFromClass([top class]) : @"";
    BOOL onReelsTab = [topClass containsString:@"Sundial"] ||
                      [topClass containsString:@"Reels"] ||
                      [topClass containsString:@"DiscoverVideo"];
    if (!onReelsTab) {
        %orig;
        return;
    }
}

%end

%end

// Installed at launch, before the first refresh.
%ctor {
    SPKInstallRefreshUtilityHooks();
    %init(SPKHotStartRefreshHooks);
    %init(SPKTabRetapHooks);
}
