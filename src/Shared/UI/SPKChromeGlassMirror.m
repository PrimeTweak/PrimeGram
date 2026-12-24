#import "SPKChromeGlassMirror.h"

#import <objc/runtime.h>
#import <substrate.h>

#import "../../Utils.h"
#import "SPKChrome.h"

// Found by the end of its name.
static NSString *const kSPKChromeGlassIGBubbleClassFragment = @"TouchForwardingVisualEffectView";

static void SPKChromeGlassHookBubbleSetAlphaIfNeeded(UIView *bubble);

#pragma mark - Registered chrome

// The bars that have a copy.
static NSHashTable<UIView *> *SPKChromeGlassRegisteredChrome(void) {
    static NSHashTable *chrome;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        chrome = [NSHashTable weakObjectsHashTable];
    });
    return chrome;
}

#pragma mark - Bubble lookup

static void SPKChromeGlassAccumulate(UIView *view, UIVisualEffectView **best, CGFloat *maxAlpha) {
    if (!view)
        return;
    // The quickest checks first, since this runs at each layout.
    if ([view isKindOfClass:[UIVisualEffectView class]] &&
        [NSStringFromClass([view class]) containsString:kSPKChromeGlassIGBubbleClassFragment] &&
        ![view.accessibilityIdentifier hasPrefix:@"sparkle-"]) {
        CGFloat alpha = view.alpha;
        if (alpha > *maxAlpha) {
            *maxAlpha = alpha;
            *best = (UIVisualEffectView *)view;
        }
        SPKChromeGlassHookBubbleSetAlphaIfNeeded(view);
    }
    for (UIView *subview in view.subviews) {
        SPKChromeGlassAccumulate(subview, best, maxAlpha);
    }
}

#pragma mark - Staying in sync with IG's fade

// Instagram fades its glass without a new layout, so it is followed here.
static void (*orig_bubbleSetAlpha)(id, SEL, CGFloat);
static void SPKChromeGlassHookedSetAlpha(id self, SEL _cmd, CGFloat alpha) {
    if (orig_bubbleSetAlpha)
        orig_bubbleSetAlpha(self, _cmd, alpha);

    NSHashTable<UIView *> *registered = SPKChromeGlassRegisteredChrome();
    if (registered.count == 0)
        return;
    for (UIView *ancestor = [(UIView *)self superview]; ancestor; ancestor = ancestor.superview) {
        if ([registered containsObject:ancestor]) {
            [ancestor setNeedsLayout];
            return;
        }
    }
}

static BOOL sBubbleSetAlphaHooked = NO;
static void SPKChromeGlassHookBubbleSetAlphaIfNeeded(UIView *bubble) {
    if (sBubbleSetAlphaHooked)
        return;
    sBubbleSetAlphaHooked = YES;

    Class cls = [bubble class];
    SEL sel = @selector(setAlpha:);
    if (!class_getInstanceMethod(cls, sel))
        return;
    MSHookMessageEx(cls, sel, (IMP)SPKChromeGlassHookedSetAlpha, (IMP *)&orig_bubbleSetAlpha);
}

#pragma mark - Public

UIView *SPKChromeGlassMirrorMakeBubble(NSString *accessibilityIdentifier) {
    // Only since iOS 26. It stays empty until the first copy.
    if (!NSClassFromString(@"UIGlassEffect"))
        return nil;

    UIVisualEffectView *glassView = [[UIVisualEffectView alloc] initWithEffect:nil];
    glassView.userInteractionEnabled = NO;
    glassView.clipsToBounds = YES;
    glassView.layer.cornerCurve = kCACornerCurveContinuous;
    glassView.accessibilityIdentifier = accessibilityIdentifier;
    return glassView;
}

void SPKChromeGlassMirrorAttach(UIView *glassView, UIButton *button) {
    if (!glassView || !button)
        return;

    // Beside the icon, so it disappears from screenshots too.
    UIView *host = button;
    if ([button isKindOfClass:[SPKChromeButton class]]) {
        host = ((SPKChromeButton *)button).iconView.superview ?: button;
    }

    if (glassView.superview != host) {
        [host insertSubview:glassView atIndex:0];
    }
    [host sendSubviewToBack:glassView]; // behind the icon

    CGRect bounds = host.bounds;
    if (!CGRectEqualToRect(glassView.frame, bounds)) {
        glassView.frame = bounds;
    }
    CGFloat radius = MIN(bounds.size.width, bounds.size.height) / 2.0;
    if (glassView.layer.cornerRadius != radius) {
        glassView.layer.cornerRadius = radius;
    }

    CGFloat buttonRadius = MIN(button.bounds.size.width, button.bounds.size.height) / 2.0;
    if (button.layer.cornerRadius != buttonRadius) {
        button.layer.cornerRadius = buttonRadius;
        button.layer.cornerCurve = kCACornerCurveContinuous;
    }
}

CGFloat SPKChromeGlassMirrorSync(UIView *glassView, UIView *chromeView) {
    if (chromeView) {
        [SPKChromeGlassRegisteredChrome() addObject:chromeView];
    }

    UIVisualEffectView *igBubble = nil;
    CGFloat alpha = -1.0;
    SPKChromeGlassAccumulate(chromeView, &igBubble, &alpha);

    UIVisualEffectView *bubbleView = [glassView isKindOfClass:[UIVisualEffectView class]]
                                         ? (UIVisualEffectView *)glassView
                                         : nil;
    if (bubbleView && igBubble) {
        // Changed only when needed, since it takes time.
        UIVisualEffect *igEffect = igBubble.effect;
        if (igEffect && bubbleView.effect != igEffect) {
            bubbleView.effect = igEffect;
        }
        // The thin circle around it.
        CGFloat borderWidth = igBubble.layer.borderWidth;
        if (bubbleView.layer.borderWidth != borderWidth) {
            bubbleView.layer.borderWidth = borderWidth;
        }
        CGColorRef borderColor = igBubble.layer.borderColor;
        CGColorRef currentColor = bubbleView.layer.borderColor;
        if (currentColor != borderColor &&
            !(currentColor && borderColor && CGColorEqualToColor(currentColor, borderColor))) {
            bubbleView.layer.borderColor = borderColor;
        }
    }

    if (glassView) {
        CGFloat targetAlpha = alpha > 0.0 ? MIN(alpha, 1.0) : 0.0;
        if (glassView.alpha != targetAlpha) {
            glassView.alpha = targetAlpha;
        }
    }
    return alpha;
}
