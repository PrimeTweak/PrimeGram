#import <QuartzCore/QuartzCore.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#import "../../Shared/UI/SPKChrome.h"
#import "../../Utils.h"

static NSString *const kSPKInstantsAllowScreenshotPref = @"instants_allow_screenshot";

static BOOL SPKInstantsAllowScreenshotEnabled(void) {
    return [SPKUtils getBoolPref:kSPKInstantsAllowScreenshotPref];
}

// A fast comparison, since it runs for every screen.
static inline BOOL SPKInstantsClassIsQuickSnap(Class cls) {
    const char *name = cls ? class_getName(cls) : NULL;
    return name && strstr(name, "QuickSnap") != NULL;
}

// Asked once, or the same screens would be checked again and again.
static BOOL SPKInstantsViewControllerTreeContainsQuickSnap(UIViewController *controller) {
    if (!controller)
        return NO;
    if (SPKInstantsClassIsQuickSnap(controller.class))
        return YES;
    for (UIViewController *child in controller.childViewControllers) {
        if (SPKInstantsViewControllerTreeContainsQuickSnap(child))
            return YES;
    }
    UIViewController *presented = controller.presentedViewController;
    if (presented.presentingViewController != controller)
        return NO;
    return SPKInstantsViewControllerTreeContainsQuickSnap(presented);
}

// The answer is kept for a fraction of a second, because these methods run thousands of times.
// Screens are only read on the main thread.
static const CFTimeInterval kSPKInstantsBypassTTL = 0.2;
static BOOL spkInstantsBypassCached = NO;
static CFTimeInterval spkInstantsBypassCachedAt = 0;

static BOOL SPKInstantsScreenshotBypassComputeOnMain(void) {
    if (!SPKInstantsAllowScreenshotEnabled())
        return NO;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class])
            continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (SPKInstantsViewControllerTreeContainsQuickSnap(window.rootViewController)) {
                return YES;
            }
        }
    }
    return NO;
}

static BOOL SPKInstantsScreenshotBypassActive(void) {
    if (!NSThread.isMainThread)
        return spkInstantsBypassCached;

    CFTimeInterval now = CACurrentMediaTime();
    if (now - spkInstantsBypassCachedAt < kSPKInstantsBypassTTL)
        return spkInstantsBypassCached;

    spkInstantsBypassCachedAt = now;
    spkInstantsBypassCached = SPKInstantsScreenshotBypassComputeOnMain();
    return spkInstantsBypassCached;
}

static BOOL SPKInstantsIsScreenshotCoverText(NSString *text) {
    if (![text isKindOfClass:NSString.class] || text.length == 0)
        return NO;
    NSString *lower = text.lowercaseString;
    return [lower containsString:@"screenshot or record"] ||
           [lower containsString:@"only meant to be viewed once"] ||
           [lower containsString:@"only meant to be replayed once"];
}

static UIView *SPKInstantsTopAncestorBelowWindow(UIView *view) {
    UIView *current = view;
    while (current.superview && ![current.superview isKindOfClass:UIWindow.class]) {
        current = current.superview;
    }
    return current.superview ? current : nil;
}

static UITextField *SPKInstantsSecureTextFieldAncestor(UIView *view) {
    UIView *parent = view.superview;
    while (parent) {
        if ([parent isKindOfClass:UITextField.class])
            return (UITextField *)parent;
        parent = parent.superview;
    }
    return nil;
}

// Instagram hides Instants with password fields, often created before the viewer opens. They
// wait here.
static NSMapTable<UITextField *, UIView *> *SPKInstantsWaitingFields(void) {
    static NSMapTable *fields;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        fields = [NSMapTable weakToWeakObjectsMapTable];
    });
    return fields;
}

static void SPKInstantsRememberSecureField(UITextField *field) {
    if (!NSThread.isMainThread || field.window || !SPKInstantsAllowScreenshotEnabled())
        return;
    [field layoutIfNeeded];
    UIView *canvas = field.subviews.firstObject;
    if (canvas)
        [SPKInstantsWaitingFields() setObject:canvas forKey:field];
}

// Makes the Instants visible in screenshots.
static void SPKInstantsLiftProtectionInViewer(UIViewController *viewer) {
    NSMapTable<UITextField *, UIView *> *fields = SPKInstantsWaitingFields();
    if (fields.count == 0 || !viewer.viewIfLoaded || !SPKInstantsAllowScreenshotEnabled())
        return;
    for (UITextField *field in fields.keyEnumerator.allObjects) {
        if (![[fields objectForKey:field] isDescendantOfView:viewer.view])
            continue;
        field.secureTextEntry = NO;
        [fields removeObjectForKey:field];
    }
}

