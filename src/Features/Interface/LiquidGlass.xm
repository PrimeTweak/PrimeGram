#import <dlfcn.h>
#import <objc/runtime.h>
#import <substrate.h>

#include "../../../modules/SPKSideloadFix/fishhook/fishhook.h"
#import "../../Settings/SPKPreferences.h"
#import "../../Utils.h"

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wundeclared-selector"

typedef BOOL (*SPK_BOOL_MSG)(id self, SEL _cmd);

static BOOL SPKIsLiquidGlassDisabled(void) {
    return [SPKUtils spk_isLiquidGlassDisabled];
}

// MARK: - Instagram's own switches for the glass

static Class SPKLiquidGlassNavHelperClass(void) {
    Class c = objc_getClass("_TtC29IGLiquidGlassExperimentHelper39IGLiquidGlassNavigationExperimentHelper");
    if (!c)
        c = NSClassFromString(@"IGLiquidGlassExperimentHelper.IGLiquidGlassNavigationExperimentHelper");
    return c;
}

static id SPKLiquidGlassSharedSingleton(Class cls) {
    if (cls && [cls respondsToSelector:@selector(shared)]) {
        return ((id (*)(id, SEL))objc_msgSend)(cls, @selector(shared));
    }
    return nil;
}

// The main switch: Instagram turns it on by itself since iOS 26, and most of the glass follows it.
static void SPKLiquidGlassTurnOffMainSwitch(void) {
    BOOL *(*switchAddress)(void) = (BOOL * (*)(void)) dlsym(RTLD_DEFAULT, "$s13IGLiquidGlassAAC9isEnabledSbvau");
    BOOL *mainSwitch = switchAddress ? switchAddress() : NULL;
    if (mainSwitch)
        *mainSwitch = NO;
}

// Calls one of these switches, which take a plain or a wrapped yes or no.
static void SPKLiquidGlassCallOverrideBool(id target, SEL sel, BOOL value) {
    if (!target || ![target respondsToSelector:sel])
        return;
    Method m = class_getInstanceMethod([target class], sel);
    char argType[16] = {0};
    if (m)
        method_getArgumentType(m, 2, argType, sizeof(argType));
    if (argType[0] == '@') {
        ((void (*)(id, SEL, id))objc_msgSend)(target, sel, @(value));
    } else {
        ((void (*)(id, SEL, BOOL))objc_msgSend)(target, sel, value);
    }
}

// Turns the glass off the way Instagram does, before it builds its first screen.
static void SPKLiquidGlassTurnOffSwitches(void) {
    SPKLiquidGlassTurnOffMainSwitch();
    id buttons = SPKLiquidGlassSharedSingleton(SPKResolveIGClass(@"IGLiquidGlassSwizzle.IGLiquidGlassSwizzleToggle"));
    SPKLiquidGlassCallOverrideBool(buttons, @selector(setIsEnabled:), NO);
    id bars = SPKLiquidGlassSharedSingleton(SPKLiquidGlassNavHelperClass());
    SPKLiquidGlassCallOverrideBool(bars, @selector(overrideIsEnabled:), NO);
}

// MARK: - Scroll edge effect, missing from older SDKs
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 260000
#define SPK_SCROLL_EDGE_EFFECT_DECL UIScrollEdgeEffect (SPKPrivate)
#else
#define SPK_SCROLL_EDGE_EFFECT_DECL UIScrollEdgeEffect : NSObject
#endif
@interface SPK_SCROLL_EDGE_EFFECT_DECL
+ (void)hide;
- (BOOL)ig_isHidden;
- (void)ig_setIsHidden:(BOOL)hidden;
@end

// MARK: - Buttons and top bars

static SPK_BOOL_MSG orig_swizzleToggle_isEnabled;
static BOOL hook_swizzleToggle_isEnabled(id self, SEL _cmd) {
    return SPKIsLiquidGlassDisabled() ? NO : (orig_swizzleToggle_isEnabled ? orig_swizzleToggle_isEnabled(self, _cmd) : NO);
}

static SPK_BOOL_MSG orig_navigationExperiment_isEnabled;
static BOOL hook_navigationExperiment_isEnabled(id self, SEL _cmd) {
    return SPKIsLiquidGlassDisabled() ? NO : (orig_navigationExperiment_isEnabled ? orig_navigationExperiment_isEnabled(self, _cmd) : NO);
}

