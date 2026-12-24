#import "../../Utils.h"
#import "../../Shared/UI/SPKChrome.h"
#import <objc/message.h>
#import <objc/runtime.h>

// Hiding the profile tab also removes the way to Instagram's settings. This button then appears
// on every tab and opens them. It can be dragged aside, and comes back by itself.

static const void *kSPKFloatingButtonAssocKey = &kSPKFloatingButtonAssocKey;
// YES while it is somewhere else.
static const void *kSPKFloatingButtonMovedAssocKey = &kSPKFloatingButtonMovedAssocKey;

static const CGFloat kSPKFloatingButtonDiameter = 44.0;
static const CGFloat kSPKFloatingButtonMargin = 16.0;
// The time before it comes back.
static const NSTimeInterval kSPKFloatingButtonReturnDelay = 4.0;

#pragma mark - Condition

static UIWindow *SPKFloatingButtonHostWindow(void) {
    UIWindow *best = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]])
            continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window.isHidden || window.alpha <= 0.01)
                continue;
            if (window.isKeyWindow)
                return window;
            if (!best)
                best = window;
        }
    }
    return best;
}

// YES while settings are open. Recognized by the class or the title.
static BOOL SPKFloatingButtonSettingsAreOpen(void) {
    UIWindow *window = SPKFloatingButtonHostWindow();
    UIViewController *top = window.rootViewController;
    while (top.presentedViewController)
        top = top.presentedViewController;

    for (UIViewController *controller in @[ top, top.childViewControllers.firstObject ?: top ]) {
        const char *name = class_getName([controller class]);
        if (name && (strstr(name, "IGSettingsHostingController") || strstr(name, "SPKSettings")))
            return YES;
        if ([controller.title isEqualToString:@"Settings and activity"])
            return YES;
        UIViewController *visible = [controller isKindOfClass:[UINavigationController class]]
            ? ((UINavigationController *)controller).topViewController
            : nil;
        if ([visible.title isEqualToString:@"Settings and activity"])
            return YES;
        const char *visibleName = visible ? class_getName([visible class]) : NULL;
        if (visibleName && (strstr(visibleName, "IGSettingsHostingController") || strstr(visibleName, "SPKSettings")))
            return YES;
    }
    return NO;
}

// Shown when the profile tab is hidden and no settings are open.
static BOOL SPKFloatingButtonShouldShow(void) {
    if (![SPKUtils getBoolPref:@"interface_hide_profile_tab"])
        return NO;
    return !SPKFloatingButtonSettingsAreOpen();
}

#pragma mark - Placement


// Where the tab bar starts. It is found by its shape, wide and low at the bottom, since its
// name changes.
static CGFloat SPKFloatingButtonBottomChromeTop(UIView *view, CGFloat screenWidth, CGFloat screenBottom, NSInteger depth) {
    // The tab bar can be very deep.
    if (!view || depth > 16)
        return CGFLOAT_MAX;

    CGFloat top = CGFLOAT_MAX;
    for (UIView *child in view.subviews) {
        if (child.isHidden || child.alpha <= 0.05)
            continue;

        CGRect frame = [child convertRect:child.bounds toView:nil];
        BOOL wide = CGRectGetWidth(frame) >= screenWidth * 0.4;
        BOOL shallow = CGRectGetHeight(frame) >= 28.0 && CGRectGetHeight(frame) <= 140.0;
        BOOL seated = CGRectGetMaxY(frame) >= screenBottom - 90.0 && CGRectGetMaxY(frame) <= screenBottom + 4.0;
        if (wide && shallow && seated)
            top = MIN(top, CGRectGetMinY(frame));

        top = MIN(top, SPKFloatingButtonBottomChromeTop(child, screenWidth, screenBottom, depth + 1));
    }
    return top;
}

// The tab bar can be in another window.
static CGFloat SPKFloatingButtonBottomChromeTopInAllWindows(CGFloat screenWidth, CGFloat screenBottom) {
    CGFloat top = CGFLOAT_MAX;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]])
            continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window.isHidden || window.alpha <= 0.01)
                continue;
            top = MIN(top, SPKFloatingButtonBottomChromeTop(window, screenWidth, screenBottom, 0));
        }
    }
    return top;
}

