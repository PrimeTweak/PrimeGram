// Opens the original post over the Gallery instead of closing it. Instagram builds the page; it
// is caught on its way to the feed and shown on a stack of its own.

#import "../../Utils.h"

#import <UIKit/UIKit.h>

// How long to wait for the page. It usually takes less than a tenth of a second.
static const NSTimeInterval kSPKOpenPostCaptureWindow = 2.5;

static void (^spk_openPostOnDismiss)(void) = nil;
static NSDate *spk_openPostWindowExpiry = nil;
static __weak UIViewController *spk_openPostPresenter = nil;
// The page expected: a post, or a sound.
static Class spk_openPostCaptureClass = Nil;
static void (^spk_openPostFallback)(void) = nil;
// The wait can be over while the answer is still due.
static BOOL spk_openPostPending = NO;
// Without these hooks, nothing would catch the page, so nothing is attempted.
static BOOL spk_openPostHooksInstalled = NO;

void SPKOpenPostArmRouterHomeGuard(void);

static BOOL SPKOpenPostWindowIsArmed(void) {
    return spk_openPostPending && spk_openPostWindowExpiry != nil && spk_openPostWindowExpiry.timeIntervalSinceNow > 0;
}

static void SPKOpenPostDisarm(void) {
    spk_openPostPending = NO;
    spk_openPostWindowExpiry = nil;
    spk_openPostPresenter = nil;
    spk_openPostCaptureClass = Nil;
    spk_openPostFallback = nil;
    spk_openPostOnDismiss = nil;
}

// When the page was not caught, closes the Gallery so the page behind it is visible.
static void SPKOpenPostFallbackIfStillArmed(void) {
    if (!spk_openPostPending)
        return;
    void (^fallback)(void) = spk_openPostFallback;
    SPKOpenPostDisarm();
    if (fallback)
        fallback();
}

// Only links that open a page of their own. A web link to a post opens in the feed.
static Class SPKOpenPostCaptureClassForURL(NSURL *url) {
    NSString *scheme = url.scheme.lowercaseString ?: @"";
    if ([scheme isEqualToString:@"instagram"] && [url.host.lowercaseString isEqualToString:@"media"])
        return objc_getClass("IGSingleFeedViewController");
    if ([scheme isEqualToString:@"http"] || [scheme isEqualToString:@"https"]) {
        NSMutableArray<NSString *> *segments = [NSMutableArray array];
        for (NSString *segment in [url.path componentsSeparatedByString:@"/"]) {
            if (segment.length > 0)
                [segments addObject:segment.lowercaseString];
        }
        if (segments.count >= 3 && [segments[0] isEqualToString:@"reels"] && [segments[1] isEqualToString:@"audio"])
            return objc_getClass("IGAudioPageViewController");
    }
    return Nil;
}

static BOOL SPKOpenPostIsAwaitedPage(UIViewController *controller) {
    if (!spk_openPostCaptureClass)
        return NO;
    if ([controller isKindOfClass:spk_openPostCaptureClass])
        return YES;
    // Instagram has a second version of the post page, used on some accounts.
    Class secondPage = objc_getClass("_TtC12IGSingleFeed31IGSingleFeedViewControllerSwift");
    return spk_openPostCaptureClass == objc_getClass("IGSingleFeedViewController") && [controller isKindOfClass:secondPage];
}

BOOL SPKOpenPostPushMediaURL(NSURL *url, UIViewController *presentingVC, void (^fallback)(void), void (^onDismiss)(void)) {
    if (!url || !presentingVC) {
        return NO;
    }
    Class captureClass = SPKOpenPostCaptureClassForURL(url);
    if (!captureClass) {
        return NO;
    }
    if (!spk_openPostHooksInstalled) {
        return NO;
    }
    spk_openPostPresenter = presentingVC;
    spk_openPostCaptureClass = captureClass;
    spk_openPostFallback = [fallback copy];
    spk_openPostOnDismiss = [onDismiss copy];
    spk_openPostWindowExpiry = [NSDate dateWithTimeIntervalSinceNow:kSPKOpenPostCaptureWindow];
    spk_openPostPending = YES;
    SPKOpenPostArmRouterHomeGuard();

    // Nothing is closed, since the page never shows behind.
    BOOL routed = [SPKUtils openInstagramMediaURL:url dismissingPresentedViewControllers:NO];
    if (!routed) {
        SPKOpenPostDisarm();
        return NO;
    }

    // A little after the wait, so it has surely ended.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((kSPKOpenPostCaptureWindow + 0.3) * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
                       SPKOpenPostFallbackIfStillArmed();
                   });
    return YES;
}

%group SPKOpenPostNativePush

// Placed on the parent class, the one that has this method.
%hook UINavigationController

