#import "SPKIGAlertPresenter.h"
#import "../../InstagramHeaders.h"
#import "../../Utils.h"
#include <CoreGraphics/CGGeometry.h>
#include <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>

static const void *kSPKIGAlertInputViewKey = &kSPKIGAlertInputViewKey;
static const void *kSPKIGAlertInputFieldKey = &kSPKIGAlertInputFieldKey;
static const void *kSPKIGAlertInputHasMessageKey = &kSPKIGAlertInputHasMessageKey;
static const void *kSPKIGAlertKeyboardAvoiderKey = &kSPKIGAlertKeyboardAvoiderKey;
static const CGFloat kSPKIGAlertKeyboardGap = 16.0;
static const CGFloat kSPKIGAlertInputHeight = 44.0;
static const CGFloat kSPKIGAlertInputVerticalPadding = 14.0;
static const CGFloat kSPKIGAlertInputBottomPadding = 12.0;
static const CGFloat kSPKIGAlertInputHorizontalInset = 24.0;

static CGSize (*sSPKIGAlertOriginalSizeThatFits)(id, SEL, CGSize);
static void (*sSPKIGAlertOriginalLayoutSubviews)(id, SEL);
static BOOL sSPKIGAlertHooksInstalled;

// Keeps the buttons above the keyboard, by scrolling the window behind.
@interface SPKIGAlertKeyboardAvoider : NSObject
@property (nonatomic, weak) UIView *alertView;
@property (nonatomic, weak) UIView *card;
@property (nonatomic, weak) UIView *shiftedContainer;
@property (nonatomic, assign) CGRect keyboardScreenFrame;
- (instancetype)initWithAlertView:(UIView *)alertView;
- (void)applyAnimated:(BOOL)animated duration:(NSTimeInterval)duration options:(UIViewAnimationOptions)options;
@end

@implementation SPKIGAlertKeyboardAvoider

- (instancetype)initWithAlertView:(UIView *)alertView {
    if ((self = [super init])) {
        _alertView = alertView;
        _keyboardScreenFrame = CGRectNull;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(keyboardFrameChanged:) name:UIKeyboardWillChangeFrameNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(keyboardWillHide:) name:UIKeyboardWillHideNotification object:nil];
    }
    return self;
}

// Moves the window up. The dark background stays in place.
static void SPKIGAlertSetBackdropLift(UIView *container, UIView *card, CGFloat lift) {
    CGRect bounds = container.bounds;
    bounds.origin.y = lift;
    container.bounds = bounds;
    for (UIView *sibling in container.subviews) {
        if (sibling != card)
            sibling.transform = CGAffineTransformMakeTranslation(0.0, lift);
    }
}

- (void)dealloc {
    UIView *container = _shiftedContainer;
    if (container && container.bounds.origin.y != 0.0)
        SPKIGAlertSetBackdropLift(container, _card, 0.0);
}

- (void)keyboardFrameChanged:(NSNotification *)notification {
    NSValue *frameValue = notification.userInfo[UIKeyboardFrameEndUserInfoKey];
    self.keyboardScreenFrame = frameValue ? frameValue.CGRectValue : CGRectNull;
    [self applyForNotification:notification];
}

- (void)keyboardWillHide:(NSNotification *)notification {
    self.keyboardScreenFrame = CGRectNull;
    [self applyForNotification:notification];
}

- (void)applyForNotification:(NSNotification *)notification {
    NSTimeInterval duration = [notification.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    UIViewAnimationOptions curve = (UIViewAnimationOptions)([notification.userInfo[UIKeyboardAnimationCurveUserInfoKey] unsignedIntegerValue] << 16);
    [self applyAnimated:duration > 0.0 duration:duration options:curve];

    // The keyboard can come first.
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf applyAnimated:YES duration:0.25 options:UIViewAnimationOptionCurveEaseOut];
    });
}

// The window itself, found once.
- (UIView *)cardForAlertView:(UIView *)alertView inWindow:(UIWindow *)window {
    UIView *card = self.card;
    if (card.window == window)
        return card;
    card = alertView;
    for (UIView *view = alertView.superview; view && view != window; view = view.superview) {
        if (CGRectGetHeight(view.bounds) >= CGRectGetHeight(window.bounds) - 1.0)
            break;
        card = view;
    }
    self.card = card;
    return card;
}

