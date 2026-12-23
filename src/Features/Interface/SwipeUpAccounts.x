#import <objc/message.h>
#import <objc/runtime.h>

#import "../../InstagramHeaders.h"
#import "../../Utils.h"

static const void *kSPKSwipeUpAccountsKey = &kSPKSwipeUpAccountsKey;

@interface SPKSwipeUpAccountsTarget : NSObject <UIGestureRecognizerDelegate>
@end

@implementation SPKSwipeUpAccountsTarget

+ (instancetype)shared {
    static SPKSwipeUpAccountsTarget *target;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        target = [SPKSwipeUpAccountsTarget new];
    });
    return target;
}

- (void)swiped:(UISwipeGestureRecognizer *)gesture {
    IGTabBarController *controller = objc_getAssociatedObject(gesture, kSPKSwipeUpAccountsKey);
    SEL show = NSSelectorFromString(@"showAccountSwitcher");
    if ([controller respondsToSelector:show])
        ((void (*)(id, SEL))objc_msgSend)(controller, show);
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture {
    return [SPKUtils getBoolPref:@"interface_swipe_up_accounts"];
}

// Taps, holds and Instagram's sideways swipe keep working.
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return YES;
}

@end

static void SPKAddSwipeUpAccounts(IGTabBarController *controller) {
    UIView *tabBar = [controller respondsToSelector:@selector(tabBar)] ? controller.tabBar : nil;
    if (![tabBar isKindOfClass:UIView.class] || objc_getAssociatedObject(tabBar, kSPKSwipeUpAccountsKey))
        return;
    UISwipeGestureRecognizer *swipe = [[UISwipeGestureRecognizer alloc] initWithTarget:[SPKSwipeUpAccountsTarget shared] action:@selector(swiped:)];
    swipe.direction = UISwipeGestureRecognizerDirectionUp;
    swipe.delegate = [SPKSwipeUpAccountsTarget shared];
    // The controller owns the bar, which owns the gesture.
    objc_setAssociatedObject(swipe, kSPKSwipeUpAccountsKey, controller, OBJC_ASSOCIATION_ASSIGN);
    objc_setAssociatedObject(tabBar, kSPKSwipeUpAccountsKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [tabBar addGestureRecognizer:swipe];
}

static void SPKAddSwipeUpAccountsBelow(UIViewController *controller) {
    if ([controller isKindOfClass:NSClassFromString(@"IGTabBarController")]) {
        SPKAddSwipeUpAccounts((IGTabBarController *)controller);
        return;
    }
    for (UIViewController *child in controller.childViewControllers)
        SPKAddSwipeUpAccountsBelow(child);
}

%group SPKSwipeUpAccountsHooks

%hook IGTabBarController
- (void)viewDidLayoutSubviews {
    %orig;
    SPKAddSwipeUpAccounts(self);
}
%end

%end

void SPKInstallSwipeUpAccountsHooksIfEnabled(void) {
    if (![SPKUtils getBoolPref:@"interface_swipe_up_accounts"])
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKSwipeUpAccountsHooks);
        // The tab bar is usually on screen already.
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class])
                continue;
            for (UIWindow *window in ((UIWindowScene *)scene).windows)
                SPKAddSwipeUpAccountsBelow(window.rootViewController);
        }
    });
}