- (void)pushViewController:(UIViewController *)viewController animated:(BOOL)animated {
    if (!SPKOpenPostWindowIsArmed()) {
        %orig;
        return;
    }
    if (!SPKOpenPostIsAwaitedPage(viewController)) {
        %orig;
        return;
    }

    UIViewController *presenter = spk_openPostPresenter;
    void (^onDismiss)(void) = spk_openPostOnDismiss;
    if (!presenter || !presenter.view.window) {
        // The Gallery is closed: the page opens normally.
        SPKOpenPostDisarm();
        %orig;
        return;
    }

    // The page does not go to the feed.
    SPKOpenPostDisarm();

    // On the next turn, since iOS is still busy with the first navigation.
    dispatch_async(dispatch_get_main_queue(), ^{
        if (![SPKUtils pushViewControllerOnNativeHost:viewController
                                  fromViewController:presenter
                                           onDismiss:onDismiss]) {
            UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:viewController];
            nav.modalPresentationStyle = UIModalPresentationFullScreen;
            [presenter presentViewController:nav animated:YES completion:nil];
        }
    });
}

%end

// Before opening a link, Instagram closes whatever is on screen. While a page is expected, the
// screen that will receive it stays open; it can be anywhere under the one being closed.
static BOOL SPKOpenPostViewControllerContains(UIViewController *root, UIViewController *target) {
    if (!root || !target)
        return NO;
    if (root == target)
        return YES;
    for (UIViewController *child in root.childViewControllers) {
        if (SPKOpenPostViewControllerContains(child, target))
            return YES;
    }
    // Asked once, or the same screens would be checked again and again.
    UIViewController *presented = root.presentedViewController;
    if (presented.presentingViewController != root)
        return NO;
    return SPKOpenPostViewControllerContains(presented, target);
}

static BOOL SPKOpenPostPresentsPendingPresenter(UIViewController *presented) {
    return SPKOpenPostViewControllerContains(presented, spk_openPostPresenter);
}

%hook UIViewController

- (void)dismissViewControllerAnimated:(BOOL)animated completion:(void (^)(void))completion {
    if (SPKOpenPostWindowIsArmed() && SPKOpenPostPresentsPendingPresenter(self.presentedViewController)) {
        // Instagram waits for this to continue.
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), completion);
        }
        return;
    }
    %orig;
}

%end

%end

// Before opening a link, Instagram also scrolls the feed to the top and refreshes it. Those
// calls are ignored for two seconds.

static const NSTimeInterval kSPKRouterHomeGuardWindow = 2.0;
static NSDate *spk_routerHomeGuardExpiry = nil;

void SPKOpenPostArmRouterHomeGuard(void) {
    spk_routerHomeGuardExpiry = [NSDate dateWithTimeIntervalSinceNow:kSPKRouterHomeGuardWindow];
}

static BOOL SPKRouterHomeGuardIsArmed(void) {
    if (SPKOpenPostWindowIsArmed())
        return YES;
    return spk_routerHomeGuardExpiry != nil && spk_routerHomeGuardExpiry.timeIntervalSinceNow > 0;
}

typedef NS_ENUM(NSUInteger, SPKRouterHomeGuardSlot) {
    SPKRouterHomeGuardSlotHomeTap,
    SPKRouterHomeGuardSlotResetTap,
    SPKRouterHomeGuardSlotScrollToTop,
    SPKRouterHomeGuardSlotTappedTabBar,
    SPKRouterHomeGuardSlotHomeButtonScroll,
    SPKRouterHomeGuardSlotRefresh,
    SPKRouterHomeGuardSlotCount,
};

static const char *const kSPKRouterHomeGuardClassNames[] = {
    "IGMainFeedViewController",
    "IGMainFeedViewController_objc",
    "_TtC15IGMainFeedSwift30IGMainFeedViewController_swift",
    "_TtC14IGHomeMainFeed28IGHomeMainFeedViewController",
};
#define SPK_ROUTER_HOME_GUARD_CLASS_COUNT (sizeof(kSPKRouterHomeGuardClassNames) / sizeof(kSPKRouterHomeGuardClassNames[0]))

static IMP spk_routerHomeGuardOrig[SPK_ROUTER_HOME_GUARD_CLASS_COUNT][SPKRouterHomeGuardSlotCount];
static Class spk_routerHomeGuardClasses[SPK_ROUTER_HOME_GUARD_CLASS_COUNT];

// The original method of the class that was changed.
static IMP SPKRouterHomeGuardOrig(id self, SPKRouterHomeGuardSlot slot) {
    for (Class cls = object_getClass(self); cls; cls = class_getSuperclass(cls)) {
        for (NSUInteger i = 0; i < SPK_ROUTER_HOME_GUARD_CLASS_COUNT; i++) {
            if (spk_routerHomeGuardClasses[i] == cls && spk_routerHomeGuardOrig[i][slot])
                return spk_routerHomeGuardOrig[i][slot];
        }
    }
    return NULL;
}