- (void)applyAnimated:(BOOL)animated duration:(NSTimeInterval)duration options:(UIViewAnimationOptions)options {
    UIView *alertView = self.alertView;
    UIWindow *window = alertView.window;
    if (!window)
        return;

    UIView *card = [self cardForAlertView:alertView inWindow:window];
    UIView *container = card.superview;
    // Never moves the app behind.
    UIView *rootView = window.rootViewController.viewIfLoaded;
    if (!container || container == window || (rootView && [rootView isDescendantOfView:container]))
        return;

    CGFloat applied = container.bounds.origin.y;
    CGFloat lift = 0.0;
    if (!CGRectIsNull(self.keyboardScreenFrame)) {
        CGRect keyboard = [window convertRect:self.keyboardScreenFrame fromCoordinateSpace:window.screen.coordinateSpace];
        // Without the scroll already made.
        CGRect onScreen = [card convertRect:card.bounds toView:nil];
        CGFloat restingBottom = CGRectGetMaxY(onScreen) + applied;
        CGFloat restingTop = CGRectGetMinY(onScreen) + applied;
        if (CGRectGetMinY(keyboard) < CGRectGetHeight(window.bounds)) {
            lift = MAX(0.0, restingBottom + kSPKIGAlertKeyboardGap - CGRectGetMinY(keyboard));
            // The title stays visible.
            lift = MIN(lift, MAX(0.0, restingTop - (window.safeAreaInsets.top + kSPKIGAlertKeyboardGap)));
        }
    }

    if (fabs(applied - lift) < 0.5)
        return;
    self.shiftedContainer = container;
    void (^move)(void) = ^{
        SPKIGAlertSetBackdropLift(container, card, lift);
    };
    if (animated) {
        [UIView animateWithDuration:duration delay:0.0 options:options | UIViewAnimationOptionBeginFromCurrentState animations:move completion:nil];
    } else {
        move();
    }
}

@end

@implementation SPKIGAlertAction

+ (instancetype)actionWithTitle:(NSString *)title
                          style:(SPKIGAlertActionStyle)style
                        handler:(SPKIGAlertActionHandler)handler {
    SPKIGAlertAction *action = [[self alloc] init];
    action->_title = [title copy];
    action->_style = style;
    action->_handler = [handler copy];
    return action;
}

@end

static UIViewController *SPKIGResolvedPresenter(UIViewController *presenter) {
    return presenter ?: topMostController();
}

static id SPKIGGetIvarObject(id object, const char *name) {
    if (!object || !name)
        return nil;
    Ivar ivar = class_getInstanceVariable([object class], name);
    if (!ivar)
        return nil;
    return object_getIvar(object, ivar);
}

static void SPKIGCallActionHandler(SPKIGAlertAction *action) {
    if (action.handler) {
        action.handler();
    }
}

static UIAlertActionStyle SPKUIKitActionStyle(SPKIGAlertActionStyle style) {
    switch (style) {
    case SPKIGAlertActionStyleCancel:
        return UIAlertActionStyleCancel;
    case SPKIGAlertActionStyleDestructive:
        /// iOS chooses this red.
        return UIAlertActionStyleDestructive;
    case SPKIGAlertActionStyleDefault:
    default:
        return UIAlertActionStyleDefault;
    }
}

// Instagram's numbers: 0 main, 1 other, 2 other in bold, 3 delete, 4 delete in bold. Any other
// one closes the app.
static const long long kSPKIGNativeAlertStylePrimary = 0;
static const long long kSPKIGNativeAlertStyleSecondary = 1;
static const long long kSPKIGNativeAlertStyleDestructiveEmphasized = 4;

// Only one button stands out.
static BOOL SPKIGActionsHaveSinglePrimary(NSArray<SPKIGAlertAction *> *actions) {
    NSUInteger ordinary = 0;
    for (SPKIGAlertAction *action in actions) {
        if (action.style == SPKIGAlertActionStyleDestructive)
            return NO;
        if (action.style == SPKIGAlertActionStyleDefault)
            ordinary++;
    }
    return ordinary == 1 && actions.count > 1;
}

static long long SPKIGNativeAlertActionStyle(SPKIGAlertActionStyle style, BOOL singlePrimary) {
    switch (style) {
    case SPKIGAlertActionStyleDestructive:
        return kSPKIGNativeAlertStyleDestructiveEmphasized;
    case SPKIGAlertActionStyleDefault:
        return singlePrimary ? kSPKIGNativeAlertStylePrimary : kSPKIGNativeAlertStyleSecondary;
    case SPKIGAlertActionStyleCancel:
    default:
        return kSPKIGNativeAlertStyleSecondary;
    }
}

static long long SPKIGNativeActionSheetStyle(SPKIGAlertActionStyle style) {
    // Another list of numbers: 0 normal, 1 delete, 2 cancel.
    switch (style) {
    case SPKIGAlertActionStyleCancel:
        return 2;
    case SPKIGAlertActionStyleDestructive:
        return 1;
    case SPKIGAlertActionStyleDefault:
    default:
        return 0;
    }
}

// Cancel goes last.
static NSArray<SPKIGAlertAction *> *SPKIGActionsInDialogOrder(NSArray<SPKIGAlertAction *> *actions) {
    NSMutableArray<SPKIGAlertAction *> *ordered = [NSMutableArray arrayWithCapacity:actions.count];
    NSMutableArray<SPKIGAlertAction *> *cancels = [NSMutableArray array];
    for (SPKIGAlertAction *action in actions) {
        [(action.style == SPKIGAlertActionStyleCancel ? cancels : ordered) addObject:action];
    }
    [ordered addObjectsFromArray:cancels];
    return ordered;
}

static NSString *SPKIGDescriptionTextForInputAlert(NSString *message) {
    return message.length > 0 ? message : nil;
}

