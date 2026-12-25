#import "SPKNotificationPillView.h"
#import "../../AssetUtils.h"
#import "../../InstagramHeaders.h"
#import "SPKNotificationCenter.h"
#import <CoreText/CoreText.h>
#import <math.h>
#import <objc/message.h>
#import <objc/runtime.h>

FOUNDATION_EXPORT void SPKLog(NSString *category, NSString *format, ...) NS_FORMAT_FUNCTION(2, 3);

@interface SPKUtils : NSObject
+ (NSString *)getStringPref:(NSString *)key;
@end

// Instagram's number for a message with an icon.
static unsigned long long const kSPKToastLocalImageSubtype = 5;
static CGFloat const kSPKToastMaxWidth = 420.0;
// The margins of Instagram's own messages.
static CGFloat const kSPKToastSideMargin = 8.0;
static CGFloat const kSPKToastPadding = 16.0;
static CGFloat const kSPKToastLocalImageVerticalPadding = 15.0;
static CGFloat const kSPKToastMinHeight = 52.0;
static CGFloat const kSPKToastPictureSide = 36.0;
static CGFloat const kSPKToastPictureCorner = 8.0;
static CGFloat const kSPKToastRingWidth = 2.5;

#pragma mark - Instagram's view

static id SPKToastIvar(id object, const char *name) {
    if (!object)
        return nil;
    Ivar ivar = class_getInstanceVariable(object_getClass(object), name);
    return ivar ? object_getIvar(object, ivar) : nil;
}

static UIView *SPKToastSubview(UIView *toastView, const char *name) {
    id view = SPKToastIvar(toastView, name);
    return [view isKindOfClass:UIView.class] ? view : nil;
}

// Dark or light, like Instagram.
static UIUserInterfaceStyle SPKToastAppInterfaceStyle(UIWindow *excluding) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class])
            continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window != excluding && window.isKeyWindow)
                return window.traitCollection.userInterfaceStyle;
        }
    }
    return UIUserInterfaceStyleUnspecified;
}

static NSArray<UIView *> *SPKToastContentViews(UIView *toastView) {
    NSMutableArray<UIView *> *views = [NSMutableArray array];
    for (NSString *name in @[ @"_localThumbnailImageView", @"_titleView", @"_subtitleView" ]) {
        UIView *view = SPKToastSubview(toastView, name.UTF8String);
        if (view.superview && !view.hidden && !CGRectIsEmpty(view.frame))
            [views addObject:view];
    }
    return views;
}

// The button can be either one.
static UIView *SPKToastButton(UIView *toastView) {
    for (NSString *name in @[ @"_rightButton", @"_rightStyledTextButton" ]) {
        UIView *button = SPKToastSubview(toastView, name.UTF8String);
        if (button.superview && !button.hidden && button.alpha > 0.01 && !CGRectIsEmpty(button.bounds))
            return button;
    }
    return nil;
}

// Where the text stops: at the button or at the margin.
static CGFloat SPKToastTextLimit(UIView *toastView) {
    CGFloat limit = CGRectGetWidth(toastView.bounds) - kSPKToastPadding;
    UIView *button = SPKToastButton(toastView);
    return button ? MIN(limit, CGRectGetMinX([button convertRect:button.bounds toView:toastView]) - 12.0) : limit;
}

static void SPKToastLayoutSubviews(UIView *self, SEL _cmd) {
    struct objc_super superInfo = {self, class_getSuperclass(object_getClass(self))};
    ((void (*)(struct objc_super *, SEL))objc_msgSendSuper)(&superInfo, _cmd);

    NSArray<UIView *> *views = SPKToastContentViews(self);
    UIView *icon = SPKToastSubview(self, "_localThumbnailImageView");
    if (views.count == 0 || ![views containsObject:icon])
        return;

    // In the view of the message.
    CGFloat dx = kSPKToastPadding - [icon.superview convertPoint:icon.frame.origin toView:self].x;
    CGFloat minY = CGFLOAT_MAX, maxY = -CGFLOAT_MAX;
    for (UIView *view in views) {
        CGRect frame = [view.superview convertRect:view.frame toView:self];
        minY = MIN(minY, CGRectGetMinY(frame));
        maxY = MAX(maxY, CGRectGetMaxY(frame));
    }
    CGFloat dy = (CGRectGetHeight(self.bounds) - (maxY - minY)) / 2.0 - minY;

    // Only a text that is too long becomes shorter.
    CGFloat textLimit = SPKToastTextLimit(self);
    for (UIView *view in views) {
        CGRect frame = view.frame;
        frame.origin.x += dx;
        frame.origin.y += dy;
        if (view != icon) {
            CGFloat overflow = CGRectGetMaxX([view.superview convertRect:frame toView:self]) - textLimit;
            if (overflow > 0.0)
                frame.size.width = MAX(0.0, frame.size.width - overflow);
        }
        view.frame = frame;
    }
}

