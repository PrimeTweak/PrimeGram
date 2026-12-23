#import "SPKSettingsPicture.h"

#import "../AssetUtils.h"
#import "../Utils.h"
#import "SPKSettingsViewController.h"

static CGFloat const kSPKPictureTop = 6.0;
static CGFloat const kSPKPictureSide = 16.0;
static CGFloat const kSPKPictureRadius = 24.0;
static CGFloat const kSPKPictureCaptionHeight = 44.0;
static CGFloat const kSPKPictureFaded = 0.26;
static CGFloat const kSPKPictureFadedBlock = 0.20;  // a block also carries the crossed-out eye
static CGFloat const kSPKPictureWideElement = 170.0;  // wider ones move less
static NSTimeInterval const kSPKPictureHoldDuration = 0.43;
static NSTimeInterval const kSPKPictureMessageDuration = 2.6;

#pragma mark - Drawing helpers

static void SPKPictureFill(UIView *host, UIView *content) {
    content.translatesAutoresizingMaskIntoConstraints = NO;
    [host addSubview:content];
    [NSLayoutConstraint activateConstraints:@[
        [content.leadingAnchor constraintEqualToAnchor:host.leadingAnchor],
        [content.trailingAnchor constraintEqualToAnchor:host.trailingAnchor],
        [content.topAnchor constraintEqualToAnchor:host.topAnchor],
        [content.bottomAnchor constraintEqualToAnchor:host.bottomAnchor],
    ]];
}

UIView *SPKPictureShape(CGFloat width, CGFloat height, CGFloat radius) {
    UIView *shape = [UIView new];
    shape.translatesAutoresizingMaskIntoConstraints = NO;
    shape.backgroundColor = [SPKUtils SPKColor_InstagramSecondaryBackground];
    shape.layer.cornerRadius = radius;
    shape.layer.cornerCurve = kCACornerCurveContinuous;
    [shape.widthAnchor constraintEqualToConstant:width].active = YES;
    [shape.heightAnchor constraintEqualToConstant:height].active = YES;
    return shape;
}

UIImageView *SPKPictureIcon(NSString *iconName, CGFloat side) {
    UIImage *image = [SPKAssetUtils instagramIconNamed:iconName pointSize:side renderingMode:UIImageRenderingModeAlwaysTemplate];
    UIImageView *icon = [[UIImageView alloc] initWithImage:image];
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    icon.contentMode = UIViewContentModeScaleAspectFit;
    icon.tintColor = [SPKUtils SPKColor_InstagramPrimaryText];
    [icon.widthAnchor constraintEqualToConstant:side].active = YES;
    [icon.heightAnchor constraintEqualToConstant:side].active = YES;
    return icon;
}

UILabel *SPKPictureLabel(NSString *text, UIFont *font, UIColor *color) {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = font;
    label.textColor = color;
    [label setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    return label;
}

UIStackView *SPKPictureRow(NSArray<UIView *> *views, CGFloat spacing) {
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:views];
    row.alignment = UIStackViewAlignmentCenter;
    row.spacing = spacing;
    return row;
}

UIView *SPKPictureSpacer(void) {
    return [UIView new];
}

#pragma mark - Part

@interface SPKPicturePart ()
- (void)refresh;
@end

@implementation SPKPicturePart {
    UIView *_content;
    UIImageView *_mark;
}

- (instancetype)initWithContent:(UIView *)content row:(SPKSetting *)row marked:(BOOL)marked {
    if ((self = [super initWithFrame:CGRectZero])) {
        _row = row;
        _content = content;
        SPKPictureFill(self, content);
        if (marked) {
            _mark = SPKPictureIcon(@"eye_off", 24.0);
            [self addSubview:_mark];
            [_mark.centerXAnchor constraintEqualToAnchor:self.centerXAnchor].active = YES;
            [_mark.centerYAnchor constraintEqualToAnchor:self.centerYAnchor].active = YES;
        }
    }
    return self;
}