static void SPKIGPresentUIKitAlert(UIViewController *presenter,
                                   NSString *title,
                                   NSString *message,
                                   NSArray<SPKIGAlertAction *> *actions,
                                   UIAlertControllerStyle style) {
    UIViewController *resolvedPresenter = SPKIGResolvedPresenter(presenter);
    if (!resolvedPresenter)
        return;

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:message
                                                            preferredStyle:style];
    for (SPKIGAlertAction *action in actions) {
        [alert addAction:[UIAlertAction actionWithTitle:action.title
                                                  style:SPKUIKitActionStyle(action.style)
                                                handler:^(__unused UIAlertAction *uiAction) {
                                                    SPKIGCallActionHandler(action);
                                                }]];
    }

    if (style == UIAlertControllerStyleActionSheet && alert.popoverPresentationController) {
        alert.popoverPresentationController.sourceView = resolvedPresenter.view;
        alert.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(resolvedPresenter.view.bounds),
                                                                    CGRectGetMidY(resolvedPresenter.view.bounds),
                                                                    1.0,
                                                                    1.0);
    }
    [resolvedPresenter presentViewController:alert animated:YES completion:nil];
}

static void SPKIGPresentUIKitTextInputAlert(UIViewController *presenter,
                                            NSString *title,
                                            NSString *message,
                                            NSString *placeholder,
                                            NSString *initialText,
                                            BOOL autocapitalized,
                                            NSString *confirmTitle,
                                            NSString *cancelTitle,
                                            SPKIGAlertActionStyle confirmStyle,
                                            SPKIGAlertTextHandler confirmBlock,
                                            SPKIGAlertActionHandler cancelBlock) {
    UIViewController *resolvedPresenter = SPKIGResolvedPresenter(presenter);
    if (!resolvedPresenter)
        return;

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = placeholder;
        field.text = initialText;
        field.autocapitalizationType = autocapitalized ? UITextAutocapitalizationTypeWords : UITextAutocapitalizationTypeNone;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:cancelTitle
                                              style:UIAlertActionStyleCancel
                                            handler:^(__unused UIAlertAction *action) {
                                                if (cancelBlock)
                                                    cancelBlock();
                                            }]];
    [alert addAction:[UIAlertAction actionWithTitle:confirmTitle
                                              style:SPKUIKitActionStyle(confirmStyle)
                                            handler:^(__unused UIAlertAction *action) {
                                                if (confirmBlock)
                                                    confirmBlock(alert.textFields.firstObject.text);
                                            }]];
    [resolvedPresenter presentViewController:alert animated:YES completion:nil];
}

static UIView *SPKIGCreateInputView(NSString *placeholder, NSString *initialText, BOOL autocapitalized, UITextField **textFieldOut) {
    Class formFieldContainerClass = NSClassFromString(@"IGDSFormField");
    UIView *inputView = nil;
    UITextField *textField = nil;

    if (formFieldContainerClass && [formFieldContainerClass instancesRespondToSelector:@selector(initWithFrame:)]) {
        inputView = [[formFieldContainerClass alloc] initWithFrame:CGRectMake(0.0, 0.0, 260.0, kSPKIGAlertInputHeight)];
        if ([inputView respondsToSelector:@selector(formField)]) {
            textField = ((id (*)(id, SEL))objc_msgSend)(inputView, @selector(formField));
        }
    }

    if (!textField) {
        Class formFieldClass = NSClassFromString(@"IGFormField");
        if (formFieldClass && [formFieldClass instancesRespondToSelector:@selector(initWithFrame:)]) {
            textField = [[formFieldClass alloc] initWithFrame:CGRectMake(0.0, 0.0, 260.0, kSPKIGAlertInputHeight)];
            inputView = textField;
        }
    }

    if (!textField) {
        textField = [[UITextField alloc] initWithFrame:CGRectMake(0.0, 0.0, 260.0, kSPKIGAlertInputHeight)];
        inputView = textField;
    }

    if (inputView != textField && !textField.superview) {
        textField.frame = CGRectInset(inputView.bounds, 12.0, 0.0);
        textField.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [inputView addSubview:textField];
    }
    UIColor *placeholderColor = [UIColor secondaryLabelColor];
    UIColor *fieldBackground = [UIColor colorWithWhite:0.5 alpha:0.1];

    inputView.backgroundColor = fieldBackground;
    inputView.layer.cornerRadius = 16.0;
    inputView.frame = CGRectMake(0.0, 0.0, 260.0, kSPKIGAlertInputHeight);
    inputView.clipsToBounds = NO;

    textField.backgroundColor = UIColor.clearColor;
    textField.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightRegular];
    textField.textColor = UIColor.labelColor;
    textField.tintColor = [UIColor systemBlueColor];
    textField.attributedPlaceholder = placeholder.length > 0
                                          ? [[NSAttributedString alloc] initWithString:placeholder attributes:@{NSForegroundColorAttributeName : placeholderColor}]
                                          : nil;
    textField.text = initialText;
    textField.clearButtonMode = UITextFieldViewModeWhileEditing;
    textField.autocapitalizationType = autocapitalized ? UITextAutocapitalizationTypeWords : UITextAutocapitalizationTypeNone;
    textField.returnKeyType = UIReturnKeyDone;
    textField.borderStyle = UITextBorderStyleNone;
    textField.leftView = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 12.0, 1.0)];
    textField.leftViewMode = UITextFieldViewModeAlways;

    // Removes the line under the field.
    CALayer *bottomDivider = SPKIGGetIvarObject(textField, "_bottomDivider");
    if ([bottomDivider isKindOfClass:[CALayer class]])
        bottomDivider.hidden = YES;

    if (textFieldOut) {
        *textFieldOut = textField;
    }
    return inputView;
}

