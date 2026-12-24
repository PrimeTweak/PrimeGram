#import "../../Utils.h"

#import <objc/message.h>
#import <objc/runtime.h>

// A sideways swipe closes the comments. It is given to Instagram's sheet as if it were a
// downward drag, so the sheet follows the finger.

// When the sheet is fully open, the swipe closes it completely instead of stopping halfway.

static char kSPKSwipeCloseCommentsInstalledKey;
static char kSPKSwipeCloseCommentsControllerKey;
static char kSPKSwipeCloseCommentsSignKey;
static char kSPKSwipeCloseCommentsConsumedKey;
static char kSPKSwipeCloseCommentsActiveKey;

static NSString *const kSPKSwipeCloseCommentsDirectionKey = @"general_comments_swipe_close_direction";
static NSString *const kSPKSwipeCloseCommentsDirectionLeft = @"left";
static NSString *const kSPKSwipeCloseCommentsDirectionRight = @"right";
static NSString *const kSPKSwipeCloseCommentsDirectionBoth = @"both";
static NSString *const kSPKSwipeCloseCommentsFullyKey = @"general_comments_swipe_close_fully";

typedef NS_OPTIONS(NSUInteger, SPKSwipeCloseCommentsDirection) {
    SPKSwipeCloseCommentsDirectionLeft = 1 << 0,
    SPKSwipeCloseCommentsDirectionRight = 1 << 1,
};

// Instagram's numbers for the directions of a drag.
static unsigned long long const kSPKDirectionalPanLeft = 1;
static unsigned long long const kSPKDirectionalPanRight = 2;
static unsigned long long const kSPKDirectionalPanDown = 8;

static SPKSwipeCloseCommentsDirection SPKSwipeCloseCommentsDirectionFromPref(void) {
    NSString *value = [SPKUtils getStringPref:kSPKSwipeCloseCommentsDirectionKey];
    if ([value isEqualToString:kSPKSwipeCloseCommentsDirectionLeft]) {
        return SPKSwipeCloseCommentsDirectionLeft;
    }
    if ([value isEqualToString:kSPKSwipeCloseCommentsDirectionRight]) {
        return SPKSwipeCloseCommentsDirectionRight;
    }
    if ([value isEqualToString:kSPKSwipeCloseCommentsDirectionBoth]) {
        return SPKSwipeCloseCommentsDirectionLeft | SPKSwipeCloseCommentsDirectionRight;
    }
    return SPKSwipeCloseCommentsDirectionLeft | SPKSwipeCloseCommentsDirectionRight;
}

#pragma mark - Sheet detection

static BOOL SPKCommentsSwipeStringLooksCommentRelated(NSString *value) {
    // An empty title would match every sheet.
    return value.length > 0 && [value rangeOfString:@"comment" options:NSCaseInsensitiveSearch].location != NSNotFound;
}

static BOOL SPKCommentsSwipeStringLooksShareRelated(NSString *value) {
    if (value.length == 0)
        return NO;
    // "Shared" is in many class names and does not mean sharing.
    value = [value stringByReplacingOccurrencesOfString:@"shared" withString:@"" options:NSCaseInsensitiveSearch range:NSMakeRange(0, value.length)];
    NSArray<NSString *> *patterns = @[
        @"share",
        @"IGExternalShare",
        @"ShareSheet",
        @"Copy link",
        @"WhatsApp",
        @"Add to story"
    ];
    for (NSString *pattern in patterns) {
        if ([value rangeOfString:pattern options:NSCaseInsensitiveSearch].location != NSNotFound) {
            return YES;
        }
    }
    return NO;
}

