#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <substrate.h>

#import "../../InstagramHeaders.h"
#import "../../Utils.h"

static void (*orig_inboxPullToRefreshIfPossible)(id, SEL) = NULL;
static void (*orig_networkingCoordinatorPullToRefreshIfPossible)(id, SEL) = NULL;
static BOOL sSPKDMRefreshBypassing = NO;
static BOOL sSPKDMRefreshAlertVisible = NO;

// Asks before the inbox refreshes. Every way to refresh it goes through this object.
typedef BOOL (*SPKExecutePTRIMP)(id, SEL, id, BOOL, id);

static struct {
    __unsafe_unretained Class cls;
    SPKExecutePTRIMP orig;
} sSPKExecutePTROrigs[4];
static NSUInteger sSPKExecutePTROrigCount = 0;

static SPKExecutePTRIMP SPKDMLookupExecutePTROrig(id self) {
    for (NSUInteger i = 0; i < sSPKExecutePTROrigCount; i++) {
        if ([self isKindOfClass:sSPKExecutePTROrigs[i].cls])
            return sSPKExecutePTROrigs[i].orig;
    }
    return NULL;
}

// The refresh control that is turning. It cannot always be found on screen, so it is remembered
// when it starts.
static __weak IGRefreshControl *sSPKLoadingRefreshControl = nil;
static void (*orig_refreshControlStartLoading)(id, SEL, BOOL) = NULL;
static void (*orig_refreshControlDidEndDragging)(id, SEL) = NULL;
static void (*orig_refreshControlDidScroll)(id, SEL) = NULL;

static long long SPKDMRefreshStateOf(IGRefreshControl *control) {
    if (![control respondsToSelector:@selector(refreshState)])
        return 0;
    return ((long long (*)(id, SEL))objc_msgSend)(control, @selector(refreshState));
}

// It starts by itself or with a drag, so the three ways are watched.
static void replaced_refreshControlStartLoading(id self, SEL _cmd, BOOL animated) {
    sSPKLoadingRefreshControl = (IGRefreshControl *)self;
    if (orig_refreshControlStartLoading)
        orig_refreshControlStartLoading(self, _cmd, animated);
}

static void replaced_refreshControlDidEndDragging(id self, SEL _cmd) {
    sSPKLoadingRefreshControl = (IGRefreshControl *)self;
    if (orig_refreshControlDidEndDragging)
        orig_refreshControlDidEndDragging(self, _cmd);
}

static void replaced_refreshControlDidScroll(id self, SEL _cmd) {
    sSPKLoadingRefreshControl = (IGRefreshControl *)self;
    if (orig_refreshControlDidScroll)
        orig_refreshControlDidScroll(self, _cmd);
}

static IGRefreshControl *SPKDMFindIGRefreshControl(id self, id arg) {
    // Is it the refresh control itself?
    Class igRefreshControlClass = NSClassFromString(@"IGRefreshControl");
    if (arg && igRefreshControlClass && [arg isKindOfClass:igRefreshControlClass])
        return (IGRefreshControl *)arg;

    // The inbox remembers it.
    if ([self isKindOfClass:[UIViewController class]]) {
        id control = [SPKUtils getIvarForObj:self name:"refreshControl"];
        if (igRefreshControlClass && [control isKindOfClass:igRefreshControlClass])
            return (IGRefreshControl *)control;
    }

    return nil;
}

static IGRefreshControl *SPKDMSearchIGRefreshControlInView(UIView *view, Class igRefreshControlClass, NSUInteger depth) {
    if (!view || depth > 12)
        return nil;
    for (UIView *subview in view.subviews) {
        if ([subview isKindOfClass:igRefreshControlClass])
            return (IGRefreshControl *)subview;
        IGRefreshControl *found = SPKDMSearchIGRefreshControlInView(subview, igRefreshControlClass, depth + 1);
        if (found)
            return found;
    }
    return nil;
}

// Searches the screen for it.
static IGRefreshControl *SPKDMFindIGRefreshControlInWindows(void) {
    Class igRefreshControlClass = NSClassFromString(@"IGRefreshControl");
    if (!igRefreshControlClass)
        return nil;

    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] || scene.activationState != UISceneActivationStateForegroundActive)
            continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            IGRefreshControl *found = SPKDMSearchIGRefreshControlInView(window, igRefreshControlClass, 0);
            if (found)
                return found;
        }
    }
    return nil;
}