static CGRect SPKIGFrameInView(UIView *source, UIView *target) {
    if (!source || !target)
        return CGRectNull;
    return [source.superview convertRect:source.frame toView:target];
}

static CGFloat SPKIGMeasuredBottomForLabelInView(UIView *labelView, UIView *target) {
    if (!labelView || !target)
        return CGFLOAT_MIN;
    if (labelView.hidden)
        return CGFLOAT_MIN;
    if (labelView.alpha <= 0.01)
        return CGFLOAT_MIN;

    // An empty text
    if ([labelView isKindOfClass:[UILabel class]]) {
        UILabel *label = (UILabel *)labelView;
        if (label.text.length == 0 && label.attributedText.length == 0) {
            return CGFLOAT_MIN;
        }
    } else if ([labelView respondsToSelector:@selector(text)]) {
        @try {
            NSString *text = [labelView valueForKey:@"text"];
            if ([text isKindOfClass:[NSString class]] && text.length == 0) {
                return CGFLOAT_MIN;
            }
        } @catch (__unused NSException *e) {
        }
    }

    CGRect frame = SPKIGFrameInView(labelView, target);
    if (CGRectIsNull(frame))
        return CGFLOAT_MIN;
    if (frame.size.height <= 0.0)
        return CGFLOAT_MIN;

    CGFloat measuredHeight = CGRectGetHeight(frame);
    if ([labelView respondsToSelector:@selector(sizeThatFits:)]) {
        CGSize measured = [labelView sizeThatFits:CGSizeMake(CGRectGetWidth(frame), CGFLOAT_MAX)];
        if (measured.height > 0.0) {
            measuredHeight = MAX(measuredHeight, ceil(measured.height));
        }
    }

    return CGRectGetMinY(frame) + measuredHeight;
}

static CGFloat SPKIGMinimumButtonY(NSArray<UIView *> *buttons, UIView *coordinateView) {
    if (!coordinateView || ![buttons isKindOfClass:[NSArray class]] || buttons.count == 0)
        return CGFLOAT_MAX;

    CGFloat minY = CGFLOAT_MAX;
    for (UIView *button in buttons) {
        CGRect buttonFrame = SPKIGFrameInView(button, coordinateView);
        if (!CGRectIsNull(buttonFrame)) {
            minY = MIN(minY, CGRectGetMinY(buttonFrame));
        }
    }
    return minY;
}

static UIView *SPKIGDirectChildAncestor(UIView *view, UIView *root) {
    if (!view || !root)
        return nil;
    UIView *current = view;
    while (current && current.superview != root) {
        current = current.superview;
    }
    return (current && current.superview == root) ? current : nil;
}

static void SPKIGShiftButtonRegionToStartAtY(UIView *root, UIView *coordinateView, NSArray<UIView *> *buttons, CGFloat minimumY) {
    if (!root || !coordinateView || ![buttons isKindOfClass:[NSArray class]] || buttons.count == 0)
        return;

    UIView *inputView = objc_getAssociatedObject(coordinateView, kSPKIGAlertInputViewKey);
    if (!inputView) {
        inputView = objc_getAssociatedObject(root, kSPKIGAlertInputViewKey);
    }

    CGFloat minButtonY = SPKIGMinimumButtonY(buttons, coordinateView);
    if (minButtonY == CGFLOAT_MAX)
        return;

    CGFloat delta = ceil(minimumY - minButtonY);
    if (delta <= 0.0)
        return;

    // The views that hold the buttons.
    NSMutableSet<NSValue *> *shifted = [NSMutableSet set];
    for (UIView *button in buttons) {
        UIView *ancestor = SPKIGDirectChildAncestor(button, root);
        if (!ancestor || ancestor == inputView)
            continue;
        NSValue *key = [NSValue valueWithNonretainedObject:ancestor];
        if ([shifted containsObject:key])
            continue;
        [shifted addObject:key];

        CGRect frame = ancestor.frame;
        frame.origin.y += delta;
        ancestor.frame = frame;
    }

    // And what is beside them.
    for (UIView *subview in root.subviews) {
        if (subview == inputView)
            continue;
        NSValue *key = [NSValue valueWithNonretainedObject:subview];
        if ([shifted containsObject:key])
            continue;

        CGRect subviewFrame = SPKIGFrameInView(subview, coordinateView);
        if (CGRectIsNull(subviewFrame))
            continue;
        if (CGRectGetMinY(subviewFrame) < minButtonY - 10.0)
            continue;

        [shifted addObject:key];
        CGRect frame = subview.frame;
        frame.origin.y += delta;
        subview.frame = frame;
    }

    // Makes room.
    CGFloat maxBottom = 0.0;
    for (NSValue *val in shifted) {
        UIView *v = [val nonretainedObjectValue];
        CGFloat bottom = CGRectGetMaxY(v.frame);
        if (bottom > maxBottom)
            maxBottom = bottom;
    }
    if (maxBottom > CGRectGetHeight(root.bounds)) {
        CGRect rootFrame = root.frame;
        rootFrame.size.height = maxBottom;
        root.frame = rootFrame;
    }
}