static CGSize SPKToastSizeThatFits(UIView *self, SEL _cmd, CGSize fits) {
    struct objc_super superInfo = {self, class_getSuperclass(object_getClass(self))};
    CGSize size = ((CGSize(*)(struct objc_super *, SEL, CGSize))objc_msgSendSuper)(&superInfo, _cmd, fits);
    if (size.height >= 1.0)
        size.height += 2.0 * (kSPKToastPadding - kSPKToastLocalImageVerticalPadding);
    return size;
}

static Class SPKToastViewClass(void) {
    static Class subclass;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        Class base = NSClassFromString(@"IGActionableConfirmationToastView");
        if (!base || !NSClassFromString(@"IGActionableConfirmationToastViewModel") ||
            ![base instancesRespondToSelector:@selector(configureWithViewModel:)])
            return;
        subclass = objc_allocateClassPair(base, "SPKInstagramToastView", 0);
        if (!subclass) {
            subclass = NSClassFromString(@"SPKInstagramToastView") ?: base;
            return;
        }
        class_addMethod(subclass, @selector(layoutSubviews), (IMP)SPKToastLayoutSubviews, "v@:");
        class_addMethod(subclass, @selector(sizeThatFits:), (IMP)SPKToastSizeThatFits,
                        method_getTypeEncoding(class_getInstanceMethod(base, @selector(sizeThatFits:))));
        objc_registerClassPair(subclass);
    });
    return subclass;
}

#pragma mark - Plain view

// Used only when Instagram's view is missing, so no message is ever lost.
@interface SPKPlainToastView : UIVisualEffectView
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *textLabel;
@property (nonatomic, strong) UILabel *buttonLabel;
@end

@implementation SPKPlainToastView

- (instancetype)init {
    if ((self = [super initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial]])) {
        _iconView = [UIImageView new];
        _iconView.tintColor = UIColor.labelColor;
        _textLabel = [UILabel new];
        _textLabel.numberOfLines = 3;
        _buttonLabel = [UILabel new];
        _buttonLabel.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold];
        for (UIView *view in @[ _iconView, _buttonLabel ]) {
            [view setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
            [view setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        }
        UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[ _iconView, _textLabel, _buttonLabel ]];
        stack.translatesAutoresizingMaskIntoConstraints = NO;
        stack.alignment = UIStackViewAlignmentCenter;
        stack.spacing = 12.0;
        [self.contentView addSubview:stack];
        [NSLayoutConstraint activateConstraints:@[
            [stack.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:kSPKToastPadding],
            [stack.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-kSPKToastPadding],
            [stack.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:kSPKToastPadding],
            [stack.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-kSPKToastPadding]
        ]];
        self.layer.cornerRadius = kSPKToastMinHeight / 2.0;
        self.clipsToBounds = YES;
    }
    return self;
}

- (void)showTitle:(NSString *)title subtitle:(NSString *)subtitle icon:(UIImage *)icon button:(NSString *)button {
    NSMutableAttributedString *text = [[NSMutableAttributedString alloc]
        initWithString:title
            attributes:@{NSFontAttributeName : [UIFont systemFontOfSize:15.0 weight:UIFontWeightMedium], NSForegroundColorAttributeName : UIColor.labelColor}];
    if (subtitle.length > 0)
        [text appendAttributedString:[[NSAttributedString alloc]
                                         initWithString:[@"\n" stringByAppendingString:subtitle]
                                             attributes:@{NSFontAttributeName : [UIFont systemFontOfSize:13.0], NSForegroundColorAttributeName : UIColor.secondaryLabelColor}]];
    self.textLabel.attributedText = text;
    self.iconView.image = icon;
    self.buttonLabel.text = button;
    self.buttonLabel.hidden = button.length == 0;
}

- (CGSize)sizeThatFits:(CGSize)size {
    return [self.contentView systemLayoutSizeFittingSize:CGSizeMake(size.width, 0.0)
                           withHorizontalFittingPriority:UILayoutPriorityRequired
                                 verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
}

@end

static BOOL SPKToastTextHasDigits(NSString *text) {
    return text.length > 0 && [text rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet].location != NSNotFound;
}

// The widest number, so the size stays the same.
static NSString *SPKToastStableLayoutText(NSString *text) {
    static NSRegularExpression *digits;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        digits = [NSRegularExpression regularExpressionWithPattern:@"\\d" options:0 error:NULL];
    });
    return [digits stringByReplacingMatchesInString:text options:0 range:NSMakeRange(0, text.length) withTemplate:@"0"];
}