static SPK_BOOL_MSG orig_navigationExperiment_isHomeFeedHeaderEnabled;
static BOOL hook_navigationExperiment_isHomeFeedHeaderEnabled(id self, SEL _cmd) {
    return SPKIsLiquidGlassDisabled() ? NO : (orig_navigationExperiment_isHomeFeedHeaderEnabled ? orig_navigationExperiment_isHomeFeedHeaderEnabled(self, _cmd) : NO);
}

// MARK: - Shape of the tab bar

static BOOL (*orig_IGFloatingTabBarEnabled)(void);
static BOOL (*orig_IGTabBarDynamicSizingEnabled)(void);
static BOOL (*orig_IGTabBarHomecomingWithFloatingTabEnabled)(void);
static NSInteger (*orig_IGTabBarStyleForLauncherSet)(NSInteger launcherSet);

#define SPK_LIQUID_GLASS_BOOL_FISHHOOK(name)                                        \
    static BOOL hook_##name(void) {                                                 \
        return SPKIsLiquidGlassDisabled() ? NO : (orig_##name ? orig_##name() : NO); \
    }

SPK_LIQUID_GLASS_BOOL_FISHHOOK(IGFloatingTabBarEnabled)
SPK_LIQUID_GLASS_BOOL_FISHHOOK(IGTabBarDynamicSizingEnabled)
SPK_LIQUID_GLASS_BOOL_FISHHOOK(IGTabBarHomecomingWithFloatingTabEnabled)

// 0 is the solid bar, 1 the floating one.
static NSInteger hook_IGTabBarStyleForLauncherSet(NSInteger launcherSet) {
    return SPKIsLiquidGlassDisabled() ? 0 : (orig_IGTabBarStyleForLauncherSet ? orig_IGTabBarStyleForLauncherSet(launcherSet) : launcherSet);
}

// MARK: - Tab bar while scrolling

typedef NS_ENUM(NSInteger, SPKLiquidGlassTabBarMode) {
    SPKLiquidGlassTabBarModeDefault = 0,
    SPKLiquidGlassTabBarModeFixed,
    SPKLiquidGlassTabBarModeHide,
};

static SPKLiquidGlassTabBarMode SPKCurrentLiquidGlassTabBarMode(void) {
    NSString *mode = [SPKUtils getStringPref:kSPKPrefInterfaceLiquidGlassTabBarMode];
    if ([mode isEqualToString:@"fixed"])
        return SPKLiquidGlassTabBarModeFixed;
    if ([mode isEqualToString:@"hide"])
        return SPKLiquidGlassTabBarModeHide;
    return SPKLiquidGlassTabBarModeDefault;
}

static const void *kSPKLiquidGlassTabBarHiddenKey = &kSPKLiquidGlassTabBarHiddenKey;

static void SPKApplyLiquidGlassTabBarHiddenState(UIView *bar, BOOL hidden) {
    NSNumber *current = objc_getAssociatedObject(bar, kSPKLiquidGlassTabBarHiddenKey);
    if (current && current.boolValue == hidden)
        return;
    objc_setAssociatedObject(bar, kSPKLiquidGlassTabBarHiddenKey, @(hidden), OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    CGFloat dropY = CGRectGetHeight(bar.bounds) + 40.0;
    [UIView animateWithDuration:0.28
                          delay:0.0
         usingSpringWithDamping:0.9
          initialSpringVelocity:0.0
                        options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
                         bar.transform = hidden ? CGAffineTransformMakeTranslation(0.0, dropY) : CGAffineTransformIdentity;
                         bar.alpha = hidden ? 0.0 : 1.0;
                     }
                     completion:nil];
}

static void (*orig_tabBar_setScaleProgress)(id self, SEL _cmd, double progress);
static void hook_tabBar_setScaleProgress(id self, SEL _cmd, double progress) {
    SPKLiquidGlassTabBarMode mode = SPKCurrentLiquidGlassTabBarMode();
    if (mode == SPKLiquidGlassTabBarModeFixed) {
        SPKApplyLiquidGlassTabBarHiddenState((UIView *)self, NO);
        progress = 0.0;
    } else if (mode == SPKLiquidGlassTabBarModeHide) {
        SPKApplyLiquidGlassTabBarHiddenState((UIView *)self, progress > 0.05);
        progress = 0.0;
    } else {
        SPKApplyLiquidGlassTabBarHiddenState((UIView *)self, NO);
    }
    if (orig_tabBar_setScaleProgress)
        orig_tabBar_setScaleProgress(self, _cmd, progress);
}

