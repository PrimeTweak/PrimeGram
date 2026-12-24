#import "../../Shared/ActionButton/ActionButtonCore.h"
#import "../../Shared/ActionButton/SPKActionButtonConfiguration.h"
#import "../../Utils.h"
#import "../../AssetUtils.h"
#import "InstantsManualSeen.h"
#import "InstantsModeViews.h"
#import "InstantsResolver.h"
#import <objc/runtime.h>
#import <substrate.h>

static NSInteger const kSPKInstantsActionButtonTag = 921399;
static NSInteger const kSPKInstantsMarkSeenButtonTag = 921400;

// MARK: - Anchor Helpers

static UIView *SPKInstantsHeaderOwnedView(UIView *header, NSString *key) {
    if (!header || key.length == 0)
        return nil;
    id view = nil;
    @try {
        view = SPKKVCObject(header, key);
    } @catch (__unused NSException *e) {
    }
    if (![view isKindOfClass:UIView.class]) {
        Ivar ivar = class_getInstanceVariable(header.class, key.UTF8String);
        if (ivar)
            @try {
                view = object_getIvar(header, ivar);
            } @catch (__unused NSException *e) {
            }
    }
    return [view isKindOfClass:UIView.class] ? (UIView *)view : nil;
}

static UIView *SPKInstantsHeaderArchiveButton(UIView *header) {
    UIView *btn = SPKInstantsHeaderOwnedView(header, @"archiveButton");
    if (btn && btn.superview == header && !btn.hidden && btn.alpha >= 0.01)
        return btn;
    return nil;
}

static UIView *SPKInstantsFallbackRightAnchor(UIView *header, UIView *button) {
    CGFloat halfWidth = header.bounds.size.width / 2.0;
    UIView *anchor = nil;
    CGFloat minX = CGFLOAT_MAX;
    for (UIView *sub in header.subviews) {
        if (sub == button || sub.hidden || sub.alpha < 0.01)
            continue;
        if (sub.bounds.size.width < 4.0 || sub.bounds.size.height < 4.0)
            continue;
        if (CGRectGetMidX(sub.frame) < halfWidth)
            continue;
        if (CGRectGetMinX(sub.frame) < minX) {
            anchor = sub;
            minX = CGRectGetMinX(sub.frame);
        }
    }
    return anchor;
}

// MARK: - Header Visibility

static BOOL SPKInstantsHeaderIsVisible(UIView *header) {
    if (!header || header.hidden || header.alpha < 0.01 || !header.window)
        return NO;
    if (header.bounds.size.width < 10.0 || header.bounds.size.height < 10.0)
        return NO;
    return CGRectIntersectsRect([header convertRect:header.bounds toView:header.window], header.window.bounds);
}

/// YES when an Instant is being watched, not taken.
static BOOL SPKInstantsHeaderIsConsumption(UIView *header) {
    UIWindow *window = header.window;
    // The camera has its own button in the same place.
    return SPKInstantsWindowShowsSnapView(window) && !SPKInstantsWindowShowsCreationView(window);
}

// YES once the button has its menu.
static BOOL SPKInstantsActionButtonIsConfigured(UIButton *button) {
    return button.menu != nil || SPKActionButtonContextFromButton(button) != nil;
}

// MARK: - Action Context

static SPKActionButtonContext *SPKInstantsActionContext(UIView *header, UIButton *button) {
    SPKActionButtonContext *context = [[SPKActionButtonContext alloc] init];
    context.source = SPKActionButtonSourceInstants;
    context.view = button ?: header;
    context.controller = [SPKUtils viewControllerForAncestralView:header] ?: topMostController();
    context.settingsTitle = SPKActionButtonTopicTitleForSource(SPKActionButtonSourceInstants);
    context.supportedActions = SPKActionButtonSupportedActionsForSource(SPKActionButtonSourceInstants);
    __weak UIView *weakHeader = header;
    __block SPKInstantsResolverResult *resolvedResult = nil;
    __block BOOL clearScheduled = NO;
    void (^scheduleClear)(void) = ^{
        if (clearScheduled)
            return;
        clearScheduled = YES;
        dispatch_async(dispatch_get_main_queue(), ^{
            resolvedResult = nil;
            clearScheduled = NO;
        });
    };
    SPKInstantsResolverResult * (^resolve)(NSString *) = ^SPKInstantsResolverResult *(NSString *reason) {
        if (!resolvedResult) {
            resolvedResult = SPKInstantsResolveForHeader(weakHeader);
            scheduleClear();
        }
        return resolvedResult;
    };
    context.mediaResolver = ^id(__unused SPKActionButtonContext *ctx) {
        SPKInstantsResolverResult *r = resolve(@"media");
        if (!r)
            return nil;
        // The Instant on screen comes first.
        if (r.activeSnap)
            return r.activeSnap;
        if (r.snaps.count == 0)
            return nil;
        NSInteger idx = r.activeIndex;
        return (idx >= 0 && idx < (NSInteger)r.snaps.count) ? r.snaps[idx] : nil;
    };
    context.bulkMediaResolver = ^id(__unused SPKActionButtonContext *ctx) {
        return resolve(@"bulk").snaps ?: @[];
    };
    context.currentIndexResolver = ^NSInteger(__unused SPKActionButtonContext *ctx) {
        SPKInstantsResolverResult *r = resolve(@"index");
        return r ? r.activeIndex : 0;
    };
    return context;
}