#pragma mark - Banner

@interface SPKNotificationPillView () <UIGestureRecognizerDelegate>
@property (nonatomic, copy) NSString *titleText;
@property (nonatomic, copy) NSString *subtitleText;
@property (nonatomic, strong) UIImage *icon;
@property (nonatomic, strong) UIImage *picture;
@property (nonatomic, assign) BOOL roundPicture;
@property (nonatomic, copy) NSString *actionTitle;
@property (nonatomic, copy) void (^actionHandler)(void);

@property (nonatomic, readwrite) BOOL running;
@property (nonatomic, readwrite) BOOL isDismissing;
@property (nonatomic, assign) BOOL indeterminate;
@property (nonatomic, assign) BOOL showsPercentage;
@property (nonatomic, assign) float currentProgress;

@property (nonatomic, strong) UIView *toastView;
@property (nonatomic, strong) NSLayoutConstraint *widthConstraint;
@property (nonatomic, strong) NSLayoutConstraint *heightConstraint;
@property (nonatomic, copy) NSString *shownContent;
@property (nonatomic, copy) NSString *shownTitle;
@property (nonatomic, assign) BOOL showsSubtitle;
@property (nonatomic, strong) UIView *ring;
@property (nonatomic, strong) CAShapeLayer *ringTrack;
@property (nonatomic, strong) CAShapeLayer *ringFill;
@property (nonatomic, strong) UILabel *liveSubtitleLabel;
@property (nonatomic, copy) NSString *liveSubtitleText;
@property (nonatomic, assign) BOOL liveSubtitleNeedsStyle;
@property (nonatomic, assign) CGSize liveSubtitleStyledSize;
@property (nonatomic, assign) CGPoint panOriginCenter;
@end

@implementation SPKNotificationPillView

+ (instancetype)progressPill {
    SPKNotificationPillView *pill = [self new];
    [pill updateProgressTitle:nil subtitle:nil];
    return pill;
}

+ (instancetype)messagePillWithTitle:(NSString *)title subtitle:(NSString *)subtitle icon:(UIImage *)icon {
    SPKNotificationPillView *pill = [self new];
    [pill showMessageWithTitle:title subtitle:subtitle icon:icon];
    return pill;
}

- (instancetype)init {
    if (!(self = [super initWithFrame:CGRectZero]))
        return nil;
    _cancellable = YES;
    self.translatesAutoresizingMaskIntoConstraints = NO;
    _widthConstraint = [self.widthAnchor constraintEqualToConstant:kSPKToastMinHeight];
    _heightConstraint = [self.heightAnchor constraintEqualToConstant:kSPKToastMinHeight];
    [NSLayoutConstraint activateConstraints:@[ _widthConstraint, _heightConstraint ]];
    [self installToastView];

    // A circle in place of the icon.
    _ring = [UIView new];
    _ring.userInteractionEnabled = NO;
    _ring.hidden = YES;
    _ringTrack = [CAShapeLayer layer];
    _ringFill = [CAShapeLayer layer];
    for (CAShapeLayer *layer in @[ _ringTrack, _ringFill ]) {
        layer.fillColor = UIColor.clearColor.CGColor;
        layer.lineWidth = kSPKToastRingWidth;
        layer.lineCap = kCALineCapRound;
        [_ring.layer addSublayer:layer];
    }
    _ringFill.strokeEnd = 0.0;

    [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)]];
    // A swipe closes it.
    [self addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panned:)]];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self layoutRing];
    [self layoutLiveSubtitle];
}

#pragma mark - Content

- (BOOL)hasButton {
    return [self buttonTitle].length > 0;
}

- (NSString *)buttonTitle {
    if (self.running)
        return self.cancellable ? @"Cancel" : nil;
    return self.actionHandler ? self.actionTitle : nil;
}

// Each new message starts without the picture and the button of the previous one.
- (void)replaceTitle:(NSString *)title subtitle:(NSString *)subtitle icon:(UIImage *)icon {
    self.titleText = title;
    self.subtitleText = subtitle;
    self.icon = icon;
    self.picture = nil;
    self.actionTitle = nil;
    self.actionHandler = nil;
    self.onTap = nil;
    self.indeterminate = NO;
    self.showsPercentage = NO;
}

- (void)showMessageWithTitle:(NSString *)title subtitle:(NSString *)subtitle icon:(UIImage *)icon {
    [self replaceTitle:title.length > 0 ? title : @"Done" subtitle:subtitle icon:icon ?: SPKNotificationIconNamed(@"info")];
    [self updateContent];
}