static NSArray<UIView *> *SPKIGFindAlertButtons(id alertView) {
    if (!alertView)
        return @[];
    NSMutableArray<UIView *> *buttons = [NSMutableArray array];

    // 1. The known list
    id ivarButtons = SPKIGGetIvarObject(alertView, "_buttons");
    if ([ivarButtons isKindOfClass:[NSArray class]]) {
        for (id btn in ivarButtons) {
            if ([btn isKindOfClass:[UIView class]]) {
                [buttons addObject:btn];
            }
        }
        if (buttons.count > 0)
            return buttons.copy;
    }

    // 2. The other list
    id buttonToActionMap = SPKIGGetIvarObject(alertView, "_buttonToActionMap");
    if ([buttonToActionMap respondsToSelector:@selector(keyEnumerator)]) {
        for (id key in [buttonToActionMap keyEnumerator]) {
            if ([key isKindOfClass:[UIView class]]) {
                [buttons addObject:key];
            }
        }
        if (buttons.count > 0)
            return buttons.copy;
    }

    // 3. Searches the screen
    if ([alertView isKindOfClass:[UIView class]]) {
        NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:alertView];
        while (queue.count > 0) {
            UIView *current = queue.firstObject;
            [queue removeObjectAtIndex:0];

            NSString *className = NSStringFromClass([current class]);
            if ([current isKindOfClass:[UIButton class]] ||
                [className rangeOfString:@"Button"
                                 options:NSCaseInsensitiveSearch]
                        .location != NSNotFound ||
                [className rangeOfString:@"ActionView"
                                 options:NSCaseInsensitiveSearch]
                        .location != NSNotFound) {
                [buttons addObject:current];
            } else {
                [queue addObjectsFromArray:current.subviews];
            }
        }
    }

    return buttons.copy;
}

static CGSize SPKIGAlertHookSizeThatFits(id self, SEL _cmd, CGSize size) {
    CGSize fittingSize = sSPKIGAlertOriginalSizeThatFits ? sSPKIGAlertOriginalSizeThatFits(self, _cmd, size) : CGSizeZero;
    UIView *inputView = objc_getAssociatedObject(self, kSPKIGAlertInputViewKey);
    if (!inputView) {
        return fittingSize;
    }

    CGFloat extraHeight = kSPKIGAlertInputVerticalPadding + kSPKIGAlertInputHeight + kSPKIGAlertInputBottomPadding;
    fittingSize.height += extraHeight;
    return fittingSize;
}