// MARK: - Button Placement

/// Compares places only. While its menu opens, iOS hides the button for a moment, which is
/// normal.
static BOOL SPKInstantsActionFrameMatches(UIButton *button, CGRect frame) {
    if (![button isKindOfClass:[UIButton class]] || !button.superview)
        return NO;
    return ABS(CGRectGetMinX(button.frame) - CGRectGetMinX(frame)) < 0.5 &&
           ABS(CGRectGetMinY(button.frame) - CGRectGetMinY(frame)) < 0.5 &&
           ABS(CGRectGetWidth(button.frame) - CGRectGetWidth(frame)) < 0.5 &&
           ABS(CGRectGetHeight(button.frame) - CGRectGetHeight(frame)) < 0.5;
}

static CGRect SPKInstantsButtonFrame(UIView *header, UIButton *button) {
    CGFloat side = 44.0;
    UIView *anchor = SPKInstantsHeaderArchiveButton(header) ?: SPKInstantsFallbackRightAnchor(header, button);
    if (anchor) {
        return CGRectMake(CGRectGetMinX(anchor.frame) - side,
                          CGRectGetMidY(anchor.frame) - side / 2.0, side, side);
    }
    return CGRectMake(header.bounds.size.width - side - 12.0,
                      (header.bounds.size.height - side) / 2.0, side, side);
}

static void SPKInstantsPlaceButton(UIView *header) {
    if (!header)
        return;

    UIButton *existing = (UIButton *)[header viewWithTag:kSPKInstantsActionButtonTag];

    // Checked first, so the button is removed when the header changes from watching to taking
    // an Instant.
    if (![SPKUtils getBoolPref:@"instants_action_btn"]) {
        [existing removeFromSuperview];
        return;
    }
    if (!SPKInstantsHeaderIsVisible(header)) {
        [existing removeFromSuperview];
        return;
    }

    // Shown even when every Instant has been seen, since the one on screen can still be read.
    if (!SPKInstantsHeaderIsConsumption(header)) {
        [existing removeFromSuperview];
        return;
    }

    // Already in place: nothing is touched. Any change while the menu opens or closes would
    // break its animation.
    if (existing && SPKInstantsActionButtonIsConfigured(existing) && existing.superview == header) {
        CGRect expectedFrame = SPKInstantsButtonFrame(header, existing);
        if (SPKInstantsActionFrameMatches(existing, expectedFrame)) {
            return;
        }
    }

    UIButton *button = existing;
    BOOL isNew = (button == nil);
    if (isNew) {
        button = SPKActionButtonWithTag(header, kSPKInstantsActionButtonTag);
        button.translatesAutoresizingMaskIntoConstraints = YES;
        [header addSubview:button];
        SPKApplyButtonStyle(button, SPKActionButtonSourceInstants);
    }

    // Its menu is created once.
    if (!SPKInstantsActionButtonIsConfigured(button)) {
        SPKConfigureActionButton(button, SPKInstantsActionContext(header, button));

        // Tries once more a moment later when the Instant was not ready.
        if (!SPKInstantsActionButtonIsConfigured(button)) {
            __weak UIView *weakHeader = header;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                UIView *strongHeader = weakHeader;
                if (!strongHeader || !strongHeader.window)
                    return;
                UIButton *retryButton = (UIButton *)[strongHeader viewWithTag:kSPKInstantsActionButtonTag];
                if (retryButton && !SPKInstantsActionButtonIsConfigured(retryButton)) {
                    SPKConfigureActionButton(retryButton, SPKInstantsActionContext(strongHeader, retryButton));
                    retryButton.hidden = NO;
                    retryButton.alpha = 1.0;
                }
            });
        }
    }

    CGRect expectedFrame = SPKInstantsButtonFrame(header, button);
    if (!SPKInstantsActionFrameMatches(button, expectedFrame))
        button.frame = expectedFrame;
    button.hidden = NO;
    button.alpha = 1.0;
    [header bringSubviewToFront:button];
}

// MARK: - Mark as Seen Button

/// To the left of the action button. A button, because the action menu cannot follow the
/// Instant on screen.
@interface SPKInstantsMarkSeenButtonTarget : NSObject
@end

@implementation SPKInstantsMarkSeenButtonTarget

+ (instancetype)shared {
    static SPKInstantsMarkSeenButtonTarget *sShared = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        sShared = [[SPKInstantsMarkSeenButtonTarget alloc] init];
    });
    return sShared;
}

- (void)buttonTapped:(UIButton *)sender {
    UIView *header = sender.superview;
    if (!header)
        return;
    SPKExecuteActionIdentifier(kSPKActionInstantsMarkSeen,
                              SPKInstantsActionContext(header, sender), NO);
}