- (void)setActionTitle:(NSString *)title handler:(void (^)(void))handler {
    self.actionTitle = title;
    self.actionHandler = handler;
    [self updateContent];
}

- (void)setPicture:(UIImage *)picture round:(BOOL)round {
    self.picture = picture;
    self.roundPicture = round;
    [self updateContent];
}

- (void)setCancellable:(BOOL)cancellable {
    if (_cancellable == cancellable)
        return;
    _cancellable = cancellable;
    [self updateContent];
}

#pragma mark - Progress

// The work goes on, or starts again after a result.
- (void)resumeProgress {
    if (self.running)
        return;
    [self replaceTitle:@"Downloading..." subtitle:nil icon:nil];
    self.showsPercentage = YES;
    self.running = YES;
    if (self.onReturnedToProgress)
        self.onReturnedToProgress();
}

- (NSString *)percentageText {
    if ([[SPKUtils getStringPref:kSPKNotificationProgressSubtitleStyleKey] isEqualToString:@"off"])
        return nil;
    return [NSString stringWithFormat:@"%ld%%", lroundf(self.currentProgress * 100.0f)];
}

- (void)setProgress:(float)progress animated:(BOOL)animated {
    [self resumeProgress];
    if (self.indeterminate)
        [self setProgressIndeterminate:NO];
    if (isfinite(progress))
        self.currentProgress = fminf(1.0f, fmaxf(0.0f, progress));
    if (self.showsPercentage)
        self.subtitleText = [self percentageText];
    [self updateContent];

    [CATransaction begin];
    [CATransaction setDisableActions:!animated];
    [CATransaction setAnimationDuration:0.3];
    [CATransaction setAnimationTimingFunction:[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut]];
    self.ringFill.strokeEnd = self.currentProgress;
    [CATransaction commit];
}

- (void)updateProgressTitle:(NSString *)title subtitle:(NSString *)subtitle {
    [self resumeProgress];
    self.indeterminate = NO;
    self.titleText = title.length > 0 ? title : @"Downloading...";
    self.showsPercentage = subtitle.length == 0;
    self.subtitleText = self.showsPercentage ? [self percentageText] : subtitle;
    [self updateContent];
}

// Turns when there is no percentage to show.
- (void)setProgressIndeterminate:(BOOL)indeterminate {
    [self resumeProgress];
    self.indeterminate = indeterminate;
    self.showsPercentage = !indeterminate;
    self.subtitleText = indeterminate ? nil : [self percentageText];
    [self updateContent];
}

- (void)endWithTone:(SPKNotificationTone)tone title:(NSString *)title subtitle:(NSString *)subtitle icon:(UIImage *)icon {
    [self replaceTitle:title subtitle:subtitle icon:icon];
    self.running = NO;
    self.onCancel = nil;
    self.onTapWhenProgress = nil;
    [self updateContent];
    if (self.onTonePresented)
        self.onTonePresented(tone);
}

- (void)showSuccessWithTitle:(NSString *)title subtitle:(NSString *)subtitle icon:(UIImage *)icon {
    [self endWithTone:SPKNotificationToneSuccess
                title:title.length > 0 ? title : @"Download complete"
             subtitle:subtitle
                 icon:icon ?: SPKNotificationIconNamed(@"circle_check")];
}

- (void)showErrorWithTitle:(NSString *)title subtitle:(NSString *)subtitle {
    [self endWithTone:SPKNotificationToneError
                title:title.length > 0 ? title : @"Could not download"
             subtitle:subtitle
                 icon:SPKNotificationIconNamed(@"error")];
}

- (void)showInfoWithTitle:(NSString *)title subtitle:(NSString *)subtitle icon:(UIImage *)icon {
    [self endWithTone:SPKNotificationToneInfo
                title:title.length > 0 ? title : @"Info"
             subtitle:subtitle
                 icon:icon ?: SPKNotificationIconNamed(@"info")];
}

#pragma mark - Instagram's view