static void SPKIGAlertHookLayoutSubviews(id self, SEL _cmd) {
    if (sSPKIGAlertOriginalLayoutSubviews) {
        sSPKIGAlertOriginalLayoutSubviews(self, _cmd);
    }

    UIView *alertView = (UIView *)self;
    UIView *inputView = objc_getAssociatedObject(self, kSPKIGAlertInputViewKey);
    if (!inputView)
        return;

    UIView *scrollView = SPKIGGetIvarObject(self, "_scrollView");
    UIView *container = scrollView ?: alertView;
    if (inputView.superview != container) {
        [inputView removeFromSuperview];
        [container addSubview:inputView];
    }

    UIView *descriptionLabel = SPKIGGetIvarObject(self, "_descriptionLabel");
    UIView *titleLabel = SPKIGGetIvarObject(self, "_titleLabel");
    CGFloat width = MIN(CGRectGetWidth(container.bounds) - (kSPKIGAlertInputHorizontalInset * 2.0), 280.0);
    width = MAX(width, 160.0);

    CGFloat labelBottom = CGFLOAT_MIN;
    CGFloat descBottom = SPKIGMeasuredBottomForLabelInView(descriptionLabel, container);
    CGFloat titleBottom = SPKIGMeasuredBottomForLabelInView(titleLabel, container);

    if (descBottom != CGFLOAT_MIN && titleBottom != CGFLOAT_MIN) {
        labelBottom = MAX(descBottom, titleBottom);
    } else if (descBottom != CGFLOAT_MIN) {
        labelBottom = descBottom;
    } else {
        labelBottom = titleBottom;
    }

    CGFloat y = labelBottom != CGFLOAT_MIN
                    ? labelBottom + kSPKIGAlertInputVerticalPadding
                    : kSPKIGAlertInputVerticalPadding;
    y = MAX(y, kSPKIGAlertInputVerticalPadding);

    CGFloat x = floor((CGRectGetWidth(container.bounds) - width) / 2.0);
    inputView.frame = CGRectMake(x, y, width, kSPKIGAlertInputHeight);

    NSArray<UIView *> *buttons = SPKIGFindAlertButtons(self);
    CGFloat minimumButtonY = CGRectGetMaxY(inputView.frame) + kSPKIGAlertInputBottomPadding;
    if (scrollView && [buttons isKindOfClass:[NSArray class]]) {
        // Buttons that scroll, and the others.
        NSMutableArray<UIView *> *buttonsInScroll = [NSMutableArray array];
        NSMutableArray<UIView *> *buttonsOutsideScroll = [NSMutableArray array];
        for (UIView *button in buttons) {
            BOOL insideScroll = NO;
            UIView *walk = button.superview;
            while (walk) {
                if (walk == scrollView) {
                    insideScroll = YES;
                    break;
                }
                if (walk == alertView)
                    break;
                walk = walk.superview;
            }
            if (insideScroll) {
                [buttonsInScroll addObject:button];
            } else {
                [buttonsOutsideScroll addObject:button];
            }
        }

        // Moves those that scroll.
        if (buttonsInScroll.count > 0) {
            SPKIGShiftButtonRegionToStartAtY(scrollView, scrollView, buttonsInScroll, minimumButtonY);
            // Makes room.
            if ([scrollView isKindOfClass:[UIScrollView class]]) {
                CGFloat maxBottom = 0.0;
                for (UIView *sub in scrollView.subviews) {
                    CGFloat bottom = CGRectGetMaxY(sub.frame);
                    if (bottom > maxBottom)
                        maxBottom = bottom;
                }
                ((UIScrollView *)scrollView).contentSize = CGSizeMake(CGRectGetWidth(scrollView.bounds), maxBottom);
            }
        }

        // Moves the others.
        if (buttonsOutsideScroll.count > 0) {
            CGRect inputFrameInAlert = SPKIGFrameInView(inputView, alertView);
            CGFloat minimumButtonYInAlert = CGRectIsNull(inputFrameInAlert)
                                                ? minimumButtonY
                                                : CGRectGetMaxY(inputFrameInAlert) + kSPKIGAlertInputBottomPadding;
            SPKIGShiftButtonRegionToStartAtY(alertView, alertView, buttonsOutsideScroll, minimumButtonYInAlert);
        }
    } else {
        SPKIGShiftButtonRegionToStartAtY(container, container, buttons, minimumButtonY);
    }

    // No empty space at the end.
    if (buttons.count > 0) {
        CGFloat maxButtonBottom = 0.0;
        for (UIView *button in buttons) {
            CGRect buttonFrameInAlert = SPKIGFrameInView(button, alertView);
            if (!CGRectIsNull(buttonFrameInAlert)) {
                CGFloat bottom = CGRectGetMaxY(buttonFrameInAlert);
                if (bottom > maxButtonBottom)
                    maxButtonBottom = bottom;
            }
        }
        if (maxButtonBottom > 0.0) {
            CGFloat desiredHeight = maxButtonBottom;
            CGFloat currentHeight = CGRectGetHeight(alertView.frame);
            if (currentHeight > desiredHeight + 1.0) {
                CGFloat shrink = currentHeight - desiredHeight;
                CGRect bounds = alertView.bounds;
                bounds.size.height = desiredHeight;
                alertView.bounds = bounds;

                // And the view around it.
                UIView *wrapper = alertView.superview;
                if (wrapper && fabs(CGRectGetHeight(wrapper.bounds) - currentHeight) < 2.0) {
                    CGRect wrapperFrame = wrapper.frame;
                    wrapperFrame.size.height = desiredHeight;
                    wrapperFrame.origin.y += shrink / 2.0;
                    wrapper.frame = wrapperFrame;
                }
            }
        }
    }

    SPKIGAlertKeyboardAvoider *avoider = objc_getAssociatedObject(self, kSPKIGAlertKeyboardAvoiderKey);
    [avoider applyAnimated:NO duration:0.0 options:0];
}

static void SPKIGSwizzleInstanceMethod(Class cls, SEL origSel, IMP newImp, IMP *outOrigImp) {
    if (!cls || !origSel || !newImp)
        return;
    Method origMethod = class_getInstanceMethod(cls, origSel);
    if (!origMethod)
        return;

    const char *types = method_getTypeEncoding(origMethod);
    IMP origImp = method_getImplementation(origMethod);

    if (class_addMethod(cls, origSel, newImp, types)) {
        if (outOrigImp)
            *outOrigImp = origImp;
    } else {
        IMP prevImp = method_setImplementation(origMethod, newImp);
        if (outOrigImp)
            *outOrigImp = prevImp;
    }
}

static void SPKIGInstallAlertHooksIfNeeded(Class alertClass) {
    if (sSPKIGAlertHooksInstalled || !alertClass)
        return;

    SPKIGSwizzleInstanceMethod(alertClass, @selector(sizeThatFits:), (IMP)SPKIGAlertHookSizeThatFits, (IMP *)&sSPKIGAlertOriginalSizeThatFits);
    SPKIGSwizzleInstanceMethod(alertClass, @selector(layoutSubviews), (IMP)SPKIGAlertHookLayoutSubviews, (IMP *)&sSPKIGAlertOriginalLayoutSubviews);

    sSPKIGAlertHooksInstalled = YES;
}

@implementation SPKIGAlertPresenter