static BOOL SPKCommentsSwipeViewTreeMatches(UIView *view, BOOL (*matcher)(NSString *), NSUInteger depth, NSUInteger *visitedCount, NSString **reason) {
    if (!view || depth > 8 || *visitedCount > 180) {
        return NO;
    }
    *visitedCount += 1;

    NSString *className = NSStringFromClass([view class]);
    if (matcher(className)) {
        if (reason)
            *reason = [NSString stringWithFormat:@"view class %@", className];
        return YES;
    }

    NSString *identifier = view.accessibilityIdentifier;
    if (matcher(identifier)) {
        if (reason)
            *reason = [NSString stringWithFormat:@"view accessibilityIdentifier %@", identifier];
        return YES;
    }

    NSString *label = view.accessibilityLabel;
    if (matcher(label)) {
        if (reason)
            *reason = [NSString stringWithFormat:@"view accessibilityLabel %@", label];
        return YES;
    }

    UIResponder *responder = view.nextResponder;
    if (responder && matcher(NSStringFromClass([responder class]))) {
        if (reason)
            *reason = [NSString stringWithFormat:@"nextResponder %@", NSStringFromClass([responder class])];
        return YES;
    }

    for (UIView *subview in view.subviews) {
        if (SPKCommentsSwipeViewTreeMatches(subview, matcher, depth + 1, visitedCount, reason)) {
            return YES;
        }
    }

    return NO;
}

static BOOL SPKCommentsSwipeControllerTreeMatches(UIViewController *controller, BOOL (*matcher)(NSString *), NSUInteger depth, NSString **reason) {
    if (!controller || depth > 5) {
        return NO;
    }

    NSString *className = NSStringFromClass([controller class]);
    if (matcher(className)) {
        if (reason)
            *reason = [NSString stringWithFormat:@"controller class %@", className];
        return YES;
    }

    NSString *title = controller.title;
    if (matcher(title)) {
        if (reason)
            *reason = [NSString stringWithFormat:@"controller title %@", title];
        return YES;
    }

    for (UIViewController *child in controller.childViewControllers) {
        if (SPKCommentsSwipeControllerTreeMatches(child, matcher, depth + 1, reason)) {
            return YES;
        }
    }

    UIViewController *presented = controller.presentedViewController;
    if (presented && presented != controller) {
        if (SPKCommentsSwipeControllerTreeMatches(presented, matcher, depth + 1, reason)) {
            return YES;
        }
    }

    return NO;
}

#pragma mark - Swipe gesture class

static Class SPKCommentsSwipeDirectionalPanClass(void) {
    return SPKResolveIGClass(@"IGGestureKit.IGDirectionalPanGestureRecognizer");
}

// Only once the swipe has started: before that, Instagram needs the real movement.
static BOOL SPKCommentsSwipeIsActive(UIPanGestureRecognizer *pan) {
    return [objc_getAssociatedObject(pan, &kSPKSwipeCloseCommentsActiveKey) boolValue];
}