- (void)installToastView {
    UIView *toastView = [SPKToastViewClass() ? [SPKToastViewClass() alloc] : [SPKPlainToastView alloc] init];
    // The banner itself receives the touches.
    toastView.userInteractionEnabled = NO;
    toastView.translatesAutoresizingMaskIntoConstraints = NO;
    [self insertSubview:toastView atIndex:0];
    [NSLayoutConstraint activateConstraints:@[
        [toastView.topAnchor constraintEqualToAnchor:self.topAnchor],
        [toastView.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [toastView.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [toastView.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
    ]];
    [self.toastView removeFromSuperview];
    self.toastView = toastView;
    self.shownContent = nil;
    self.shownTitle = nil;
    self.showsSubtitle = NO;
}

- (CGFloat)imageSide {
    return self.picture && !self.running ? kSPKToastPictureSide : kSPKNotificationIconSize;
}

// Drawn at its exact size, or it would be too small. An empty one keeps the place of the circle.
- (UIImage *)currentImage {
    CGFloat side = [self imageSide];
    UIImage *picture = self.running ? nil : self.picture;
    UIImage *source = self.running ? nil : picture ?: self.icon;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side)];
    UIImage *image = [renderer imageWithActions:^(__unused UIGraphicsImageRendererContext *context) {
        if (source.size.width < 1.0 || source.size.height < 1.0)
            return;
        CGFloat scaleX = side / source.size.width, scaleY = side / source.size.height;
        CGFloat scale = picture ? MAX(scaleX, scaleY) : MIN(scaleX, scaleY);
        CGSize drawn = CGSizeMake(source.size.width * scale, source.size.height * scale);
        if (picture)
            [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0.0, 0.0, side, side)
                                        cornerRadius:self.roundPicture ? side / 2.0 : kSPKToastPictureCorner] addClip];
        [source drawInRect:CGRectMake((side - drawn.width) / 2.0, (side - drawn.height) / 2.0, drawn.width, drawn.height)];
    }];
    return [image imageWithRenderingMode:picture ? UIImageRenderingModeAlwaysOriginal : UIImageRenderingModeAlwaysTemplate];
}

- (UIColor *)titleColor {
    UIView *toastView = self.toastView;
    UIColor *titleColor = nil;
    id titleView = SPKToastSubview(toastView, "_titleView");
    @try {
        NSAttributedString *text = [[titleView valueForKey:@"styledString"] valueForKey:@"attributedString"];
        if ([text isKindOfClass:NSAttributedString.class] && text.length > 0) {
            id color = [text attribute:NSForegroundColorAttributeName atIndex:0 effectiveRange:NULL];
            if ([color isKindOfClass:UIColor.class])
                titleColor = color;
        }
    } @catch (__unused NSException *exception) {
    }
    return titleColor ?: [UIColor.labelColor resolvedColorWithTraitCollection:toastView.traitCollection];
}

static BOOL sSPKToastInvertsAppearance = NO;
static BOOL sSPKToastAppearanceSettled = NO;

static UIUserInterfaceStyle SPKToastStyleForAppStyle(UIUserInterfaceStyle appStyle) {
    if (!sSPKToastInvertsAppearance)
        return appStyle;
    return appStyle == UIUserInterfaceStyleDark ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark;
}

// Light text in dark mode, dark text in light mode.
- (BOOL)contrastsWrongWayForAppStyle:(UIUserInterfaceStyle)appStyle {
    UIView *titleView = SPKToastSubview(self.toastView, "_titleView");
    if (!titleView)
        return NO;
    UIColor *color = [[self titleColor] resolvedColorWithTraitCollection:titleView.traitCollection];
    CGFloat red = 0.0, green = 0.0, blue = 0.0, alpha = 0.0;
    if (![color getRed:&red green:&green blue:&blue alpha:&alpha]) {
        CGFloat white = 0.0;
        if (![color getWhite:&white alpha:&alpha])
            return NO;
        red = green = blue = white;
    }
    BOOL lightText = (0.299 * red + 0.587 * green + 0.114 * blue) > 0.5;
    return lightText != (appStyle == UIUserInterfaceStyleDark);
}

- (void)updateContent {
    if (self.isDismissing || self.titleText.length == 0)
        return;
    UIUserInterfaceStyle appStyle = SPKToastAppInterfaceStyle(self.window);
    if (appStyle == UIUserInterfaceStyleUnspecified)
        appStyle = UIScreen.mainScreen.traitCollection.userInterfaceStyle;
    UIUserInterfaceStyle style = SPKToastStyleForAppStyle(appStyle);
    if (self.overrideUserInterfaceStyle != style)
        self.overrideUserInterfaceStyle = style;

    // The numbers change often, so they are written over a fixed text. Nothing moves.
    NSString *subtitle = self.subtitleText.length > 0 ? self.subtitleText : nil;
    self.liveSubtitleText = nil;
    if (self.running && SPKToastTextHasDigits(subtitle) && SPKToastSubview(self.toastView, "_subtitleView")) {
        self.liveSubtitleText = subtitle;
        subtitle = SPKToastStableLayoutText(subtitle);
    }

    NSString *content = [NSString stringWithFormat:@"%@\n%@\n%@\n%p\n%p\n%d\n%ld", self.titleText, subtitle, [self buttonTitle],
                                                   self.icon, self.picture, self.running, (long)style];
    if (![content isEqualToString:self.shownContent]) {
        // The old view would keep its second line.
        if (self.showsSubtitle && !subtitle)
            [self installToastView];
        self.shownContent = content;
        [self fillToastViewWithSubtitle:subtitle];
        // Some messages have the wrong mode, so the first one is checked.
        if (!sSPKToastAppearanceSettled) {
            sSPKToastAppearanceSettled = YES;
            if ([self contrastsWrongWayForAppStyle:appStyle]) {
                sSPKToastInvertsAppearance = YES;
                self.overrideUserInterfaceStyle = SPKToastStyleForAppStyle(appStyle);
                [self fillToastViewWithSubtitle:subtitle];
                if ([self contrastsWrongWayForAppStyle:appStyle]) {
                    sSPKToastInvertsAppearance = NO;
                    self.overrideUserInterfaceStyle = SPKToastStyleForAppStyle(appStyle);
                    [self fillToastViewWithSubtitle:subtitle];
                }
            }
        }
    }
    [self layoutLiveSubtitle];
    [self layoutRing];
}