// Tells Instagram that the refresh is over, or the inbox would keep its empty space at the top.
static BOOL SPKDMNotifyInboxRefreshEnded(id target) {
    if (![target isKindOfClass:[UIViewController class]])
        return NO;

    SEL didFetch = NSSelectorFromString(@"inboxPullToRefreshCoordinatorDidFetchInbox:");
    if ([target respondsToSelector:didFetch]) {
        id coordinator = [SPKUtils getIvarForObj:[SPKUtils getIvarForObj:target name:"inboxSession"] name:"pullToRefreshCoordinator"];
        ((void (*)(id, SEL, id))objc_msgSend)(target, didFetch, coordinator);
        return YES;
    }

    return NO;
}

// Last resort: removes the empty space by hand.
static void SPKDMRestoreIdleContentInset(IGRefreshControl *control, id owner) {
    UIScrollView *scrollView = nil;
    for (UIView *view = control.superview; view; view = view.superview) {
        if ([view isKindOfClass:[UIScrollView class]]) {
            scrollView = (UIScrollView *)view;
            break;
        }
    }
    if (!scrollView)
        return;

    CGFloat idleInset = scrollView.contentInset.top;
    SEL idleSel = NSSelectorFromString(@"idleTopContentInsetForRefreshControl:");
    if ([owner respondsToSelector:idleSel])
        idleInset = ((CGFloat (*)(id, SEL, id))objc_msgSend)(owner, idleSel, control);

    [UIView animateWithDuration:0.25 animations:^{
        UIEdgeInsets insets = scrollView.contentInset;
        insets.top = idleInset;
        scrollView.contentInset = insets;

        CGPoint offset = scrollView.contentOffset;
        if (offset.y < -idleInset) {
            offset.y = -idleInset;
            scrollView.contentOffset = offset;
        }
    }];
}

// Stops the wheel the way Instagram does. It can still be starting, so it is checked again a
// moment later.
static void SPKDMFinishLoadingOnControl(IGRefreshControl *control, id owner) {
    if (!control)
        return;

    long long stateBefore = SPKDMRefreshStateOf(control);
    [control finishLoading];

    __weak id weakOwner = owner;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (SPKDMRefreshStateOf(control) != stateBefore)
            return;
        [control finishLoading];
        if (!SPKDMNotifyInboxRefreshEnded(weakOwner))
            SPKDMRestoreIdleContentInset(control, weakOwner);
    });
}

static void SPKDMEndRefreshIfNeeded(id self, id arg) {
    // The one the inbox knows, else the last one dragged, else the one on screen.
    IGRefreshControl *refreshControl = SPKDMFindIGRefreshControl(self, arg);
    if (!refreshControl)
        refreshControl = sSPKLoadingRefreshControl;
    if (!refreshControl)
        refreshControl = SPKDMFindIGRefreshControlInWindows();
    if (refreshControl) {
        // In the same order as Instagram. The state is read first, before it changes.
        SPKDMNotifyInboxRefreshEnded(self);
        SPKDMFinishLoadingOnControl(refreshControl, self);
        return;
    }

    // The inbox can still end it by itself.
    if (SPKDMNotifyInboxRefreshEnded(self)) {
        return;
    }

    SPKLog(@"Messages", @"No refresh control to cancel in %@", [self class]);
}

static void SPKConfirmDMRefresh(id self, id arg, void (^confirmBlock)(void)) {
    if (sSPKDMRefreshBypassing || ![SPKUtils getBoolPref:@"msgs_confirm_refresh"]) {
        if (confirmBlock)
            confirmBlock();
        return;
    }
    if (sSPKDMRefreshAlertVisible)
        return;

    sSPKDMRefreshAlertVisible = YES;
    [SPKUtils
        showConfirmation:^{
            sSPKDMRefreshAlertVisible = NO;
            sSPKDMRefreshBypassing = YES;
            if (confirmBlock)
                confirmBlock();
            sSPKDMRefreshBypassing = NO;
        }
        cancelHandler:^{
            sSPKDMRefreshAlertVisible = NO;
            SPKDMEndRefreshIfNeeded(self, arg);
        }
        title:@"Refresh the inbox"
        message:@"The messages load again from Instagram, and the unsent ones kept in your chats are lost."];
}

static void replaced_inboxPullToRefreshIfPossible(id self, SEL _cmd) {
    SPKConfirmDMRefresh(self, nil, ^{
        if (orig_inboxPullToRefreshIfPossible)
            orig_inboxPullToRefreshIfPossible(self, _cmd);
    });
}

static void replaced_networkingCoordinatorPullToRefreshIfPossible(id self, SEL _cmd) {
    SPKConfirmDMRefresh(self, nil, ^{
        if (orig_networkingCoordinatorPullToRefreshIfPossible)
            orig_networkingCoordinatorPullToRefreshIfPossible(self, _cmd);
    });
}