static void (*orig_tabBar_scaleDownWithInteraction)(id self, SEL _cmd, NSInteger interaction);
static void hook_tabBar_scaleDownWithInteraction(id self, SEL _cmd, NSInteger interaction) {
    SPKLiquidGlassTabBarMode mode = SPKCurrentLiquidGlassTabBarMode();
    if (mode != SPKLiquidGlassTabBarModeDefault)
        return;
    if (orig_tabBar_scaleDownWithInteraction)
        orig_tabBar_scaleDownWithInteraction(self, _cmd, interaction);
}

// Instagram also has its own ways to move the bar away when scrolling: 0 keeps it in place,
// 1 slides it off the screen, the others shrink it.
static void (*orig_tabBar_setScrollBehavior)(id self, SEL _cmd, NSInteger behavior);
static void hook_tabBar_setScrollBehavior(id self, SEL _cmd, NSInteger behavior) {
    SPKLiquidGlassTabBarMode mode = SPKCurrentLiquidGlassTabBarMode();
    if (mode == SPKLiquidGlassTabBarModeFixed) {
        behavior = 0;
    } else if (mode == SPKLiquidGlassTabBarModeHide && behavior != 0) {
        behavior = 1;
    }
    if (orig_tabBar_setScrollBehavior)
        orig_tabBar_setScrollBehavior(self, _cmd, behavior);
}

static void SPKHookInstanceMethodIfPresent(Class cls, SEL selector, IMP replacement, IMP *original) {
    if (cls && class_getInstanceMethod(cls, selector)) {
        MSHookMessageEx(cls, selector, replacement, original);
    }
}

// "When scrolling" moves the glass tab bar, the only one that shrinks while scrolling.
static void SPKInstallTabBarScrollingHooks(void) {
    if (SPKCurrentLiquidGlassTabBarMode() == SPKLiquidGlassTabBarModeDefault)
        return;
    Class tabBar = objc_getClass("IGLiquidGlassInteractiveTabBar");
    SPKHookInstanceMethodIfPresent(tabBar, @selector(setScaleProgress:), (IMP)hook_tabBar_setScaleProgress, (IMP *)&orig_tabBar_setScaleProgress);
    SPKHookInstanceMethodIfPresent(tabBar, @selector(scaleDownWithInteraction:), (IMP)hook_tabBar_scaleDownWithInteraction, (IMP *)&orig_tabBar_scaleDownWithInteraction);
    SPKHookInstanceMethodIfPresent(tabBar, @selector(setScrollBehavior:), (IMP)hook_tabBar_setScrollBehavior, (IMP *)&orig_tabBar_setScrollBehavior);
}

extern "C" void SPKInstallLiquidGlassHooksIfEnabled(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        if (!SPKIsLiquidGlassDisabled()) {
            SPKInstallTabBarScrollingHooks();
            return;
        }

        // The shape of the tab bar, on every iOS.
        rebind_symbols((struct rebinding[]){
                                        {"IGFloatingTabBarEnabled", (void *)hook_IGFloatingTabBarEnabled, (void **)&orig_IGFloatingTabBarEnabled},
                                        {"IGTabBarDynamicSizingEnabled", (void *)hook_IGTabBarDynamicSizingEnabled, (void **)&orig_IGTabBarDynamicSizingEnabled},
                                        {"IGTabBarHomecomingWithFloatingTabEnabled", (void *)hook_IGTabBarHomecomingWithFloatingTabEnabled, (void **)&orig_IGTabBarHomecomingWithFloatingTabEnabled},
                                        {"IGTabBarStyleForLauncherSet", (void *)hook_IGTabBarStyleForLauncherSet, (void **)&orig_IGTabBarStyleForLauncherSet},
                                    },
                                    4);

        // The rest is about the glass itself, which only exists since iOS 26.
        if (!SYSTEM_VERSION_GREATER_THAN_OR_EQUAL_TO(@"26.0")) {
            return;
        }

        Class cls = SPKResolveIGClass(@"IGLiquidGlassSwizzle.IGLiquidGlassSwizzleToggle");
        SPKHookInstanceMethodIfPresent(cls, @selector(isEnabled), (IMP)hook_swizzleToggle_isEnabled, (IMP *)&orig_swizzleToggle_isEnabled);

        cls = SPKLiquidGlassNavHelperClass();
        SPKHookInstanceMethodIfPresent(cls, @selector(isEnabled), (IMP)hook_navigationExperiment_isEnabled, (IMP *)&orig_navigationExperiment_isEnabled);
        SPKHookInstanceMethodIfPresent(cls, @selector(isHomeFeedHeaderEnabled), (IMP)hook_navigationExperiment_isHomeFeedHeaderEnabled, (IMP *)&orig_navigationExperiment_isHomeFeedHeaderEnabled);

        SPKLiquidGlassTurnOffSwitches();
    });
}