- (void)fillToastViewWithSubtitle:(NSString *)subtitle {
    UIView *toastView = self.toastView;
    UIImage *image = [self currentImage];
    NSString *buttonTitle = [self buttonTitle];
    BOOL titleChanged = self.shownTitle && ![self.shownTitle isEqualToString:self.titleText];
    self.shownTitle = self.titleText;
    self.showsSubtitle = subtitle.length > 0;
    self.liveSubtitleNeedsStyle = YES;

    if ([toastView isKindOfClass:SPKPlainToastView.class]) {
        [(SPKPlainToastView *)toastView showTitle:self.titleText subtitle:subtitle icon:image button:buttonTitle];
    } else {
        id model = [NSClassFromString(@"IGActionableConfirmationToastViewModel") new];
        @try {
            [model setValue:@(kSPKToastLocalImageSubtype) forKey:@"subtype"];
            [model setValue:@"spk.notification" forKey:@"localImage_identifier"];
            [model setValue:image forKey:@"localImage_localImage"];
            [model setValue:@([self imageSide]) forKey:@"localImage_imageWidth"];
            [model setValue:@YES forKey:@"localImage_shouldLayoutImageInMiddleVertically"];
            [model setValue:self.titleText forKey:@"localImage_annotatedTitleText"];
            [model setValue:subtitle forKey:@"localImage_annotatedSubtitleText"];
            if (buttonTitle) {
                id button = [NSClassFromString(@"IGActionableConfirmationToastViewRightButtonContent") new];
                [button setValue:buttonTitle forKey:@"textButton_rightButtonText"];
                [model setValue:button forKey:@"localImage_rightButtonContent"];
            }
        } @catch (NSException *exception) {
            SPKLog(@"Notifications", @"Could not fill the banner: %@", exception.reason);
        }
        void (^configure)(void) = ^{
            [(IGActionableConfirmationToastView *)toastView configureWithViewModel:model];
            SPKToastSubview(toastView, "_localThumbnailImageView").tintColor = [self titleColor];
        };
        // Only the title fades: the glass cannot.
        UIView *titleView = SPKToastSubview(toastView, "_titleView");
        if (titleChanged && titleView && self.superview)
            [UIView transitionWithView:titleView
                              duration:0.25
                               options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowAnimatedContent
                            animations:configure
                            completion:nil];
        else
            configure();
    }
    [self resizeToFitToastView];
}

- (void)resizeToFitToastView {
    CGFloat maxWidth = MIN(kSPKToastMaxWidth, CGRectGetWidth(UIScreen.mainScreen.bounds) - 2.0 * kSPKToastSideMargin);
    CGSize size = [self.toastView sizeThatFits:CGSizeMake(maxWidth, CGFLOAT_MAX)];
    CGFloat width = size.width >= 1.0 ? MIN(size.width, maxWidth) : maxWidth;
    CGFloat height = MAX(size.height, self.picture && !self.running ? kSPKToastMinHeight : 0.0);
    if (height < 1.0)
        height = kSPKToastMinHeight;
    if (fabs(self.widthConstraint.constant - width) < 0.5 && fabs(self.heightConstraint.constant - height) < 0.5)
        return;
    self.widthConstraint.constant = width;
    self.heightConstraint.constant = height;
    if (!self.superview)
        return;
    [UIView animateWithDuration:kSPKNotificationMotionDuration
                          delay:0.0
         usingSpringWithDamping:kSPKNotificationMotionDamping
          initialSpringVelocity:0.0
                        options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
                         [self.superview layoutIfNeeded];
                     }
                     completion:nil];
}