static void spk_guardHomeTap(id self, SEL _cmd, id mediaID, id shortcode, id url) {
    if (SPKRouterHomeGuardIsArmed()) {
        return;
    }
    IMP orig = SPKRouterHomeGuardOrig(self, SPKRouterHomeGuardSlotHomeTap);
    if (orig)
        ((void (*)(id, SEL, id, id, id))orig)(self, _cmd, mediaID, shortcode, url);
}

static void spk_guardResetTap(id self, SEL _cmd, BOOL reset) {
    if (SPKRouterHomeGuardIsArmed()) {
        return;
    }
    IMP orig = SPKRouterHomeGuardOrig(self, SPKRouterHomeGuardSlotResetTap);
    if (orig)
        ((void (*)(id, SEL, BOOL))orig)(self, _cmd, reset);
}

static void spk_guardScrollToTop(id self, SEL _cmd, BOOL animated) {
    if (SPKRouterHomeGuardIsArmed()) {
        return;
    }
    IMP orig = SPKRouterHomeGuardOrig(self, SPKRouterHomeGuardSlotScrollToTop);
    if (orig)
        ((void (*)(id, SEL, BOOL))orig)(self, _cmd, animated);
}

// The refresh that comes with a tap on Home.
static const long long kSPKRouterHomeGuardRefreshReason = 5;

static void spk_guardRefresh(id self, SEL _cmd, long long reason, BOOL animated) {
    if (reason == kSPKRouterHomeGuardRefreshReason && SPKRouterHomeGuardIsArmed()) {
        return;
    }
    IMP orig = SPKRouterHomeGuardOrig(self, SPKRouterHomeGuardSlotRefresh);
    if (orig)
        ((void (*)(id, SEL, long long, BOOL))orig)(self, _cmd, reason, animated);
}

static void spk_guardVoid(id self, SEL _cmd, SPKRouterHomeGuardSlot slot) {
    if (SPKRouterHomeGuardIsArmed()) {
        return;
    }
    IMP orig = SPKRouterHomeGuardOrig(self, slot);
    if (orig)
        ((void (*)(id, SEL))orig)(self, _cmd);
}

static void spk_guardTappedTabBar(id self, SEL _cmd) {
    spk_guardVoid(self, _cmd, SPKRouterHomeGuardSlotTappedTabBar);
}

static void spk_guardHomeButtonScroll(id self, SEL _cmd) {
    spk_guardVoid(self, _cmd, SPKRouterHomeGuardSlotHomeButtonScroll);
}

// Only classes that have the method themselves.
static BOOL SPKClassImplementsSelector(Class cls, SEL selector) {
    unsigned int count = 0;
    Method *methods = class_copyMethodList(cls, &count);
    BOOL found = NO;
    for (unsigned int i = 0; i < count && !found; i++) {
        found = method_getName(methods[i]) == selector;
    }
    free(methods);
    return found;
}

static void SPKInstallRouterHomeGuard(void) {
    struct {
        SEL selector;
        IMP replacement;
    } const slots[SPKRouterHomeGuardSlotCount] = {
        [SPKRouterHomeGuardSlotHomeTap] = {@selector(handleTapOnHomeTabWithHoistedMediaID:hoistedMediaShortcode:deeplinkURL:), (IMP)spk_guardHomeTap},
        [SPKRouterHomeGuardSlotResetTap] = {NSSelectorFromString(@"handleTapOnHomeTabWithResetInjectedMedias:"), (IMP)spk_guardResetTap},
        [SPKRouterHomeGuardSlotScrollToTop] = {@selector(scrollToTopAnimated:), (IMP)spk_guardScrollToTop},
        [SPKRouterHomeGuardSlotTappedTabBar] = {NSSelectorFromString(@"scrollToTopOnTappedTabBar"), (IMP)spk_guardTappedTabBar},
        [SPKRouterHomeGuardSlotHomeButtonScroll] = {NSSelectorFromString(@"handleScrollToTopOnHomeButtonOrIconTapWithManualScroll"), (IMP)spk_guardHomeButtonScroll},
        [SPKRouterHomeGuardSlotRefresh] = {NSSelectorFromString(@"refreshFeedWithFetchReason:animated:"), (IMP)spk_guardRefresh},
    };
    for (NSUInteger i = 0; i < SPK_ROUTER_HOME_GUARD_CLASS_COUNT; i++) {
        Class cls = objc_getClass(kSPKRouterHomeGuardClassNames[i]);
        if (!cls)
            continue;
        spk_routerHomeGuardClasses[i] = cls;
        for (NSUInteger slot = 0; slot < SPKRouterHomeGuardSlotCount; slot++) {
            if (!SPKClassImplementsSelector(cls, slots[slot].selector))
                continue;
            MSHookMessageEx(cls, slots[slot].selector, slots[slot].replacement, &spk_routerHomeGuardOrig[i][slot]);
        }
    }
}

void SPKInstallOpenPostNativePushHooksIfNeeded(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        if (objc_getClass("IGNavigationController")) {
            %init(SPKOpenPostNativePush);
            spk_openPostHooksInstalled = YES;
        }
        SPKInstallRouterHomeGuard();
    });
}