// The space the screen keeps at the bottom. The higher of both answers is used, so the button
// never covers the tab bar.
static CGFloat SPKFloatingButtonReservedBottomInset(UIWindow *window) {
    UIViewController *controller = window.rootViewController;
    CGFloat inset = 0.0;

    while (controller) {
        inset = MAX(inset, controller.view.safeAreaInsets.bottom);

        UIViewController *next = controller.presentedViewController;
        if (!next && [controller isKindOfClass:[UITabBarController class]])
            next = ((UITabBarController *)controller).selectedViewController;
        if (!next && [controller isKindOfClass:[UINavigationController class]])
            next = ((UINavigationController *)controller).topViewController;
        if (!next)
            next = controller.childViewControllers.lastObject;
        if (next == controller)
            break;
        controller = next;
    }
    return inset;
}

// At the bottom right, above the tab bar.
static CGPoint SPKFloatingButtonHomeCenter(UIView *host) {
    UIEdgeInsets safe = host.safeAreaInsets;
    CGFloat half = kSPKFloatingButtonDiameter / 2.0;

    CGRect screen = [host convertRect:host.bounds toView:nil];
    CGFloat floor = CGRectGetHeight(host.bounds) - safe.bottom;

    CGFloat chromeTop = SPKFloatingButtonBottomChromeTopInAllWindows(CGRectGetWidth(screen),
                                                                    CGRectGetMaxY(screen));
    if (chromeTop < CGFLOAT_MAX)
        floor = MIN(floor, chromeTop - CGRectGetMinY(screen));

    CGFloat reserved = SPKFloatingButtonReservedBottomInset((UIWindow *)host);
    if (reserved > safe.bottom)
        floor = MIN(floor, CGRectGetHeight(host.bounds) - reserved);

    return CGPointMake(CGRectGetWidth(host.bounds) - safe.right - kSPKFloatingButtonMargin - half,
                       floor - kSPKFloatingButtonMargin - half);
}

static void SPKFloatingButtonSendHome(UIView *button, BOOL animated) {
    UIView *host = button.superview;
    if (!host)
        return;

    CGPoint home = SPKFloatingButtonHomeCenter(host);
    if (!animated) {
        button.center = home;
        return;
    }
    [UIView animateWithDuration:0.32
                          delay:0.0
         usingSpringWithDamping:0.86
          initialSpringVelocity:0.0
                        options:UIViewAnimationOptionBeginFromCurrentState
                     animations:^{ button.center = home; }
                     completion:nil];
}

#pragma mark - Target

@interface SPKFloatingSettingsButtonTarget : NSObject
+ (instancetype)sharedTarget;
- (void)tapped:(id)sender;
- (void)pressedDown:(UIView *)button;
- (void)pressedUp:(UIView *)button;
- (void)panned:(UIPanGestureRecognizer *)pan;
@end

@implementation SPKFloatingSettingsButtonTarget

+ (instancetype)sharedTarget {
    static SPKFloatingSettingsButtonTarget *target;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ target = [SPKFloatingSettingsButtonTarget new]; });
    return target;
}