// Writes the numbers in place of the fixed text.
- (void)layoutLiveSubtitle {
    UIView *toastView = self.toastView;
    UIView *subtitleView = SPKToastSubview(toastView, "_subtitleView");
    NSString *text = self.liveSubtitleText;
    UILabel *label = self.liveSubtitleLabel;

    if (text.length == 0 || !subtitleView || subtitleView.hidden || CGRectIsEmpty(subtitleView.bounds)) {
        label.hidden = YES;
        subtitleView.alpha = 1.0;
        return;
    }

    if (!label) {
        label = [[UILabel alloc] init];
        label.userInteractionEnabled = NO;
        label.numberOfLines = 1;
        label.textAlignment = NSTextAlignmentNatural;
        label.lineBreakMode = NSLineBreakByTruncatingTail;
        self.liveSubtitleLabel = label;
    }
    if (label.superview != toastView)
        [toastView addSubview:label];
    // Only the text changes.
    if (!label.hidden && label.superview == toastView && !self.liveSubtitleNeedsStyle &&
        CGSizeEqualToSize(toastView.bounds.size, self.liveSubtitleStyledSize)) {
        if (![label.text isEqualToString:text])
            label.text = text;
        return;
    }
    self.liveSubtitleNeedsStyle = NO;
    self.liveSubtitleStyledSize = toastView.bounds.size;

    // Known after the layout.
    [toastView layoutIfNeeded];

    UIFont *font = nil;
    UIColor *color = nil;
    @try {
        NSAttributedString *styled = [[subtitleView valueForKey:@"styledString"] valueForKey:@"attributedString"];
        if ([styled isKindOfClass:NSAttributedString.class] && styled.length > 0) {
            NSDictionary *attributes = [styled attributesAtIndex:0 effectiveRange:NULL];
            font = [attributes[NSFontAttributeName] isKindOfClass:UIFont.class] ? attributes[NSFontAttributeName] : nil;
            color = [attributes[NSForegroundColorAttributeName] isKindOfClass:UIColor.class] ? attributes[NSForegroundColorAttributeName] : nil;
        }
    } @catch (__unused NSException *exception) {
    }
    font = font ?: [UIFont systemFontOfSize:13.0];
    UIFontDescriptor *descriptor = [font.fontDescriptor fontDescriptorByAddingAttributes:@{
        UIFontDescriptorFeatureSettingsAttribute : @[ @{
            UIFontFeatureTypeIdentifierKey : @(kNumberSpacingType),
            UIFontFeatureSelectorIdentifierKey : @(kMonospacedNumbersSelector),
        } ],
    }];
    label.font = [UIFont fontWithDescriptor:descriptor size:font.pointSize];
    label.textColor = color ?: UIColor.secondaryLabelColor;
    label.text = text;
    label.hidden = NO;
    subtitleView.alpha = 0.0;

    // Up to the button.
    CGRect frame = [subtitleView convertRect:subtitleView.bounds toView:toastView];
    frame.size.width = MAX(CGRectGetWidth(frame), SPKToastTextLimit(toastView) - CGRectGetMinX(frame));
    label.frame = frame;
    [toastView bringSubviewToFront:label];
}

- (void)layoutRing {
    UIView *toastView = self.toastView;
    UIView *slot = SPKToastSubview(toastView, "_localThumbnailImageView");
    if (!slot || !self.running) {
        self.ring.hidden = YES;
        [self.ring.layer removeAnimationForKey:@"spk_spin"];
        return;
    }
    if (self.ring.superview != toastView)
        [toastView addSubview:self.ring];
    [toastView layoutIfNeeded];
    CGFloat side = kSPKNotificationIconSize;
    self.ring.hidden = NO;
    self.ring.bounds = CGRectMake(0.0, 0.0, side, side);
    self.ring.center = [slot convertPoint:CGPointMake(CGRectGetMidX(slot.bounds), CGRectGetMidY(slot.bounds)) toView:toastView];
    [toastView bringSubviewToFront:self.ring];

    CGPathRef path = [UIBezierPath bezierPathWithArcCenter:CGPointMake(side / 2.0, side / 2.0)
                                                    radius:(side - kSPKToastRingWidth) / 2.0
                                                startAngle:-M_PI_2
                                                  endAngle:1.5 * M_PI
                                                 clockwise:YES]
                         .CGPath;
    UIColor *color = [self titleColor];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (CAShapeLayer *layer in @[ self.ringTrack, self.ringFill ]) {
        layer.frame = self.ring.bounds;
        layer.path = path;
    }
    self.ringTrack.strokeColor = [color colorWithAlphaComponent:0.22].CGColor;
    self.ringFill.strokeColor = color.CGColor;
    // A part of a circle that turns.
    if (self.indeterminate)
        self.ringFill.strokeEnd = 0.28;
    [CATransaction commit];

    if (!self.indeterminate) {
        [self.ring.layer removeAnimationForKey:@"spk_spin"];
    } else if (![self.ring.layer animationForKey:@"spk_spin"]) {
        CABasicAnimation *spin = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
        spin.toValue = @(2.0 * M_PI);
        spin.duration = 0.9;
        spin.repeatCount = HUGE_VALF;
        [self.ring.layer addAnimation:spin forKey:@"spk_spin"];
    }
}

