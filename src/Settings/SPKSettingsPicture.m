#import "SPKSettingsPicture.h"

#import <objc/message.h>

#import "../AssetUtils.h"
#import "../Shared/Avatars/SPKAvatarCache.h"
#import "../Shared/MediaPreview/SPKMediaCacheManager.h"
#import "../Shared/MediaPreview/SPKMediaItem.h"
#import "../Utils.h"
#import "SPKSettingsViewController.h"

static CGFloat const kSPKPictureTop = 6.0;
static CGFloat const kSPKPictureSide = 16.0;
static CGFloat const kSPKPictureRadius = 24.0;
static CGFloat const kSPKPictureCaptionHeight = 44.0;
static CGFloat const kSPKPictureSignSide = 19.0;
static CGFloat const kSPKPictureHiddenAlpha = 0.24;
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

@implementation SPKPicturePhotoView

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.contentMode = UIViewContentModeScaleAspectFill;
        self.clipsToBounds = YES;
        self.backgroundColor = [SPKUtils SPKColor_InstagramSecondaryBackground];
        // The frame comes from the layout, never from the size of the image.
        for (NSNumber *axis in @[ @(UILayoutConstraintAxisHorizontal), @(UILayoutConstraintAxisVertical) ]) {
            [self setContentHuggingPriority:1.0 forAxis:axis.integerValue];
            [self setContentCompressionResistancePriority:1.0 forAxis:axis.integerValue];
        }
    }
    return self;
}

- (void)showPhotoAtURL:(NSURL *)url sample:(UIImage *)sample {
    if (!url) {
        self.image = sample;
        return;
    }
    __weak typeof(self) weakSelf = self;
    [[SPKMediaCacheManager sharedManager] loadImageForItem:[SPKMediaItem itemWithFileURL:url]
                                                completion:^(UIImage *image, __unused NSError *error) {
                                                    [weakSelf reveal:image ?: sample];
                                                }];
}

- (void)showAvatarOfPK:(NSString *)pk URL:(NSString *)url sample:(UIImage *)sample {
    self.image = pk.length > 0 ? [[SPKAvatarCache shared] cachedImageForPK:pk] : sample;
    if (self.image || pk.length == 0)
        return;
    __weak typeof(self) weakSelf = self;
    [[SPKAvatarCache shared] avatarForPK:pk
                               urlString:url
                              completion:^(UIImage *image) {
                                  [weakSelf reveal:image ?: sample];
                              }];
}

- (void)reveal:(UIImage *)image {
    [UIView transitionWithView:self
                      duration:0.25
                       options:UIViewAnimationOptionTransitionCrossDissolve
                    animations:^{
                        self.image = image;
                    }
                    completion:nil];
}

@end

#pragma mark - Part

@interface SPKPicturePart ()
- (void)refresh;
@end

@implementation SPKPicturePart {
    NSArray<SPKSetting *> *_rows;
}

- (instancetype)initWithContent:(UIView *)content rows:(NSArray<SPKSetting *> *)rows {
    if ((self = [super initWithFrame:CGRectZero])) {
        _rows = [rows copy];
        SPKPictureFill(self, content);
    }
    return self;
}

- (void)refresh {
    BOOL shown = YES;
    for (SPKSetting *row in _rows)
        shown = shown && SPKSettingsSwitchRowIsOn(row);
    self.alpha = shown ? 1.0 : kSPKPictureHiddenAlpha;
    self.layer.filters = shown ? nil : [SPKPicturePart grayFilters];
}

// Takes the color out of a layer. Without it, a hidden part is only pale.
+ (NSArray *)grayFilters {
    Class filterClass = NSClassFromString(@"CAFilter");
    SEL filterWithType = NSSelectorFromString(@"filterWithType:");
    if (![filterClass respondsToSelector:filterWithType])
        return nil;
    @try {
        id filter = ((id (*)(id, SEL, NSString *))objc_msgSend)(filterClass, filterWithType, @"colorSaturate");
        [filter setValue:@0.0 forKey:@"inputAmount"];
        return filter ? @[ filter ] : nil;
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

@end

#pragma mark - Sign

static UIColor *SPKPictureSignColor(void) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        return traits.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithRed:0.23 green:0.26 blue:0.30 alpha:0.95]
                                                                     : [UIColor colorWithRed:0.89 green:0.90 blue:0.92 alpha:0.95];
    }];
}

// The small round mark of an element. It only informs: the whole element is the button.
@interface SPKPictureSign : UIView
- (void)showHidden:(BOOL)hidden options:(BOOL)options;
@end