+ (BOOL)presentAlertFromViewController:(UIViewController *)presenter
                                 title:(NSString *)title
                               message:(NSString *)message
                               actions:(NSArray<SPKIGAlertAction *> *)actions {
    Class actionClass = NSClassFromString(@"IGCustomAlertAction");
    Class alertClass = NSClassFromString(@"IGDSAlertDialogView");
    Class styleClass = NSClassFromString(@"IGDSAlertDialogStyle");
    SEL actionSelector = @selector(actionWithTitle:style:handler:);
    SEL alertSelector = NSSelectorFromString(@"initWithStyle:titleText:descriptionText:actions:showHorizontalButtons:");

    if (!actionClass || !alertClass || ![actionClass respondsToSelector:actionSelector] || ![alertClass instancesRespondToSelector:alertSelector]) {
        SPKIGPresentUIKitAlert(presenter, title, message, actions, UIAlertControllerStyleAlert);
        return NO;
    }

    SPKIGInstallAlertHooksIfNeeded(alertClass);

    BOOL singlePrimary = SPKIGActionsHaveSinglePrimary(actions);
    NSMutableArray *nativeActions = [NSMutableArray arrayWithCapacity:actions.count];
    for (SPKIGAlertAction *action in SPKIGActionsInDialogOrder(actions)) {
        id nativeAction = ((id (*)(id, SEL, id, long long, id))objc_msgSend)(actionClass,
                                                                             actionSelector,
                                                                             action.title,
                                                                             SPKIGNativeAlertActionStyle(action.style, singlePrimary),
                                                                             ^{
                                                                                 SPKIGCallActionHandler(action);
                                                                             });
        if (!nativeAction) {
            SPKIGPresentUIKitAlert(presenter, title, message, actions, UIAlertControllerStyleAlert);
            return NO;
        }
        [nativeActions addObject:nativeAction];
    }

    id style = styleClass ? [[styleClass alloc] init] : nil;
    id alertView = ((id (*)(id, SEL, id, id, id, id, BOOL))objc_msgSend)([alertClass alloc],
                                                                         alertSelector,
                                                                         style,
                                                                         title,
                                                                         message,
                                                                         nativeActions,
                                                                         NO);
    if (![alertView respondsToSelector:@selector(show)]) {
        SPKIGPresentUIKitAlert(presenter, title, message, actions, UIAlertControllerStyleAlert);
        return NO;
    }

    ((void (*)(id, SEL))objc_msgSend)(alertView, @selector(show));
    return YES;
}

+ (BOOL)presentActionSheetFromViewController:(UIViewController *)presenter
                                       title:(NSString *)title
                                     message:(NSString *)message
                                     actions:(NSArray<SPKIGAlertAction *> *)actions {
    return [self presentActionSheetFromViewController:presenter
                                                title:title
                                              message:message
                                              actions:actions
                                           forceSheet:NO];
}

+ (BOOL)presentActionSheetFromViewController:(UIViewController *)presenter
                                       title:(NSString *)title
                                     message:(NSString *)message
                                     actions:(NSArray<SPKIGAlertAction *> *)actions
                                  forceSheet:(BOOL)forceSheet {
    if (!forceSheet && SYSTEM_VERSION_GREATER_THAN_OR_EQUAL_TO(@"26.0")) {
        return [self presentAlertFromViewController:presenter
                                              title:title
                                            message:message
                                            actions:actions];
    }

    Class actionClass = NSClassFromString(@"IGActionSheetControllerAction");
    Class sheetClass = NSClassFromString(@"IGActionSheetController");
    SEL actionSelector = NSSelectorFromString(@"initWithTitle:subtitle:style:handler:accessibilityIdentifier:accessibilityLabel:");
    SEL sheetSelector = @selector(initWithActions:);

    if (!actionClass || !sheetClass || ![actionClass instancesRespondToSelector:actionSelector] || ![sheetClass instancesRespondToSelector:sheetSelector]) {
        SPKIGPresentUIKitAlert(presenter, title, message, actions, UIAlertControllerStyleActionSheet);
        return NO;
    }

    NSMutableArray *nativeActions = [NSMutableArray arrayWithCapacity:actions.count];
    for (SPKIGAlertAction *action in actions) {
        // With Cancel, since Instagram's sheet has none before iOS 26.
        id nativeAction = ((id (*)(id, SEL, id, id, long long, id, id, id))objc_msgSend)([actionClass alloc], actionSelector, action.title, nil, SPKIGNativeActionSheetStyle(action.style), ^{
            SPKIGCallActionHandler(action);
        },
                                                                                         nil, action.title);
        if (!nativeAction) {
            SPKIGPresentUIKitAlert(presenter, title, message, actions, UIAlertControllerStyleActionSheet);
            return NO;
        }
        [nativeActions addObject:nativeAction];
    }

    id sheet = nil;
    SEL titledSheetSelector = NSSelectorFromString(@"initWithHeader:primaryText:secondaryText:actions:layoutSpec:impressionTag:");
    if ((title.length > 0 || message.length > 0) && [sheetClass instancesRespondToSelector:titledSheetSelector]) {
        NSAttributedString *primaryText = title.length > 0 ? [[NSAttributedString alloc] initWithString:title] : nil;
        NSAttributedString *secondaryText = message.length > 0 ? [[NSAttributedString alloc] initWithString:message] : nil;
        sheet = ((id (*)(id, SEL, id, id, id, id, id, id))objc_msgSend)([sheetClass alloc],
                                                                        titledSheetSelector,
                                                                        nil,
                                                                        primaryText,
                                                                        secondaryText,
                                                                        nativeActions,
                                                                        nil,
                                                                        nil);
    } else {
        sheet = ((id (*)(id, SEL, id))objc_msgSend)([sheetClass alloc], sheetSelector, nativeActions);
    }
    if (![sheet respondsToSelector:@selector(show)]) {
        SPKIGPresentUIKitAlert(presenter, title, message, actions, UIAlertControllerStyleActionSheet);
        return NO;
    }

    ((void (*)(id, SEL))objc_msgSend)(sheet, @selector(show));
    return YES;
}