%group SPKInstantsAllowScreenshotHooks

%hook UIScreen
- (BOOL)isCaptured {
    if (SPKInstantsScreenshotBypassActive())
        return NO;
    return %orig;
}
%end

%hook NSNotificationCenter

// The name first: every notification of the app comes here.
- (void)postNotificationName:(NSNotificationName)name object:(id)object userInfo:(NSDictionary *)userInfo {
    if ([name isEqualToString:UIApplicationUserDidTakeScreenshotNotification] &&
        SPKInstantsScreenshotBypassActive())
        return;
    %orig;
}

- (void)postNotificationName:(NSNotificationName)name object:(id)object {
    if ([name isEqualToString:UIApplicationUserDidTakeScreenshotNotification] &&
        SPKInstantsScreenshotBypassActive())
        return;
    %orig;
}
%end

%hook UITextField
- (void)setSecureTextEntry:(BOOL)secureTextEntry {
    if (secureTextEntry && SPKInstantsScreenshotBypassActive() && !SPKChromeCanvasOwnsSecureField((UITextField *)self)) {
        %orig(NO);
        return;
    }
    %orig;
    if (secureTextEntry && !SPKChromeCanvasOwnsSecureField((UITextField *)self))
        SPKInstantsRememberSecureField((UITextField *)self);
}
%end

%hook IGQuickSnapConsumptionViewController
- (void)viewDidLayoutSubviews {
    %orig;
    SPKInstantsLiftProtectionInViewer((UIViewController *)self);
}
%end

%hook IGQuickSnapViewController
- (void)viewDidLayoutSubviews {
    %orig;
    SPKInstantsLiftProtectionInViewer((UIViewController *)self);
}
%end

%hook IGQuickSnapHistoryViewController
- (void)viewDidLayoutSubviews {
    %orig;
    SPKInstantsLiftProtectionInViewer((UIViewController *)self);
}
%end

%hook IGQuickSnapHistoryGridPreviewViewController
- (void)viewDidLayoutSubviews {
    %orig;
    SPKInstantsLiftProtectionInViewer((UIViewController *)self);
}
%end

// The text Instagram leaves in a screenshot, in any language.
%hook IGScreenCaptureProtectionGenericBackgroundView
- (void)layoutSubviews {
    %orig;
    UIView *message = (UIView *)self;
    if (!message.hidden && SPKInstantsScreenshotBypassActive())
        message.hidden = YES;
}
%end

%hook UILabel
- (void)setText:(NSString *)text {
    %orig;
    // The text first: every label of the app comes here.
    if (!SPKInstantsIsScreenshotCoverText(text) || !SPKInstantsScreenshotBypassActive())
        return;
    UILabel *label = (UILabel *)self;
    UIView *cover = SPKInstantsTopAncestorBelowWindow(label) ?: label.superview ?
                                                                                : label;
    cover.hidden = YES;
    cover.alpha = 0.0;
    label.hidden = YES;
    label.alpha = 0.0;

    UITextField *secureField = SPKInstantsSecureTextFieldAncestor(cover);
    if (secureField.secureTextEntry && !SPKChromeCanvasOwnsSecureField(secureField)) {
        secureField.secureTextEntry = NO;
    }
}
%end

%end

extern "C" void SPKInstallInstantsAllowScreenshotHooksIfEnabled(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKInstantsAllowScreenshotHooks,
                       IGQuickSnapConsumptionViewController = SPKResolveIGClass(@"IGQuickSnapConsumptionCore.IGQuickSnapConsumptionViewController"),
                       IGQuickSnapViewController = SPKResolveIGClass(@"IGQuickSnap.IGQuickSnapViewController"),
                       IGQuickSnapHistoryViewController = SPKResolveIGClass(@"IGQuickSnapHistoryCore.IGQuickSnapHistoryViewController"),
                       IGQuickSnapHistoryGridPreviewViewController = SPKResolveIGClass(@"IGQuicksnapHistoryUI.IGQuickSnapHistoryGridPreviewViewController"),
                       IGScreenCaptureProtectionGenericBackgroundView = SPKResolveIGClass(@"IGScreenCaptureProtection.IGScreenCaptureProtectionGenericBackgroundView"));
    });
}