static void SPKCommentsSwipeSetActive(UIPanGestureRecognizer *pan, BOOL active) {
    objc_setAssociatedObject(pan, &kSPKSwipeCloseCommentsActiveKey, active ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static CGFloat SPKCommentsSwipeSign(UIPanGestureRecognizer *pan) {
    NSNumber *sign = objc_getAssociatedObject(pan, &kSPKSwipeCloseCommentsSignKey);
    return sign ? sign.doubleValue : 1.0;
}

// The real sideways movement.
static CGPoint SPKCommentsSwipeRawTranslation(UIPanGestureRecognizer *pan, UIView *view) {
    struct objc_super sup = {pan, SPKCommentsSwipeDirectionalPanClass()};
    return ((CGPoint(*)(struct objc_super *, SEL, UIView *))objc_msgSendSuper)(&sup, @selector(translationInView:), view);
}

// How far the sheet has already moved during this swipe.
static CGFloat SPKCommentsSwipeConsumed(UIPanGestureRecognizer *pan) {
    return [objc_getAssociatedObject(pan, &kSPKSwipeCloseCommentsConsumedKey) doubleValue];
}

static void SPKCommentsSwipeSetConsumed(UIPanGestureRecognizer *pan, CGFloat consumed) {
    objc_setAssociatedObject(pan, &kSPKSwipeCloseCommentsConsumedKey, @(consumed), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// The movement to add now. Going back past the start must not open the sheet further.
static CGFloat SPKCommentsSwipeClampedDelta(UIPanGestureRecognizer *pan, UIView *view) {
    CGFloat delta = SPKCommentsSwipeSign(pan) * SPKCommentsSwipeRawTranslation(pan, view).x;
    return MAX(delta, -SPKCommentsSwipeConsumed(pan));
}

static CGPoint SPKCommentsSwipeTranslationInView(UIPanGestureRecognizer *pan, SEL _cmd, UIView *view) {
    if (!SPKCommentsSwipeIsActive(pan))
        return SPKCommentsSwipeRawTranslation(pan, view);
    return CGPointMake(0.0, SPKCommentsSwipeClampedDelta(pan, view));
}

static CGPoint SPKCommentsSwipeVelocityInView(UIPanGestureRecognizer *pan, SEL _cmd, UIView *view) {
    struct objc_super sup = {pan, SPKCommentsSwipeDirectionalPanClass()};
    CGPoint raw = ((CGPoint(*)(struct objc_super *, SEL, UIView *))objc_msgSendSuper)(&sup, _cmd, view);
    if (!SPKCommentsSwipeIsActive(pan))
        return raw;
    CGFloat velocity = SPKCommentsSwipeSign(pan) * raw.x;
    // A quick move back would open the sheet.
    if (velocity < 0.0 && SPKCommentsSwipeConsumed(pan) + SPKCommentsSwipeClampedDelta(pan, view) <= 0.5) {
        velocity = 0.0;
    }
    return CGPointMake(0.0, velocity);
}

// The sheet resets the movement after using it, so it is noted first.
static void SPKCommentsSwipeSetTranslation(UIPanGestureRecognizer *pan, SEL _cmd, CGPoint translation, UIView *view) {
    if (!SPKCommentsSwipeIsActive(pan)) {
        struct objc_super sup = {pan, SPKCommentsSwipeDirectionalPanClass()};
        ((void (*)(struct objc_super *, SEL, CGPoint, UIView *))objc_msgSendSuper)(&sup, _cmd, translation, view);
        return;
    }
    CGFloat consumed = SPKCommentsSwipeConsumed(pan) + SPKCommentsSwipeClampedDelta(pan, view) - translation.y;
    SPKCommentsSwipeSetConsumed(pan, MAX(consumed, 0.0));

    struct objc_super sup = {pan, SPKCommentsSwipeDirectionalPanClass()};
    CGPoint mapped = CGPointMake(SPKCommentsSwipeSign(pan) * translation.y, 0.0);
    ((void (*)(struct objc_super *, SEL, CGPoint, UIView *))objc_msgSendSuper)(&sup, _cmd, mapped, view);
}

// The sheet expects a downward drag.
static unsigned long long SPKCommentsSwipeActivatedDirection(UIPanGestureRecognizer *pan, SEL _cmd) {
    Class superclass = SPKCommentsSwipeDirectionalPanClass();
    if (class_respondsToSelector(superclass, _cmd)) {
        struct objc_super sup = {pan, superclass};
        unsigned long long real = ((unsigned long long (*)(struct objc_super *, SEL))objc_msgSendSuper)(&sup, _cmd);
        if (!SPKCommentsSwipeIsActive(pan))
            return real;
        return real ? kSPKDirectionalPanDown : 0;
    }
    UIGestureRecognizerState state = pan.state;
    BOOL dragging = state == UIGestureRecognizerStateBegan || state == UIGestureRecognizerStateChanged;
    return (SPKCommentsSwipeIsActive(pan) && dragging) ? kSPKDirectionalPanDown : 0;
}

static Class SPKCommentsSwipePanClass(void) {
    static Class cls;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        Class superclass = SPKCommentsSwipeDirectionalPanClass();
        if (!superclass) {
            return;
        }
        Class subclass = objc_allocateClassPair(superclass, "SPKCommentsSwipePanGestureRecognizer", 0);
        if (!subclass) {
            cls = NSClassFromString(@"SPKCommentsSwipePanGestureRecognizer");
            return;
        }
        class_addMethod(subclass, @selector(translationInView:), (IMP)SPKCommentsSwipeTranslationInView, "{CGPoint=dd}@:@");
        class_addMethod(subclass, @selector(velocityInView:), (IMP)SPKCommentsSwipeVelocityInView, "{CGPoint=dd}@:@");
        class_addMethod(subclass, @selector(setTranslation:inView:), (IMP)SPKCommentsSwipeSetTranslation, "v@:{CGPoint=dd}@");
        class_addMethod(subclass, @selector(activatedDirection), (IMP)SPKCommentsSwipeActivatedDirection, "Q@:");
        objc_registerClassPair(subclass);
        cls = subclass;
    });
    return cls;
}

static void SPKCommentsSwipeSetActivationDirections(UIPanGestureRecognizer *pan, unsigned long long directions) {
    SEL setter = NSSelectorFromString(@"setPermissableActivationDirections:");
    if ([pan respondsToSelector:setter])
        ((void (*)(id, SEL, unsigned long long))objc_msgSend)(pan, setter, directions);
}

#pragma mark - Touch filtering

static BOOL SPKCommentsSwipeViewIsInsideCommentCell(UIView *view, UIView *stopView) {
    for (UIView *current = view; current && current != stopView; current = current.superview) {
        if ([current isKindOfClass:[UICollectionViewCell class]] || [current isKindOfClass:[UITableViewCell class]]) {
            return SPKCommentsSwipeStringLooksCommentRelated(NSStringFromClass([current class]));
        }
    }
    return NO;
}

// Views that need the sideways swipe for themselves.
static BOOL SPKCommentsSwipeViewKeepsTouch(UIView *view) {
    if ([view isKindOfClass:[UITextField class]] || [view isKindOfClass:[UISlider class]] || [view isKindOfClass:[UISwitch class]] ||
        [view isKindOfClass:[UIStepper class]] || [view isKindOfClass:[UISegmentedControl class]] || [view isKindOfClass:[UIDatePicker class]]) {
        return YES;
    }
    return [view isKindOfClass:[UITextView class]] && ((UITextView *)view).isEditable;
}

#pragma mark - Sheet state

// The positions of the sheet.
static unsigned long long const kSPKCommentsSheetStatePartial = 1;
static unsigned long long const kSPKCommentsSheetStateExpanded = 2;
static unsigned long long const kSPKCommentsSheetStateUnknown = NSUIntegerMax;

static unsigned long long SPKCommentsSheetTargetState(UIViewController *sheet) {
    if ([sheet respondsToSelector:@selector(targetSheetState)]) {
        return ((IGDSDefaultPartialModalSheetViewController *)sheet).targetSheetState;
    }
    Ivar ivar = class_getInstanceVariable(object_getClass(sheet), "_targetSheetState");
    return ivar ? *(unsigned long long *)((uint8_t *)(__bridge void *)sheet + ivar_getOffset(ivar)) : kSPKCommentsSheetStateUnknown;
}

// Instagram's switch to skip the halfway position.
static _Bool *SPKCommentsSheetSkipPartialFlag(UIViewController *sheet) {
    Ivar ivar = sheet ? class_getInstanceVariable(object_getClass(sheet), "_skipPartialStateOnPan") : NULL;
    return ivar ? (_Bool *)((uint8_t *)(__bridge void *)sheet + ivar_getOffset(ivar)) : NULL;
}

#pragma mark - Controller

@interface SPKSwipeCloseCommentsController : NSObject <UIGestureRecognizerDelegate>
@property (nonatomic, weak) UIViewController *sheet;
@property (nonatomic, strong) UIPanGestureRecognizer *swappedOutPan;
// YES when the swipe starts on a fully open sheet and "Close fully" is on.
@property (nonatomic) BOOL closingFully;
@property (nonatomic) BOOL savedSkipPartial;
@end

@implementation SPKSwipeCloseCommentsController

- (Ivar)verticalPanIvar {
    UIViewController *sheet = self.sheet;
    return sheet ? class_getInstanceVariable(object_getClass(sheet), "_verticalPanGesture") : NULL;
}

// The swipe takes the place of the sheet's own drag, then gives it back.
- (void)swapInPan:(UIPanGestureRecognizer *)pan {
    Ivar ivar = [self verticalPanIvar];
    if (!ivar || self.swappedOutPan)
        return;
    UIPanGestureRecognizer *original = object_getIvar(self.sheet, ivar);
    if (!original || original == pan)
        return;
    self.swappedOutPan = original;
    object_setIvar(self.sheet, ivar, pan);
}

- (void)restoreOriginalPan {
    UIPanGestureRecognizer *original = self.swappedOutPan;
    if (!original)
        return;
    Ivar ivar = [self verticalPanIvar];
    if (ivar)
        object_setIvar(self.sheet, ivar, original);
    self.swappedOutPan = nil;
}

- (void)handlePan:(UIPanGestureRecognizer *)pan {
    IGDSDefaultPartialModalSheetViewController *sheet = (IGDSDefaultPartialModalSheetViewController *)self.sheet;
    if (!sheet) {
        [self restoreOriginalPan];
        SPKCommentsSwipeSetActive(pan, NO);
        return;
    }

    UIGestureRecognizerState state = pan.state;
    if (state == UIGestureRecognizerStateBegan) {
        [self swapInPan:pan];
        [self beginClosingFullyIfNeeded];
    }

    [sheet _didPan:pan];

    if (state == UIGestureRecognizerStateEnded || state == UIGestureRecognizerStateCancelled || state == UIGestureRecognizerStateFailed) {
        [self restoreOriginalPan];
        SPKCommentsSwipeSetActive(pan, NO);
        [self finishClosingFullyAfterRelease:state == UIGestureRecognizerStateEnded];
    }
}

- (void)beginClosingFullyIfNeeded {
    UIViewController *sheet = self.sheet;
    self.closingFully = NO;
    if (![SPKUtils getBoolPref:kSPKSwipeCloseCommentsFullyKey] || SPKCommentsSheetTargetState(sheet) != kSPKCommentsSheetStateExpanded) {
        return;
    }
    self.closingFully = YES;
    _Bool *skipPartial = SPKCommentsSheetSkipPartialFlag(sheet);
    if (skipPartial) {
        self.savedSkipPartial = *skipPartial;
        *skipPartial = true;
    }
}

// The sheet settles a moment later. If it stopped halfway, it is closed here.
- (void)finishClosingFullyAfterRelease:(BOOL)released {
    if (!self.closingFully)
        return;
    self.closingFully = NO;

    __weak SPKSwipeCloseCommentsController *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        SPKSwipeCloseCommentsController *strongSelf = weakSelf;
        UIViewController *sheet = strongSelf.sheet;
        if (!strongSelf || !sheet)
            return;
        _Bool *skipPartial = SPKCommentsSheetSkipPartialFlag(sheet);
        if (skipPartial) {
            *skipPartial = strongSelf.savedSkipPartial;
        }
        if (released && SPKCommentsSheetTargetState(sheet) == kSPKCommentsSheetStatePartial && sheet.presentingViewController &&
            !sheet.isBeingDismissed) {
            [sheet dismissViewControllerAnimated:YES completion:nil];
        }
    });
}