@end

static CGRect SPKInstantsMarkSeenButtonFrame(UIView *header, UIView *button) {
    CGFloat side = 44.0;
    // Placed from the action button, so both stay side by side.
    UIButton *actionButton = (UIButton *)[header viewWithTag:kSPKInstantsActionButtonTag];
    if (![actionButton isKindOfClass:UIButton.class] || actionButton.superview != header) {
        // Takes its place when there is no action button.
        return SPKInstantsButtonFrame(header, (UIButton *)button);
    }
    CGRect actionFrame = actionButton.frame;
    return CGRectMake(CGRectGetMinX(actionFrame) - side, CGRectGetMinY(actionFrame),
                      side, CGRectGetHeight(actionFrame));
}

static void SPKInstantsPlaceMarkSeenButton(UIView *header) {
    if (!header)
        return;

    UIButton *existing = (UIButton *)[header viewWithTag:kSPKInstantsMarkSeenButtonTag];
    if (!SPKInstantsManualSeenIsEnabled() || !SPKInstantsHeaderIsVisible(header) ||
        !SPKInstantsHeaderIsConsumption(header)) {
        [existing removeFromSuperview];
        return;
    }

    UIButton *button = existing;
    if (!button) {
        button = [UIButton buttonWithType:UIButtonTypeSystem];
        button.tag = kSPKInstantsMarkSeenButtonTag;
        button.translatesAutoresizingMaskIntoConstraints = YES;
        button.tintColor = UIColor.whiteColor;
        button.adjustsImageWhenHighlighted = YES;
        button.accessibilityLabel = @"Mark as Seen";
        [button setImage:[SPKAssetUtils instagramIconNamed:@"eye"
                                                pointSize:24.0
                                            renderingMode:UIImageRenderingModeAlwaysTemplate]
                forState:UIControlStateNormal];
        [button addTarget:[SPKInstantsMarkSeenButtonTarget shared]
                      action:@selector(buttonTapped:)
            forControlEvents:UIControlEventTouchUpInside];
        [header addSubview:button];
        SPKApplyButtonStyle(button, SPKActionButtonSourceInstants);
    }

    CGRect expectedFrame = SPKInstantsMarkSeenButtonFrame(header, button);
    if (!SPKInstantsActionFrameMatches(button, expectedFrame))
        button.frame = expectedFrame;
    button.hidden = NO;
    button.alpha = 1.0;
    [header bringSubviewToFront:button];
}

// MARK: - Hook

typedef void (*SPKInstantsHeaderLayoutIMP)(id, SEL);
static SPKInstantsHeaderLayoutIMP orig_instantsHeaderLayoutSubviews = NULL;

static void replaced_instantsHeaderLayoutSubviews(id self, SEL _cmd) {
    if (orig_instantsHeaderLayoutSubviews)
        orig_instantsHeaderLayoutSubviews(self, _cmd);
    SPKInstantsPlaceButton((UIView *)self);
    SPKInstantsPlaceMarkSeenButton((UIView *)self);
}

static void SPKHookInstanceMethod(const char *className, SEL selector, IMP replacement, IMP *original) {
    Class cls = objc_getClass(className);
    Method method = cls ? class_getInstanceMethod(cls, selector) : NULL;
    if (!cls || !method) {
        return;
    }
    MSHookMessageEx(cls, selector, replacement, original);
}

// MARK: - Retry & Installation

static BOOL sSPKInstantsActionButtonHooksInstalled = NO;
static BOOL sSPKInstantsActionButtonRetryScheduled = NO;

static void SPKInstallInstantsActionButtonHooksAttempt(NSUInteger attempt) {
    if (sSPKInstantsActionButtonHooksInstalled)
        return;

    Class headerClass = objc_getClass("_TtC45IGQuickSnapNavigationV3HeaderButtonController39IGQuickSnapNavigationV3HeaderButtonView");
    if (!headerClass) {
        if (attempt >= 60) {
            return;
        }
        if (!sSPKInstantsActionButtonRetryScheduled) {
            sSPKInstantsActionButtonRetryScheduled = YES;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                sSPKInstantsActionButtonRetryScheduled = NO;
                SPKInstallInstantsActionButtonHooksAttempt(attempt + 1);
            });
        }
        return;
    }

    SPKHookInstanceMethod("_TtC45IGQuickSnapNavigationV3HeaderButtonController39IGQuickSnapNavigationV3HeaderButtonView",
                          @selector(layoutSubviews),
                          (IMP)replaced_instantsHeaderLayoutSubviews,
                          (IMP *)&orig_instantsHeaderLayoutSubviews);
    SPKInstallInstantsModeViewHooks();
    SPKInstallInstantsResolverHooks();
    sSPKInstantsActionButtonHooksInstalled = YES;
}

extern "C" void SPKInstallInstantsActionButtonHooksIfEnabled(void) {
    SPKInstallInstantsActionButtonHooksAttempt(0);
}