#pragma mark - Touches

- (BOOL)buttonContainsTap:(UITapGestureRecognizer *)tap {
    UIView *button = [self.toastView isKindOfClass:SPKPlainToastView.class] ? ((SPKPlainToastView *)self.toastView).buttonLabel
                                                                           : SPKToastButton(self.toastView);
    return self.hasButton && button && CGRectContainsPoint(CGRectInset(button.bounds, -12.0, -16.0), [tap locationInView:button]);
}

- (void)tapped:(UITapGestureRecognizer *)tap {
    BOOL onButton = [self buttonContainsTap:tap];
    if (self.running) {
        void (^action)(void) = onButton ? self.onCancel : self.onTapWhenProgress;
        if (action)
            action();
        else if (onButton)
            [self dismiss];
        return;
    }
    void (^action)(void) = onButton ? self.actionHandler : self.onTap ?: self.actionHandler;
    [self dismissThen:action];
}

- (void)panned:(UIPanGestureRecognizer *)pan {
    BOOL atBottom = SPKNotificationShowsAtBottom();
    // How far it goes towards the edge it came from.
    CGFloat travel = [pan translationInView:self.superview].y * (atBottom ? 1.0 : -1.0);
    CGFloat speed = [pan velocityInView:self.superview].y * (atBottom ? 1.0 : -1.0);
    if (pan.state == UIGestureRecognizerStateBegan) {
        self.panOriginCenter = self.center;
    } else if (pan.state == UIGestureRecognizerStateChanged) {
        CGFloat shift = travel > 0.0 ? travel : travel * 0.25;
        self.center = CGPointMake(self.panOriginCenter.x, self.panOriginCenter.y + (atBottom ? shift : -shift));
    } else if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled) {
        if (travel > CGRectGetHeight(self.bounds) / 2.0 || speed > 300.0) {
            [self dismiss];
            return;
        }
        [UIView animateWithDuration:kSPKNotificationMotionDuration
                              delay:0.0
             usingSpringWithDamping:kSPKNotificationMotionDamping
              initialSpringVelocity:0.0
                            options:UIViewAnimationOptionAllowUserInteraction
                         animations:^{
                             self.center = self.panOriginCenter;
                         }
                         completion:nil];
    }
}

#pragma mark - Motion

- (CGFloat)contentHeight {
    return self.heightConstraint.constant;
}

- (CGFloat)hiddenOffset {
    CGFloat distance = self.contentHeight + self.edgeInset;
    return SPKNotificationShowsAtBottom() ? distance : -distance;
}

// It fades when it cannot go out of the screen.
- (CGFloat)hiddenAlpha {
    return self.edgeInset < 0.0 ? 0.0 : 1.0;
}

- (void)animatePulse {
    [UIView animateWithDuration:0.12
        delay:0.0
        options:UIViewAnimationOptionAllowUserInteraction
        animations:^{
            self.transform = CGAffineTransformMakeScale(1.04, 1.04);
        }
        completion:^(__unused BOOL finished) {
            [UIView animateWithDuration:0.18
                                  delay:0.0
                                options:UIViewAnimationOptionAllowUserInteraction
                             animations:^{
                                 self.transform = CGAffineTransformIdentity;
                             }
                             completion:nil];
        }];
}

- (void)dismiss {
    [self dismissThen:nil];
}

// Slides back out, then runs `next`.
- (void)dismissThen:(void (^)(void))next {
    if (!self.superview || self.isDismissing)
        return;
    self.isDismissing = YES;
    self.userInteractionEnabled = NO;
    self.onCancel = nil;
    self.actionHandler = nil;
    self.onTap = nil;
    self.positionConstraint.constant = self.hiddenOffset;
    [UIView animateWithDuration:kSPKNotificationMotionDuration
        animations:^{
            self.alpha = self.hiddenAlpha;
            [self.superview layoutIfNeeded];
        }
        completion:^(__unused BOOL finished) {
            [self removeFromSuperview];
            if (self.onDidDismiss)
                self.onDidDismiss();
            if (next)
                next();
        }];
}

@end