- (void)refresh {
    BOOL shown = SPKSettingsSwitchRowIsOn(self.row);
    _content.alpha = shown ? 1.0 : (_mark ? kSPKPictureFadedBlock : kSPKPictureFaded);
    _mark.alpha = shown ? 0.0 : 0.6;
}

@end

#pragma mark - Element

@interface SPKPictureElement ()
@property (nonatomic, copy, readonly) NSArray<SPKPicturePart *> *parts;
@property (nonatomic, copy, nullable) void (^toggleHandler)(void);
@end

static void SPKPictureCollect(UIView *view, Class kind, NSMutableArray *found) {
    for (UIView *subview in view.subviews) {
        if ([subview isKindOfClass:kind])
            [found addObject:subview];
        SPKPictureCollect(subview, kind, found);
    }
}

@implementation SPKPictureElement

- (instancetype)initWithName:(NSString *)name content:(UIView *)content rows:(NSArray<SPKSetting *> *)rows {
    if ((self = [super initWithFrame:CGRectZero])) {
        _rows = [rows copy];
        SPKPictureFill(self, content);
        NSMutableArray<SPKPicturePart *> *parts = [NSMutableArray array];
        SPKPictureCollect(self, [SPKPicturePart class], parts);
        _parts = [parts copy];

        self.isAccessibilityElement = YES;
        self.accessibilityLabel = name;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        if (_parts.count > 0) {
            self.accessibilityCustomActions = @[ [[UIAccessibilityCustomAction alloc] initWithName:@"Hide or show"
                                                                                           target:self
                                                                                         selector:@selector(toggleForAccessibility)] ];
        }
    }
    return self;
}

- (BOOL)toggleForAccessibility {
    if (self.toggleHandler)
        self.toggleHandler();
    return YES;
}

- (BOOL)isWide {
    return CGRectGetWidth(self.bounds) > kSPKPictureWideElement;
}

// A little room around small elements, so a finger does not have to be exact.
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    CGRect area = [self isWide] ? self.bounds : CGRectInset(self.bounds, -6.0, -8.0);
    return CGRectContainsPoint(area, point);
}

// The part under the finger, or the first one: every element that can hide does so
// wherever it is held.
- (SPKPicturePart *)partAtPoint:(CGPoint)point {
    for (SPKPicturePart *part in self.parts) {
        if (CGRectContainsPoint(CGRectInset([part convertRect:part.bounds toView:self], -3.0, -8.0), point))
            return part;
    }
    return self.parts.firstObject;
}

#pragma mark Press feedback

- (void)setPressed:(BOOL)pressed {
    CGFloat scale = [self isWide] ? 0.97 : 0.86;
    [UIView animateWithDuration:pressed ? 0.3 : 0.4
                          delay:0.0
         usingSpringWithDamping:pressed ? 1.0 : 0.6
          initialSpringVelocity:0.0
                        options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
                         self.transform = pressed ? CGAffineTransformMakeScale(scale, scale) : CGAffineTransformIdentity;
                     }
                     completion:nil];
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [self setPressed:YES];
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [self setPressed:NO];
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [self setPressed:NO];
}

@end

#pragma mark - Picture

@implementation SPKSettingsPictureView {
    CGFloat _canvasHeight;
    UILabel *_caption;
    NSUInteger _messageCount;
    BOOL _hasAppeared;
}