// MARK: - Scroll edge style hooks

// The effect at the top of a list, under the title bar. A change applies right away, except
// Off, which needs a restart.

typedef NS_ENUM(NSInteger, SPKScrollEdgeMode) {
    SPKScrollEdgeModeOff = 0,
    SPKScrollEdgeModeDefault,
    SPKScrollEdgeModeSoft,
    SPKScrollEdgeModeHard,
};

static SPKScrollEdgeMode sSPKScrollEdgeMode = SPKScrollEdgeModeOff;
// The lists changed during an update.
static NSHashTable<UIScrollView *> *sSPKScrollEdgeChangedScrollViews;

// Marks the effect of a list's top edge, and whether that list can have a style.
static char kSPKScrollEdgeTopKey;
// Marks an effect hidden here, so only those are shown again.
static char kSPKScrollEdgeSparkleHiddenKey;
// Marks a style set here, so it can be removed.
static char kSPKScrollEdgeForcedStyleKey;

static SPKScrollEdgeMode SPKScrollEdgeModeForPreference(NSString *preference) {
    if ([preference isEqualToString:@"off"])
        return SPKScrollEdgeModeOff;
    if ([preference isEqualToString:@"soft"])
        return SPKScrollEdgeModeSoft;
    if ([preference isEqualToString:@"hard"])
        return SPKScrollEdgeModeHard;
    return SPKScrollEdgeModeDefault;
}

static id SPKScrollEdgeStyleObject(SEL selector) {
    Class styleClass = objc_getClass("UIScrollEdgeEffectStyle");
    if (![styleClass respondsToSelector:selector])
        return nil;
    return ((id (*)(id, SEL))objc_msgSend)(styleClass, selector);
}

// The chosen style, or nil for the one of iOS.
static id SPKScrollEdgeForcedStyle(void) {
    switch (sSPKScrollEdgeMode) {
    case SPKScrollEdgeModeSoft:
        return SPKScrollEdgeStyleObject(@selector(softStyle));
    case SPKScrollEdgeModeHard:
        return SPKScrollEdgeStyleObject(@selector(hardStyle));
    default:
        return nil;
    }
}

// A list under a title bar has a top margin; an inner list has almost none.
static BOOL SPKScrollEdgeIsEligible(UIScrollView *scrollView) {
    return scrollView.adjustedContentInset.top >= 20.0;
}