+ (BOOL)presentTextInputAlertFromViewController:(UIViewController *)presenter
                                          title:(NSString *)title
                                        message:(NSString *)message
                                    placeholder:(NSString *)placeholder
                                    initialText:(NSString *)initialText
                                autocapitalized:(BOOL)autocapitalized
                                   confirmTitle:(NSString *)confirmTitle
                                    cancelTitle:(NSString *)cancelTitle
                                   confirmStyle:(SPKIGAlertActionStyle)confirmStyle
                                   confirmBlock:(SPKIGAlertTextHandler)confirmBlock
                                    cancelBlock:(SPKIGAlertActionHandler)cancelBlock {
    __block UITextField *textField = nil;
    UIView *inputView = SPKIGCreateInputView(placeholder, initialText, autocapitalized, &textField);

    Class actionClass = NSClassFromString(@"IGCustomAlertAction");
    Class alertClass = NSClassFromString(@"IGDSAlertDialogView");
    Class styleClass = NSClassFromString(@"IGDSAlertDialogStyle");
    SEL actionSelector = @selector(actionWithTitle:style:handler:);
    SEL alertSelector = NSSelectorFromString(@"initWithStyle:titleText:descriptionText:actions:showHorizontalButtons:");

    if (!inputView || !textField || !actionClass || !alertClass || ![actionClass respondsToSelector:actionSelector] || ![alertClass instancesRespondToSelector:alertSelector]) {
        SPKIGPresentUIKitTextInputAlert(presenter, title, message, placeholder, initialText, autocapitalized, confirmTitle, cancelTitle, confirmStyle, confirmBlock, cancelBlock);
        return NO;
    }

    SPKIGInstallAlertHooksIfNeeded(alertClass);

    id cancelAction = ((id (*)(id, SEL, id, long long, id))objc_msgSend)(actionClass,
                                                                         actionSelector,
                                                                         cancelTitle,
                                                                         SPKIGNativeAlertActionStyle(SPKIGAlertActionStyleCancel, NO),
                                                                         ^{
                                                                             if (cancelBlock)
                                                                                 cancelBlock();
                                                                         });
    id confirmAction = ((id (*)(id, SEL, id, long long, id))objc_msgSend)(actionClass,
                                                                          actionSelector,
                                                                          confirmTitle,
                                                                          SPKIGNativeAlertActionStyle(confirmStyle, YES),
                                                                          ^{
                                                                              if (confirmBlock)
                                                                                  confirmBlock(textField.text);
                                                                          });
    if (!cancelAction || !confirmAction) {
        SPKIGPresentUIKitTextInputAlert(presenter, title, message, placeholder, initialText, autocapitalized, confirmTitle, cancelTitle, confirmStyle, confirmBlock, cancelBlock);
        return NO;
    }

    id style = styleClass ? [[styleClass alloc] init] : nil;
    NSString *descriptionText = SPKIGDescriptionTextForInputAlert(message);
    id alertView = ((id (*)(id, SEL, id, id, id, id, BOOL))objc_msgSend)([alertClass alloc],
                                                                         alertSelector,
                                                                         style,
                                                                         title,
                                                                         descriptionText,
                                                                         @[ confirmAction, cancelAction ],
                                                                         NO);
    if (![alertView respondsToSelector:@selector(show)]) {
        SPKIGPresentUIKitTextInputAlert(presenter, title, message, placeholder, initialText, autocapitalized, confirmTitle, cancelTitle, confirmStyle, confirmBlock, cancelBlock);
        return NO;
    }

    objc_setAssociatedObject(alertView, kSPKIGAlertInputViewKey, inputView, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(alertView, kSPKIGAlertInputFieldKey, textField, OBJC_ASSOCIATION_ASSIGN);
    objc_setAssociatedObject(alertView, kSPKIGAlertInputHasMessageKey, @(message.length > 0), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(alertView, kSPKIGAlertKeyboardAvoiderKey, [[SPKIGAlertKeyboardAvoider alloc] initWithAlertView:alertView], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    ((void (*)(id, SEL))objc_msgSend)(alertView, @selector(show));
    dispatch_async(dispatch_get_main_queue(), ^{
        [textField becomeFirstResponder];
    });
    return YES;
}

@end