// The swipe can start over the buttons of a comment, since taps still work. Sliders and text
// fields keep their touches.
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch {
    UIView *hostView = gestureRecognizer.view;
    for (UIView *view = touch.view; view; view = view.superview) {
        if (SPKCommentsSwipeViewKeepsTouch(view)) {
            return NO;
        }
        if ([view isKindOfClass:[UIControl class]] && !SPKCommentsSwipeViewIsInsideCommentCell(view, hostView)) {
            return NO;
        }
    }
    return YES;
}

// The swipe comes before the comments' own swipe, but after lists such as emoji and GIFs.
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer {
    UIView *hostView = gestureRecognizer.view;
    UIView *otherView = otherGestureRecognizer.view;
    if (![otherGestureRecognizer isKindOfClass:[UIPanGestureRecognizer class]] || !otherView || otherView == hostView ||
        ![otherView isDescendantOfView:hostView]) {
        return NO;
    }
    if ([otherView isKindOfClass:[UIScrollView class]] && otherGestureRecognizer == ((UIScrollView *)otherView).panGestureRecognizer) {
        return SPKCommentsSwipeViewIsInsideCommentCell(otherView, hostView);
    }
    return YES;
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    if (![gestureRecognizer isKindOfClass:[UIPanGestureRecognizer class]] || ![SPKUtils getBoolPref:@"general_comments_swipe_close"]) {
        return NO;
    }

    IGDSDefaultPartialModalSheetViewController *sheet = (IGDSDefaultPartialModalSheetViewController *)self.sheet;
    if (!sheet || self.swappedOutPan) {
        return NO;
    }
    if (([sheet respondsToSelector:@selector(disablePanToClose)] && sheet.disablePanToClose) ||
        ([sheet respondsToSelector:@selector(disableVerticalPan)] && sheet.disableVerticalPan)) {
        return NO;
    }

    // Instagram already checks that the drag is sideways; this checks the chosen direction.
    UIPanGestureRecognizer *pan = (UIPanGestureRecognizer *)gestureRecognizer;
    CGFloat dx = SPKCommentsSwipeRawTranslation(pan, pan.view).x;
    if (dx == 0.0) {
        struct objc_super sup = {pan, SPKCommentsSwipeDirectionalPanClass()};
        dx = ((CGPoint(*)(struct objc_super *, SEL, UIView *))objc_msgSendSuper)(&sup, @selector(velocityInView:), pan.view).x;
    }
    if (dx == 0.0) {
        return NO;
    }

    SPKSwipeCloseCommentsDirection allowed = SPKSwipeCloseCommentsDirectionFromPref();
    BOOL leftward = dx < 0.0;
    BOOL directionAllowed = leftward ? (allowed & SPKSwipeCloseCommentsDirectionLeft) != 0 : (allowed & SPKSwipeCloseCommentsDirectionRight) != 0;
    if (!directionAllowed) {
        return NO;
    }

    objc_setAssociatedObject(pan, &kSPKSwipeCloseCommentsSignKey, @(leftward ? -1.0 : 1.0), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    SPKCommentsSwipeSetConsumed(pan, 0.0);
    SPKCommentsSwipeSetActive(pan, YES);
    return YES;
}

@end

#pragma mark - Install

static void SPKInstallSwipeCloseCommentsGesture(UIViewController *controller) {
    if (![SPKUtils getBoolPref:@"general_comments_swipe_close"]) {
        return;
    }
    if (![controller respondsToSelector:@selector(_didPan:)]) {
        return;
    }

    Ivar verticalPanIvar = class_getInstanceVariable(object_getClass(controller), "_verticalPanGesture");
    UIPanGestureRecognizer *verticalPan = verticalPanIvar ? object_getIvar(controller, verticalPanIvar) : nil;
    UIView *hostView = verticalPan.view;
    if (!hostView) {
        return; // tried again later
    }

    if ([objc_getAssociatedObject(hostView, &kSPKSwipeCloseCommentsInstalledKey) boolValue]) {
        return;
    }

    // The page says what it is. Its views are only searched when it does not.
    NSString *reason = nil;
    if (SPKCommentsSwipeControllerTreeMatches(controller, SPKCommentsSwipeStringLooksShareRelated, 0, &reason)) {
        return;
    }
    if (!SPKCommentsSwipeControllerTreeMatches(controller, SPKCommentsSwipeStringLooksCommentRelated, 0, &reason)) {
        NSUInteger visitedCount = 0;
        if (SPKCommentsSwipeViewTreeMatches(hostView, SPKCommentsSwipeStringLooksShareRelated, 0, &visitedCount, &reason)) {
            return;
        }
        visitedCount = 0;
        if (!SPKCommentsSwipeViewTreeMatches(hostView, SPKCommentsSwipeStringLooksCommentRelated, 0, &visitedCount, &reason)) {
            return;
        }
    }

    Class panClass = SPKCommentsSwipePanClass();
    if (!panClass) {
        return;
    }

    SPKSwipeCloseCommentsController *swipeController = [[SPKSwipeCloseCommentsController alloc] init];
    swipeController.sheet = controller;

    UIPanGestureRecognizer *pan = [[panClass alloc] initWithTarget:swipeController action:@selector(handlePan:)];
    SPKCommentsSwipeSetActivationDirections(pan, kSPKDirectionalPanLeft | kSPKDirectionalPanRight);
    pan.maximumNumberOfTouches = 1;
    pan.delegate = swipeController;
    [hostView addGestureRecognizer:pan];

    // The view keeps this object alive.
    objc_setAssociatedObject(hostView, &kSPKSwipeCloseCommentsControllerKey, swipeController, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(hostView, &kSPKSwipeCloseCommentsInstalledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

}

%group SPKSwipeCloseCommentsHooks

%hook IGDSDefaultPartialModalSheetViewController

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    SPKInstallSwipeCloseCommentsGesture((UIViewController *)self);

    __weak UIViewController *weakController = (UIViewController *)self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIViewController *controller = weakController;
        if (controller) {
            SPKInstallSwipeCloseCommentsGesture(controller);
        }
    });
}

%end

%end

extern "C" void SPKInstallSwipeCloseCommentsHooksIfEnabled(void) {
    if (![SPKUtils getBoolPref:@"general_comments_swipe_close"])
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKSwipeCloseCommentsHooks);
    });
}