@implementation SPKPictureSign {
    UIImageView *_glyph;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        [self.widthAnchor constraintEqualToConstant:kSPKPictureSignSide].active = YES;
        [self.heightAnchor constraintEqualToConstant:kSPKPictureSignSide].active = YES;
        self.layer.cornerRadius = kSPKPictureSignSide / 2.0;
        self.layer.borderWidth = 0.5;
        self.layer.borderColor = [UIColor colorWithWhite:0.0 alpha:0.12].CGColor;
        self.layer.shadowColor = UIColor.blackColor.CGColor;
        self.layer.shadowOpacity = 0.16;
        self.layer.shadowRadius = 1.5;
        self.layer.shadowOffset = CGSizeMake(0.0, 1.0);
        self.layer.shadowPath = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(0.0, 0.0, kSPKPictureSignSide, kSPKPictureSignSide)].CGPath;
        _glyph = [UIImageView new];
        _glyph.contentMode = UIViewContentModeCenter;
        SPKPictureFill(self, _glyph);
    }
    return self;
}

// Hidden reads the same on every sign: a dark circle.
- (void)showHidden:(BOOL)hidden options:(BOOL)options {
    _glyph.image = [UIImage systemImageNamed:options ? @"ellipsis" : hidden ? @"plus" : @"minus"
                           withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:9.0 weight:UIImageSymbolWeightBold]];
    _glyph.tintColor = hidden ? [SPKUtils SPKColor_InstagramBackground] : [SPKUtils SPKColor_InstagramPrimaryText];
    self.backgroundColor = hidden ? [SPKUtils SPKColor_InstagramPrimaryText] : SPKPictureSignColor();
}

@end

#pragma mark - Element

@interface SPKPictureElement ()
@property (nonatomic, copy, readonly) NSArray<SPKPicturePart *> *parts;
@property (nonatomic, copy, nullable) void (^optionsHandler)(void);
@end

static void SPKPictureCollect(UIView *view, Class kind, NSMutableArray *found) {
    for (UIView *subview in view.subviews) {
        if ([subview isKindOfClass:kind])
            [found addObject:subview];
        SPKPictureCollect(subview, kind, found);
    }
}

@implementation SPKPictureElement {
    SPKPictureSign *_sign;
}

- (instancetype)initWithName:(NSString *)name content:(UIView *)content rows:(NSArray<SPKSetting *> *)rows {
    if ((self = [super initWithFrame:CGRectZero])) {
        _rows = [rows copy];
        _hidingRow = rows.firstObject.type == SPKTableCellSwitch ? rows.firstObject : nil;
        SPKPictureFill(self, content);
        NSMutableArray<SPKPicturePart *> *parts = [NSMutableArray array];
        SPKPictureCollect(self, [SPKPicturePart class], parts);
        _parts = [parts copy];

        self.isAccessibilityElement = YES;
        self.accessibilityLabel = name;
        self.accessibilityTraits = UIAccessibilityTraitButton;
    }
    return self;
}

- (NSArray<SPKSetting *> *)options {
    return [self.rows filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(SPKSetting *row, __unused NSDictionary *bindings) {
        return row != self.hidingRow && !(row.hiddenProvider && row.hiddenProvider());
    }]];
}

- (BOOL)openOptionsForAccessibility {
    self.optionsHandler();
    return YES;
}

// Holding an element without options stays a tap, however slow the finger is.
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)recognizer {
    return ![recognizer isKindOfClass:[UILongPressGestureRecognizer class]] || self.options.count > 0;
}

#pragma mark Sign

- (void)addSignAtLeading:(CGFloat)leading top:(CGFloat)top {
    [self addSignAtTop:top];
    [_sign.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:leading].active = YES;
}

- (void)addSignAtTrailing:(CGFloat)trailing top:(CGFloat)top {
    [self addSignAtTop:top];
    [_sign.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-trailing].active = YES;
}

- (void)addSignAtTop:(CGFloat)top {
    _sign = [SPKPictureSign new];
    [self addSubview:_sign];
    [_sign.topAnchor constraintEqualToAnchor:self.topAnchor constant:top].active = YES;
}

- (void)refresh {
    for (SPKPicturePart *part in self.parts)
        [part refresh];
    BOOL hidden = self.hidingRow && !SPKSettingsSwitchRowIsOn(self.hidingRow);
    BOOL options = self.options.count > 0;
    [_sign showHidden:hidden options:options];
    self.accessibilityValue = !self.hidingRow ? nil : hidden ? @"Hidden" : @"Shown";
    self.accessibilityCustomActions = !self.hidingRow || !options ? nil : @[ [[UIAccessibilityCustomAction alloc] initWithName:@"Options"
                                                                                                                        target:self
                                                                                                                      selector:@selector(openOptionsForAccessibility)] ];
}

#pragma mark Press feedback

- (BOOL)isWide {
    return CGRectGetWidth(self.bounds) > kSPKPictureWideElement;
}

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

#pragma mark Wiggle