static id SPKTopEdgeEffect(UIScrollView *scrollView) {
    if (![scrollView respondsToSelector:@selector(topEdgeEffect)])
        return nil;
    id effect = ((id (*)(id, SEL))objc_msgSend)(scrollView, @selector(topEdgeEffect));
    if (effect) {
        NSNumber *eligible = @(SPKScrollEdgeIsEligible(scrollView));
        if (![objc_getAssociatedObject(effect, &kSPKScrollEdgeTopKey) isEqual:eligible])
            objc_setAssociatedObject(effect, &kSPKScrollEdgeTopKey, eligible, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return effect;
}

static BOOL SPKTopEdgeEffectIsEligible(id effect) {
    return [objc_getAssociatedObject(effect, &kSPKScrollEdgeTopKey) boolValue];
}

// Hides the effect where there is no title bar and, for the Hard style, while the list is at
// the top.
static BOOL SPKUpdateTopEdgeVisibility(UIScrollView *scrollView, id effect) {
    if (!effect || ![effect respondsToSelector:@selector(setHidden:)] || ![effect respondsToSelector:@selector(isHidden)])
        return NO;
    BOOL wantsHidden = NO;
    if (sSPKScrollEdgeMode != SPKScrollEdgeModeOff && !SPKTopEdgeEffectIsEligible(effect)) {
        wantsHidden = YES;
    } else if (sSPKScrollEdgeMode == SPKScrollEdgeModeHard && scrollView.window) {
        // Half a point of tolerance for rounding.
        wantsHidden = scrollView.contentOffset.y <= -scrollView.adjustedContentInset.top + 0.5;
    }
    BOOL isHidden = ((BOOL (*)(id, SEL))objc_msgSend)(effect, @selector(isHidden));
    if (wantsHidden) {
        if (!isHidden) {
            objc_setAssociatedObject(effect, &kSPKScrollEdgeSparkleHiddenKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            ((void (*)(id, SEL, BOOL))objc_msgSend)(effect, @selector(setHidden:), YES);
            return YES;
        }
    } else if (objc_getAssociatedObject(effect, &kSPKScrollEdgeSparkleHiddenKey)) {
        objc_setAssociatedObject(effect, &kSPKScrollEdgeSparkleHiddenKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (isHidden) {
            ((void (*)(id, SEL, BOOL))objc_msgSend)(effect, @selector(setHidden:), NO);
            return YES;
        }
    }
    return NO;
}

// Returns whether something changed.
static BOOL SPKApplyScrollEdgeMode(UIScrollView *scrollView) {
    id effect = SPKTopEdgeEffect(scrollView);
    if (!effect || ![effect respondsToSelector:@selector(setStyle:)] || ![effect respondsToSelector:@selector(style)])
        return NO;

    BOOL changed = NO;
    id forced = SPKTopEdgeEffectIsEligible(effect) ? SPKScrollEdgeForcedStyle() : nil;
    id current = ((id (*)(id, SEL))objc_msgSend)(effect, @selector(style));
    if (forced) {
        objc_setAssociatedObject(effect, &kSPKScrollEdgeForcedStyleKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (current != forced) {
            ((void (*)(id, SEL, id))objc_msgSend)(effect, @selector(setStyle:), forced);
            changed = YES;
        }
    } else if (objc_getAssociatedObject(effect, &kSPKScrollEdgeForcedStyleKey)) {
        objc_setAssociatedObject(effect, &kSPKScrollEdgeForcedStyleKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        id automatic = SPKScrollEdgeStyleObject(@selector(automaticStyle));
        if (automatic && current != automatic) {
            ((void (*)(id, SEL, id))objc_msgSend)(effect, @selector(setStyle:), automatic);
            changed = YES;
        }
    }

    if (SPKUpdateTopEdgeVisibility(scrollView, effect))
        changed = YES;
    if (changed)
        [sSPKScrollEdgeChangedScrollViews addObject:scrollView];
    return changed;
}

static void SPKForEachScrollView(UIView *root, void (^block)(UIScrollView *scrollView)) {
    NSMutableArray<UIView *> *stack = [NSMutableArray arrayWithObject:root];
    while (stack.count > 0) {
        UIView *view = stack.lastObject;
        [stack removeLastObject];
        if ([view isKindOfClass:UIScrollView.class])
            block((UIScrollView *)view);
        [stack addObjectsFromArray:view.subviews];
    }
}

// iOS draws the change only after a new layout.
static void SPKNudgeScrollEdgeLayout(UIScrollView *scrollView) {
    [scrollView setNeedsLayout];
    for (UIView *container in scrollView.subviews) {
        for (UIView *subview in container.subviews) {
            if ([NSStringFromClass(subview.class) containsString:@"ScrollEdgeEffect"]) {
                [container setNeedsLayout];
                [subview setNeedsLayout];
            }
        }
    }
}

// The change can move the top margin, so each list keeps its distance from it.
static void SPKKeepScrollDistances(NSMapTable<UIScrollView *, NSNumber *> *distances) {
    for (UIScrollView *scrollView in distances) {
        if (scrollView.isTracking || scrollView.isDecelerating)
            continue;
        CGFloat distance = [[distances objectForKey:scrollView] doubleValue];
        CGPoint offset = scrollView.contentOffset;
        offset.y = distance - scrollView.adjustedContentInset.top;
        if (fabs(offset.y - scrollView.contentOffset.y) > 0.5)
            [scrollView setContentOffset:offset animated:NO];
    }
}

static void SPKReapplyScrollEdgeModeEverywhere(void) {
    NSString *preference = [SPKUtils getStringPref:kSPKPrefInterfaceScrollEdgeStyle];
    sSPKScrollEdgeMode = SPKScrollEdgeModeForPreference(preference);
    sSPKScrollEdgeChangedScrollViews = [NSHashTable weakObjectsHashTable];
    NSMapTable<UIScrollView *, NSNumber *> *distances = [NSMapTable weakToStrongObjectsMapTable];

    // All in one step, so the list never seems to jump.
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [UIView performWithoutAnimation:^{
        for (UIWindow *window in UIApplication.sharedApplication.windows) {
            SPKForEachScrollView(window, ^(UIScrollView *scrollView) {
                [distances setObject:@(scrollView.contentOffset.y + scrollView.adjustedContentInset.top) forKey:scrollView];
            });
        }
        for (UIWindow *window in UIApplication.sharedApplication.windows) {
            SPKForEachScrollView(window, ^(UIScrollView *scrollView) {
                SPKApplyScrollEdgeMode(scrollView);
            });
        }
        NSHashTable<UIScrollView *> *changed = sSPKScrollEdgeChangedScrollViews;
        sSPKScrollEdgeChangedScrollViews = nil;
        for (UIScrollView *scrollView in changed) {
            SPKNudgeScrollEdgeLayout(scrollView);
            [scrollView layoutIfNeeded];
        }
        // Only the lists that changed.
        for (UIScrollView *scrollView in distances.keyEnumerator.allObjects) {
            if (![changed containsObject:scrollView])
                [distances removeObjectForKey:scrollView];
        }
        SPKKeepScrollDistances(distances);
    }];
    [CATransaction commit];

    // The margin can still change once more.
    if (distances.count > 0) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [UIView performWithoutAnimation:^{
                SPKKeepScrollDistances(distances);
            }];
        });
    }
}

%group SPKScrollEdgeHooks
%hook UIScrollEdgeEffect
+ (void)hide {
    // Instagram hides these effects everywhere; only Off keeps it that way.
    if (sSPKScrollEdgeMode == SPKScrollEdgeModeOff)
        %orig;
}

- (BOOL)ig_isHidden {
    return sSPKScrollEdgeMode == SPKScrollEdgeModeOff ? %orig : NO;
}

- (void)ig_setIsHidden:(BOOL)hidden {
    %orig(sSPKScrollEdgeMode == SPKScrollEdgeModeOff ? hidden : NO);
}

// iOS sets its own style again while the title bar changes, so the chosen one is set each time.
- (void)setStyle:(id)style {
    id forced = SPKTopEdgeEffectIsEligible(self) ? SPKScrollEdgeForcedStyle() : nil;
    %orig(forced ?: style);
}
%end

// The effect is created when the list appears, so the style is set then.
%hook UIScrollView
- (void)_didMoveFromWindow:(UIWindow *)fromWindow toWindow:(UIWindow *)toWindow {
    %orig;
    if (toWindow && sSPKScrollEdgeMode != SPKScrollEdgeModeOff)
        SPKApplyScrollEdgeMode(self);
}

- (void)setContentOffset:(CGPoint)contentOffset {
    %orig;
    if (sSPKScrollEdgeMode == SPKScrollEdgeModeHard)
        SPKUpdateTopEdgeVisibility(self, SPKTopEdgeEffect(self));
}

- (void)setContentSize:(CGSize)contentSize {
    %orig;
    if (sSPKScrollEdgeMode == SPKScrollEdgeModeHard)
        SPKUpdateTopEdgeVisibility(self, SPKTopEdgeEffect(self));
}

- (void)adjustedContentInsetDidChange {
    %orig;
    // The margin is known only after the first layout.
    if (sSPKScrollEdgeMode != SPKScrollEdgeModeOff && self.window)
        SPKApplyScrollEdgeMode(self);
}
%end

%end

extern "C" void SPKInstallProgressiveBlurHooksIfEnabled(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        if (!objc_getClass("UIScrollEdgeEffect")) {
            return;
        }
        NSString *preference = [SPKUtils getStringPref:kSPKPrefInterfaceScrollEdgeStyle];
        sSPKScrollEdgeMode = SPKScrollEdgeModeForPreference(preference);
        %init(SPKScrollEdgeHooks);
        [[NSNotificationCenter defaultCenter] addObserverForName:SPKScrollEdgeStyleDidChangeNotification
                                                          object:nil
                                                           queue:NSOperationQueue.mainQueue
                                                      usingBlock:^(__unused NSNotification *notification) {
                                                          SPKReapplyScrollEdgeModeEverywhere();
                                                      }];
    });
}

#pragma clang diagnostic pop