static BOOL replaced_executePullToRefreshFull(id self, SEL _cmd, id params, BOOL rightNow, id handler) {
    SPKExecutePTRIMP orig = SPKDMLookupExecutePTROrig(self);

    if (sSPKDMRefreshBypassing || ![SPKUtils getBoolPref:@"msgs_confirm_refresh"])
        return orig ? orig(self, _cmd, params, rightNow, handler) : NO;

    if (sSPKDMRefreshAlertVisible)
        return NO;

    sSPKDMRefreshAlertVisible = YES;
    [SPKUtils
        showConfirmation:^{
            sSPKDMRefreshAlertVisible = NO;
            sSPKDMRefreshBypassing = YES;
            if (orig)
                orig(self, _cmd, params, rightNow, handler);
            sSPKDMRefreshBypassing = NO;
        }
        cancelHandler:^{
            sSPKDMRefreshAlertVisible = NO;
            SPKDMEndRefreshIfNeeded(self, nil);
        }
        title:@"Refresh the inbox"
        message:@"The messages load again from Instagram, and the unsent ones kept in your chats are lost."];

    return NO;
}

static BOOL SPKHookExecutePullToRefreshFull(Class cls) {
    SEL selector = NSSelectorFromString(@"executePullToRefreshWithParams:rightNow:mdcoreThreadListRefreshHandler:");
    if (!cls || !class_getInstanceMethod(cls, selector))
        return NO;
    if (sSPKExecutePTROrigCount >= sizeof(sSPKExecutePTROrigs) / sizeof(sSPKExecutePTROrigs[0]))
        return NO;

    NSUInteger slot = sSPKExecutePTROrigCount;
    sSPKExecutePTROrigs[slot].cls = cls;
    sSPKExecutePTROrigs[slot].orig = NULL;
    MSHookMessageEx(cls, selector, (IMP)replaced_executePullToRefreshFull, (IMP *)&sSPKExecutePTROrigs[slot].orig);
    sSPKExecutePTROrigCount = slot + 1;
    return YES;
}

extern "C" void SPKInstallDMRefreshConfirmHooksIfEnabled(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        Class refreshControlClass = NSClassFromString(@"IGRefreshControl");
        if (refreshControlClass) {
            SEL startLoading = NSSelectorFromString(@"startLoadingAnimated:");
            if (class_getInstanceMethod(refreshControlClass, startLoading)) {
                MSHookMessageEx(refreshControlClass, startLoading,
                                (IMP)replaced_refreshControlStartLoading,
                                (IMP *)&orig_refreshControlStartLoading);
            }
            SEL didEndDragging = NSSelectorFromString(@"scrollViewDidEndDragging");
            if (class_getInstanceMethod(refreshControlClass, didEndDragging)) {
                MSHookMessageEx(refreshControlClass, didEndDragging,
                                (IMP)replaced_refreshControlDidEndDragging,
                                (IMP *)&orig_refreshControlDidEndDragging);
            }
            SEL didScroll = NSSelectorFromString(@"scrollViewDidScroll");
            if (class_getInstanceMethod(refreshControlClass, didScroll)) {
                MSHookMessageEx(refreshControlClass, didScroll,
                                (IMP)replaced_refreshControlDidScroll,
                                (IMP *)&orig_refreshControlDidScroll);
            }
        }

        SEL pullToRefresh = NSSelectorFromString(@"pullToRefreshIfPossible");
        Class inbox = SPKDirectInboxClass();
        if (inbox && class_getInstanceMethod(inbox, pullToRefresh))
            MSHookMessageEx(inbox, pullToRefresh, (IMP)replaced_inboxPullToRefreshIfPossible, (IMP *)&orig_inboxPullToRefreshIfPossible);

        Class networkingCoordinatorClass = NSClassFromString(@"_TtC23IGDirectInboxNetworking34IGDirectInboxNetworkingCoordinator");
        if (networkingCoordinatorClass && class_getInstanceMethod(networkingCoordinatorClass, NSSelectorFromString(@"pullToRefreshIfPossible"))) {
            MSHookMessageEx(networkingCoordinatorClass,
                            NSSelectorFromString(@"pullToRefreshIfPossible"),
                            (IMP)replaced_networkingCoordinatorPullToRefreshIfPossible,
                            (IMP *)&orig_networkingCoordinatorPullToRefreshIfPossible);
        }

        // The last step before the request, whichever inbox is used.
        for (NSString *className in @[ @"IGDirectMDCoreCompositePullToRefreshCoordinator",
                                       @"IGDirectInboxDjangoPullToRefreshCoordinator" ])
            SPKHookExecutePullToRefreshFull(NSClassFromString(className));
    });
}