// Opens Instagram's settings with its own link, or the tweak's settings if that fails.
static BOOL SPKFloatingButtonOpenInstagramSettings(void) {
    Class urlHandlerClass = objc_getClass("IGURLHandler");
    NSURL *settingsURL = [NSURL URLWithString:@"instagram://settings"];
    if (!urlHandlerClass || !settingsURL)
        return NO;

    id session = [SPKUtils activeUserSession];
    if (!session)
        return NO;

    UIViewController *presenter = SPKFloatingButtonHostWindow().rootViewController;
    while (presenter.presentedViewController)
        presenter = presenter.presentedViewController;

    SEL internalRoute = @selector(openInternalURL:presentationConfig:controller:animated:userSession:annotation:);
    if ([urlHandlerClass respondsToSelector:internalRoute]) {
        typedef BOOL (*OpenInternalFunc)(Class, SEL, id, id, id, BOOL, id, id);
        OpenInternalFunc route = (OpenInternalFunc)objc_msgSend;
        if (route(urlHandlerClass, internalRoute, settingsURL, nil, presenter, YES, session, nil))
            return YES;
    }

    SEL plainRoute = @selector(openURL:userSession:completionHandler:);
    if ([urlHandlerClass respondsToSelector:plainRoute]) {
        typedef void (*OpenURLFunc)(Class, SEL, id, id, id);
        OpenURLFunc route = (OpenURLFunc)objc_msgSend;
        route(urlHandlerClass, plainRoute, settingsURL, session, nil);
        return YES;
    }
    return NO;
}

- (void)pressedDown:(UIView *)button {
    [UIView animateWithDuration:0.12
                          delay:0.0
                        options:UIViewAnimationOptionBeginFromCurrentState
                     animations:^{ button.transform = CGAffineTransformMakeScale(0.90, 0.90); }
                     completion:nil];
}

- (void)pressedUp:(UIView *)button {
    [UIView animateWithDuration:0.26
                          delay:0.0
         usingSpringWithDamping:0.7
          initialSpringVelocity:0.0
                        options:UIViewAnimationOptionBeginFromCurrentState
                     animations:^{ button.transform = CGAffineTransformIdentity; }
                     completion:nil];
}

- (void)tapped:(id)sender {
    if (SPKFloatingButtonOpenInstagramSettings())
        return;

    UIView *button = [sender isKindOfClass:[UIView class]] ? (UIView *)sender : nil;
    UIWindow *window = (UIWindow *)button.window ?: SPKFloatingButtonHostWindow();
    if (window)
        [SPKUtils showSettingsVC:window];
}

- (void)panned:(UIPanGestureRecognizer *)pan {
    UIView *button = pan.view;
    UIView *host = button.superview;
    if (!host)
        return;

    switch (pan.state) {
    case UIGestureRecognizerStateBegan:
    case UIGestureRecognizerStateChanged: {
        CGPoint translation = [pan translationInView:host];
        CGPoint center = button.center;
        center.x += translation.x;
        center.y += translation.y;

        // Never outside the screen.
        UIEdgeInsets safe = host.safeAreaInsets;
        CGFloat half = CGRectGetWidth(button.bounds) / 2.0;
        center.x = MAX(safe.left + half, MIN(CGRectGetWidth(host.bounds) - safe.right - half, center.x));
        center.y = MAX(safe.top + half, MIN(CGRectGetHeight(host.bounds) - safe.bottom - half, center.y));

        button.center = center;
        objc_setAssociatedObject(button, kSPKFloatingButtonMovedAssocKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [pan setTranslation:CGPointZero inView:host];
        [host bringSubviewToFront:button];
        break;
    }
    case UIGestureRecognizerStateEnded:
    case UIGestureRecognizerStateCancelled:
    case UIGestureRecognizerStateFailed: {
        // Comes back by itself.
        __weak UIView *weakButton = button;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kSPKFloatingButtonReturnDelay * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            UIView *strongButton = weakButton;
            if (strongButton && strongButton.superview) {
                objc_setAssociatedObject(strongButton, kSPKFloatingButtonMovedAssocKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                SPKFloatingButtonSendHome(strongButton, YES);
            }
        });
        break;
    }
    default:
        break;
    }
}

@end

#pragma mark - Install