- (instancetype)initWithCanvasHeight:(CGFloat)canvasHeight {
    if ((self = [super initWithFrame:CGRectZero])) {
        _canvasHeight = canvasHeight;
        self.backgroundColor = [SPKUtils SPKColor_InstagramBackground];

        // A nominal width until the first layout, so what fills it never starts at zero.
        _canvas = [[UIView alloc] initWithFrame:CGRectMake(kSPKPictureSide, kSPKPictureTop, 360.0, canvasHeight)];
        _canvas.backgroundColor = [SPKUtils SPKColor_InstagramBackground];
        _canvas.clipsToBounds = YES;
        _canvas.layer.cornerRadius = kSPKPictureRadius;
        _canvas.layer.cornerCurve = kCACornerCurveContinuous;
        _canvas.layer.borderWidth = 1.0;
        [self addSubview:_canvas];
        [_canvas addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(shapeTapped:)]];

        _caption = [UILabel new];
        _caption.textAlignment = NSTextAlignmentCenter;
        _caption.adjustsFontSizeToFitWidth = YES;
        _caption.minimumScaleFactor = 0.8;
        [self addSubview:_caption];
        [self showInstructions];

        UIButton *info = SPKSettingsHelpButton(NO);
        [info addTarget:self action:@selector(infoTapped) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:info];
        UIView *band = SPKSettingsGroupBandView();
        band.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:band];
        [NSLayoutConstraint activateConstraints:@[
            [info.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-6.0],
            [info.centerYAnchor constraintEqualToAnchor:self.topAnchor constant:kSPKPictureTop + canvasHeight + kSPKPictureCaptionHeight / 2.0],
            [band.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [band.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [band.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [band.heightAnchor constraintEqualToConstant:SPKSettingsGroupBandHeight()],
        ]];
        [self applyBorderColor];
    }
    return self;
}

- (CGFloat)preferredHeight {
    return kSPKPictureTop + _canvasHeight + kSPKPictureCaptionHeight + SPKSettingsGroupBandHeight();
}

- (void)finishBuilding {
    NSMutableArray<SPKPictureElement *> *elements = [NSMutableArray array];
    SPKPictureCollect(self.canvas, [SPKPictureElement class], elements);
    _elements = [elements copy];
    __weak typeof(self) weakSelf = self;
    for (SPKPictureElement *element in elements) {
        [element addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(elementTapped:)]];
        UILongPressGestureRecognizer *hold = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(elementHeld:)];
        hold.minimumPressDuration = kSPKPictureHoldDuration;
        [element addGestureRecognizer:hold];
        __weak SPKPictureElement *weakElement = element;
        element.toggleHandler = ^{
            [weakSelf holdElement:weakElement part:weakElement.parts.firstObject];
        };
    }
    [self refreshAnimated:NO];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.bounds);
    self.canvas.frame = CGRectMake(kSPKPictureSide, kSPKPictureTop, MAX(0.0, width - 2.0 * kSPKPictureSide), _canvasHeight);
    // The ⓘ keeps its room on both sides, so the text stays centered.
    _caption.frame = CGRectMake(50.0, kSPKPictureTop + _canvasHeight, MAX(0.0, width - 100.0), kSPKPictureCaptionHeight);
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self applyBorderColor];
}

// A layer color does not follow the appearance on its own.
- (void)applyBorderColor {
    self.canvas.layer.borderColor = [[SPKUtils SPKColor_InstagramSeparator] resolvedColorWithTraitCollection:self.traitCollection].CGColor;
}

- (void)refreshAnimated:(BOOL)animated {
    void (^apply)(void) = ^{
        for (SPKPictureElement *element in self.elements) {
            for (SPKPicturePart *part in element.parts)
                [part refresh];
        }
    };
    if (animated)
        [UIView animateWithDuration:0.3 animations:apply];
    else
        apply();
}

#pragma mark Line under the picture

- (void)setCaptionParts:(NSArray<NSString *> *)parts {
    NSMutableAttributedString *text = [NSMutableAttributedString new];
    [parts enumerateObjectsUsingBlock:^(NSString *part, NSUInteger index, __unused BOOL *stop) {
        BOOL strong = index % 2 == 0;
        [text appendAttributedString:[[NSAttributedString alloc]
                                         initWithString:part
                                             attributes:@{
                                                 NSFontAttributeName : [UIFont systemFontOfSize:14.0 weight:strong ? UIFontWeightSemibold : UIFontWeightRegular],
                                                 NSForegroundColorAttributeName : strong ? [SPKUtils SPKColor_InstagramPrimaryText] : [SPKUtils SPKColor_InstagramSecondaryText]
                                             }]];
    }];
    _caption.attributedText = text;
}