// As apps do on the Home Screen while they can be edited.
- (void)wiggle {
    CGFloat angle = ([self isWide] ? 0.35 : 2.2) * M_PI / 180.0;
    CAKeyframeAnimation *wiggle = [CAKeyframeAnimation animationWithKeyPath:@"transform.rotation.z"];
    wiggle.values = @[ @0.0, @(angle), @(-angle), @(angle), @(-angle), @0.0 ];
    wiggle.duration = 0.34;
    wiggle.repeatCount = 3.0;
    [self.layer addAnimation:wiggle forKey:@"spk_wiggle"];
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
        [_canvas addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(canvasTapped:)]];

        _caption = [UILabel new];
        _caption.textAlignment = NSTextAlignmentCenter;
        _caption.adjustsFontSizeToFitWidth = YES;
        _caption.minimumScaleFactor = 0.8;
        [self addSubview:_caption];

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
        element.optionsHandler = ^{
            [weakSelf openOptionsOfElement:weakElement];
        };
    }
    [self refreshAnimated:NO];
    [self showInstructions];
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
    [self showInstructions];
}

// A layer color does not follow the appearance on its own, nor does an image in a text.
- (void)applyBorderColor {
    self.canvas.layer.borderColor = [[SPKUtils SPKColor_InstagramSeparator] resolvedColorWithTraitCollection:self.traitCollection].CGColor;
}

- (void)refreshAnimated:(BOOL)animated {
    [UIView animateWithDuration:animated ? 0.3 : 0.0 animations:^{
        for (SPKPictureElement *element in self.elements)
            [element refresh];
    }];
}

#pragma mark Line under the picture

static NSAttributedString *SPKPictureCaption(NSString *text, BOOL strong) {
    return [[NSAttributedString alloc] initWithString:text
                                           attributes:@{
                                               NSFontAttributeName : [UIFont systemFontOfSize:14.0 weight:strong ? UIFontWeightSemibold : UIFontWeightRegular],
                                               NSForegroundColorAttributeName : strong ? [SPKUtils SPKColor_InstagramPrimaryText] : [SPKUtils SPKColor_InstagramSecondaryText]
                                           }];
}

// "Tap to hide or show · Hold ••• for options", the dots drawn as on the picture.
- (void)showInstructions {
    NSMutableAttributedString *text = [NSMutableAttributedString new];
    [text appendAttributedString:SPKPictureCaption(@"Tap", YES)];
    [text appendAttributedString:SPKPictureCaption(@" to hide or show · ", NO)];
    [text appendAttributedString:SPKPictureCaption(@"Hold", YES)];
    [text appendAttributedString:SPKPictureCaption(@" ", NO)];
    NSArray<UIColor *> *colors = @[
        [[SPKUtils SPKColor_InstagramPrimaryText] resolvedColorWithTraitCollection:self.traitCollection],
        [SPKPictureSignColor() resolvedColorWithTraitCollection:self.traitCollection]
    ];
    NSTextAttachment *sign = [NSTextAttachment new];
    // Original colors, or the label would paint the whole sign in the color of its text.
    sign.image = [[UIImage systemImageNamed:@"ellipsis.circle.fill"
                          withConfiguration:[UIImageSymbolConfiguration configurationWithPaletteColors:colors]]
        imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
    sign.bounds = CGRectMake(0.0, -3.5, 17.0, 17.0);
    [text appendAttributedString:[NSAttributedString attributedStringWithAttachment:sign]];
    [text appendAttributedString:SPKPictureCaption(@" for options", NO)];
    _caption.attributedText = text;
    _caption.accessibilityLabel = @"Tap to hide or show. Hold for options.";
}

- (void)showChangeOf:(NSString *)name outcome:(NSString *)outcome {
    NSMutableAttributedString *text = [SPKPictureCaption(name, YES) mutableCopy];
    [text appendAttributedString:SPKPictureCaption([@" " stringByAppendingString:outcome], NO)];
    _caption.attributedText = text;
    _caption.accessibilityLabel = text.string;
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, text.string);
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
    SPKPictureElement *element = (SPKPictureElement *)tap.view;
    if (!element.hidingRow) {
        [self openOptionsOfElement:element];
        return;
    }
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    [self.delegate picture:self toggleElement:element];
}

- (void)elementHeld:(UILongPressGestureRecognizer *)hold {
    if (hold.state == UIGestureRecognizerStateBegan)
        [self openOptionsOfElement:(SPKPictureElement *)hold.view];
}

- (void)openOptionsOfElement:(SPKPictureElement *)element {
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    [self.delegate picture:self openOptionsOfElement:element];
}

// A touch on something that cannot be changed points at what can.
- (void)canvasTapped:(UITapGestureRecognizer *)tap {
    for (SPKPictureElement *element in self.elements) {
        if ([element pointInside:[tap locationInView:element] withEvent:nil])
            return;
    }
    [self wiggle];
}

- (void)infoTapped {
    [self.delegate pictureDidTapInfo:self];
}

- (void)wiggle {
    if (UIAccessibilityIsReduceMotionEnabled())
        return;
    for (SPKPictureElement *element in self.elements)
        [element wiggle];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window || _hasAppeared)
        return;
    _hasAppeared = YES;
    __weak typeof(self) weakSelf = self;
    // Once the page has slid in, or the movement would be lost in it.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf wiggle];
    });
}

@end