static void SPKFloatingButtonRemove(UIWindow *window) {
    UIView *existing = objc_getAssociatedObject(window, kSPKFloatingButtonAssocKey);
    [existing removeFromSuperview];
    objc_setAssociatedObject(window, kSPKFloatingButtonAssocKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void SPKFloatingButtonInstallInWindow(UIWindow *window) {
    if (!window)
        return;

    if (!SPKFloatingButtonShouldShow()) {
        SPKFloatingButtonRemove(window);
        return;
    }

    SPKChromeButton *button = objc_getAssociatedObject(window, kSPKFloatingButtonAssocKey);
    if (button.superview == window) {
        // Placed again, since the tab bar can appear later.
        [window bringSubviewToFront:button];
        if (!objc_getAssociatedObject(button, kSPKFloatingButtonMovedAssocKey)) {
            CGPoint home = SPKFloatingButtonHomeCenter(window);
            if (!CGPointEqualToPoint(button.center, home))
                button.center = home;
        }
        return;
    }

    button = [[SPKChromeButton alloc] initWithDiameter:kSPKFloatingButtonDiameter];
    // The icon of the hidden tab's own button, a little larger than those of the tab bar.
    [button setIconResource:@"settings_menu" pointSize:24.0];
    button.iconTint = UIColor.labelColor;
    // Glass like the tab bar, or a blur before iOS 26.
    button.bubbleColor = UIColor.clearColor;
    Class glassEffectClass = NSClassFromString(@"UIGlassEffect");
    UIVisualEffect *material = glassEffectClass
        ? [[glassEffectClass alloc] init]
        : [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterial];
    // The glass moves under the finger, where iOS allows it.
    if ([material respondsToSelector:NSSelectorFromString(@"setInteractive:")])
        [material setValue:@YES forKey:@"interactive"];
    button.bubbleEffect = material;
    button.layer.shadowColor = UIColor.blackColor.CGColor;
    button.layer.shadowOpacity = 0.16;
    button.layer.shadowRadius = 8.0;
    button.layer.shadowOffset = CGSizeMake(0.0, 2.0);
    button.clipsToBounds = NO;
    button.translatesAutoresizingMaskIntoConstraints = YES;
    button.accessibilityLabel = @"PrimeGram settings";
    [button addTarget:[SPKFloatingSettingsButtonTarget sharedTarget]
               action:@selector(tapped:)
     forControlEvents:UIControlEventTouchUpInside];
    // A press shows right away, since the settings take a moment to open.
    [button addTarget:[SPKFloatingSettingsButtonTarget sharedTarget]
               action:@selector(pressedDown:)
     forControlEvents:UIControlEventTouchDown];
    [button addTarget:[SPKFloatingSettingsButtonTarget sharedTarget]
               action:@selector(pressedUp:)
     forControlEvents:(UIControlEventTouchUpInside | UIControlEventTouchUpOutside |
                       UIControlEventTouchCancel | UIControlEventTouchDragExit)];

    // A tap opens the settings; a drag moves the button.
    UIPanGestureRecognizer *pan =
        [[UIPanGestureRecognizer alloc] initWithTarget:[SPKFloatingSettingsButtonTarget sharedTarget]
                                                action:@selector(panned:)];
    [button addGestureRecognizer:pan];

    button.bounds = CGRectMake(0, 0, kSPKFloatingButtonDiameter, kSPKFloatingButtonDiameter);
    [window addSubview:button];
    SPKFloatingButtonSendHome(button, NO);

    objc_setAssociatedObject(window, kSPKFloatingButtonAssocKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void SPKRefreshFloatingSettingsButton(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        SPKFloatingButtonInstallInWindow(SPKFloatingButtonHostWindow());
    });
}

%group SPKFloatingSettingsButtonHooks

%hook UIWindow

- (void)becomeKeyWindow {
    %orig;
    SPKFloatingButtonInstallInWindow(self);
}

- (void)layoutSubviews {
    %orig;

    // The button is added at the layout: the window may not exist at launch.
    if (self.isHidden || self.alpha <= 0.01)
        return;
    if (![self isKindOfClass:[UIWindow class]] || self.windowLevel > UIWindowLevelNormal)
        return;

    SPKFloatingButtonInstallInWindow(self);
}

%end

%end

void SPKInstallFloatingSettingsButtonHooksIfNeeded(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKFloatingSettingsButtonHooks);
    });

    // The window can already be there.
    SPKRefreshFloatingSettingsButton();
}