- (void)showInstructions {
    [self setCaptionParts:@[ @"Tap", @" for options · ", @"Hold", @" to hide or show" ]];
}

- (void)showChangeOf:(NSString *)name outcome:(NSString *)outcome {
    [self setCaptionParts:@[ name, [@" " stringByAppendingString:outcome] ]];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, _caption.attributedText.string);
    NSUInteger message = ++_messageCount;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kSPKPictureMessageDuration * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf endMessage:message];
    });
}

// Only the latest message gives way to the instructions.
- (void)endMessage:(NSUInteger)message {
    if (message == _messageCount)
        [self showInstructions];
}

#pragma mark Touches

- (void)elementTapped:(UITapGestureRecognizer *)tap {
    [self.delegate picture:self didTapElement:(SPKPictureElement *)tap.view];
}

- (void)elementHeld:(UILongPressGestureRecognizer *)hold {
    if (hold.state != UIGestureRecognizerStateBegan)
        return;
    SPKPictureElement *element = (SPKPictureElement *)hold.view;
    [self holdElement:element part:[element partAtPoint:[hold locationInView:element]]];
}

- (void)holdElement:(SPKPictureElement *)element part:(SPKPicturePart *)part {
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    [self.delegate picture:self didHoldElement:element part:part];
    if (part)
        [self animate:part keys:@[ @0.7, @1.12, @1.0 ] opacity:nil duration:0.32 delay:0.0];
}

- (void)shapeTapped:(UITapGestureRecognizer *)tap {
    for (SPKPictureElement *element in self.elements) {
        if ([element pointInside:[tap locationInView:element] withEvent:nil])
            return;
    }
    [self eachElement:^(SPKPictureElement *element, CGFloat top, BOOL wide) {
        [self animate:element keys:@[ @1.0, wide ? @1.025 : @1.16, @1.0 ] opacity:nil duration:0.36 delay:top * 0.00018];
    }];
}

- (void)infoTapped {
    [self.delegate pictureDidTapInfo:self];
}

#pragma mark Animations

- (void)eachElement:(void (^)(SPKPictureElement *element, CGFloat top, BOOL wide))block {
    [self layoutIfNeeded];
    [self.canvas layoutIfNeeded];
    for (SPKPictureElement *element in self.elements) {
        CGFloat top = CGRectGetMinY([element convertRect:element.bounds toView:self.canvas]);
        block(element, top, [element isWide]);
    }
}

// Layer animations on top of the real values, so an interrupted one leaves nothing behind.
- (void)animate:(UIView *)view keys:(NSArray<NSNumber *> *)scales opacity:(NSArray<NSNumber *> *)opacity duration:(NSTimeInterval)duration delay:(NSTimeInterval)delay {
    if (UIAccessibilityIsReduceMotionEnabled())
        return;
    CAKeyframeAnimation *scale = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
    scale.values = scales;
    scale.duration = duration;
    CAAnimationGroup *group = [CAAnimationGroup animation];
    group.animations = @[ scale ];
    if (opacity) {
        CAKeyframeAnimation *fade = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
        fade.values = opacity;
        fade.duration = duration;
        group.animations = @[ scale, fade ];
    }
    group.duration = duration;
    group.beginTime = [view.layer convertTime:CACurrentMediaTime() fromLayer:nil] + delay;
    group.fillMode = kCAFillModeBackwards;
    group.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    [view.layer addAnimation:group forKey:@"spk_picture"];
}

// The first time the page shows, what can be changed comes to life from top to bottom.
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window || _hasAppeared)
        return;
    _hasAppeared = YES;
    [self eachElement:^(SPKPictureElement *element, CGFloat top, BOOL wide) {
        [self animate:element
                 keys:@[ @0.94, wide ? @1.012 : @1.07, @1.0 ]
              opacity:@[ @0.12, @1.0, @1.0 ]
             duration:0.52
                delay:0.12 + top * 0.0008];
    }];
}

@end
