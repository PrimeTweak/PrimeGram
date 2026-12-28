#import "SPKSettingsPicture.h"

#import <objc/message.h>

#import "../Utils.h"
#import "SPKSettingsViewController.h"

static CGFloat const kSPKPictureTop = 6.0;
static CGFloat const kSPKPictureSide = 16.0;
static CGFloat const kSPKPictureRadius = 24.0;
static CGFloat const kSPKPictureCaptionHeight = 44.0;
static CGFloat const kSPKPictureSceneControlHeight = 34.0;
static CGFloat const kSPKPictureSceneControlGap = 10.0;
static CGFloat const kSPKPictureSignSide = 19.0;
static CGFloat const kSPKPictureCaptionSignSide = 17.0;
static CGFloat const kSPKPictureHiddenAlpha = 0.24;
static CGFloat const kSPKPictureWideElement = 170.0;  // wider ones move less
static NSTimeInterval const kSPKPictureHoldDuration = 0.43;
NSTimeInterval const SPKPictureMessageDuration = 2.6;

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
        _hiddenAlpha = kSPKPictureHiddenAlpha;
        SPKPicturePlace(content, self, 0.0, 0.0, 0.0, 0.0);
    }
    return self;
}

- (void)refresh {
    BOOL shown = YES;
    for (SPKSetting *row in _rows)
        shown = shown && SPKSettingsSwitchRowIsOn(row);
    self.alpha = shown ? 1.0 : self.hiddenAlpha;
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
        SPKPicturePlace(_glyph, self, 0.0, 0.0, 0.0, 0.0);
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

#pragma mark - Line under a picture

static NSAttributedString *SPKPictureCaption(NSString *text, BOOL strong) {
    return [[NSAttributedString alloc] initWithString:text
                                           attributes:@{
                                               NSFontAttributeName : [UIFont systemFontOfSize:14.0 weight:strong ? UIFontWeightSemibold : UIFontWeightRegular],
                                               NSForegroundColorAttributeName : strong ? [SPKUtils SPKColor_InstagramPrimaryText] : [SPKUtils SPKColor_InstagramSecondaryText]
                                           }];
}

// A sign of the picture, for a line of text. Drawn as a plain image: a symbol in a text can take
// the blue of the app.
static NSAttributedString *SPKPictureCaptionSign(NSString *symbolName, UITraitCollection *traits) {
    UIColor *glyphColor = [[SPKUtils SPKColor_InstagramPrimaryText] resolvedColorWithTraitCollection:traits];
    UIColor *discColor = [SPKPictureSignColor() resolvedColorWithTraitCollection:traits];
    UIImage *glyph = [[UIImage systemImageNamed:symbolName
                              withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:8.5 weight:UIImageSymbolWeightBold]]
        imageWithTintColor:glyphColor
             renderingMode:UIImageRenderingModeAlwaysOriginal];
    CGRect disc = CGRectMake(0.0, 0.0, kSPKPictureCaptionSignSide, kSPKPictureCaptionSignSide);
    NSTextAttachment *sign = [NSTextAttachment new];
    sign.image = [[[UIGraphicsImageRenderer alloc] initWithBounds:disc] imageWithActions:^(__unused UIGraphicsImageRendererContext *context) {
        [discColor setFill];
        [[UIBezierPath bezierPathWithOvalInRect:disc] fill];
        [glyph drawAtPoint:CGPointMake((CGRectGetWidth(disc) - glyph.size.width) / 2.0, (CGRectGetHeight(disc) - glyph.size.height) / 2.0)];
    }];
    sign.bounds = CGRectMake(0.0, -3.5, CGRectGetWidth(disc), CGRectGetHeight(disc));
    return [NSAttributedString attributedStringWithAttachment:sign];
}

NSAttributedString *SPKPictureGestures(NSArray<NSArray<NSString *> *> *gestures, UITraitCollection *traits) {
    NSMutableAttributedString *text = [NSMutableAttributedString new];
    for (NSArray<NSString *> *gesture in gestures) {
        if (text.length > 0)
            [text appendAttributedString:SPKPictureCaption(@"    ", NO)];
        [text appendAttributedString:SPKPictureCaptionSign(gesture[0], traits)];
        [text appendAttributedString:SPKPictureCaption([@"  " stringByAppendingString:gesture[1]], YES)];
        [text appendAttributedString:SPKPictureCaption(gesture[2], NO)];
    }
    return text;
}

NSAttributedString *SPKPictureChange(NSString *name, NSString *outcome) {
    NSMutableAttributedString *text = [SPKPictureCaption(name, YES) mutableCopy];
    [text appendAttributedString:SPKPictureCaption([@" " stringByAppendingString:outcome], NO)];
    return text;
}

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
        SPKTableCell type = rows.firstObject.type;
        _hidingRow = type == SPKTableCellSwitch || type == SPKTableCellGroup ? rows.firstObject : nil;
        SPKPicturePlace(content, self, 0.0, 0.0, 0.0, 0.0);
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
    NSMutableArray<SPKSetting *> *options = [SPKSettingsVisibleRows(self.rows) mutableCopy];
    if (self.hidingRow) {
        [options removeObject:self.hidingRow];
        [options addObjectsFromArray:SPKSettingsVisibleRows(SPKSettingsPanelRows(self.hidingRow))];
    }
    return options;
}

- (BOOL)openOptionsForAccessibility {
    self.optionsHandler();
    return YES;
}

// Holding an element without options stays a tap, however slow the finger is.
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)recognizer {
    return ![recognizer isKindOfClass:[UILongPressGestureRecognizer class]] || self.options.count > 0;
}

// A sign can stick out of its element: touching it counts all the same.
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    return [super pointInside:point withEvent:event] || (_sign && CGRectContainsPoint(CGRectInset(_sign.frame, -4.0, -4.0), point));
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
    if (self.staysVisible)
        self.accessibilityValue = hidden ? @"Off" : @"On";
    else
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

// The small shake of icons being edited on the Home Screen.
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
    UISegmentedControl *_sceneControl;
    UILabel *_caption;
    NSUInteger _messageCount;
    BOOL _hasAppeared;
}

- (instancetype)initWithCanvasHeight:(CGFloat)canvasHeight {
    return [self initWithCanvasHeight:canvasHeight sceneTitles:nil];
}

- (instancetype)initWithCanvasHeight:(CGFloat)canvasHeight sceneTitles:(NSArray<NSString *> *)titles {
    if ((self = [super initWithFrame:CGRectZero])) {
        _canvasHeight = canvasHeight;
        self.backgroundColor = [SPKUtils SPKColor_InstagramBackground];

        // A nominal width until the first layout, so what fills it never starts at zero.
        if (titles)
            [self addSceneControlWithTitles:titles];
        _canvas = [[UIView alloc] initWithFrame:CGRectMake(kSPKPictureSide, [self canvasTop], 360.0, canvasHeight)];
        _canvas.backgroundColor = [SPKUtils SPKColor_InstagramBackground];
        _canvas.clipsToBounds = YES;
        _canvas.layer.cornerRadius = kSPKPictureRadius;
        _canvas.layer.cornerCurve = kCACornerCurveContinuous;
        _canvas.layer.borderWidth = 1.0;
        [self addSubview:_canvas];
        [_canvas addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(canvasTapped:)]];
        NSMutableArray<UIView *> *scenes = [NSMutableArray array];
        for (NSUInteger index = 0; index < titles.count; index++) {
            UIView *scene = [UIView new];
            scene.hidden = index > 0;
            SPKPicturePlace(scene, _canvas, 0.0, 0.0, 0.0, 0.0);
            [scenes addObject:scene];
        }
        _scenes = [scenes copy];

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
            [info.centerYAnchor constraintEqualToAnchor:self.topAnchor constant:[self canvasTop] + canvasHeight + kSPKPictureCaptionHeight / 2.0],
            [band.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [band.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [band.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [band.heightAnchor constraintEqualToConstant:SPKSettingsGroupBandHeight()],
        ]];
        [self applyBorderColor];
    }
    return self;
}

- (CGFloat)canvasTop {
    return kSPKPictureTop + (_sceneControl ? kSPKPictureSceneControlHeight + kSPKPictureSceneControlGap : 0.0);
}

- (void)addSceneControlWithTitles:(NSArray<NSString *> *)titles {
    _sceneControl = [[UISegmentedControl alloc] initWithItems:titles];
    _sceneControl.selectedSegmentIndex = 0;
    [_sceneControl addTarget:self action:@selector(sceneChanged) forControlEvents:UIControlEventValueChanged];
    [self addSubview:_sceneControl];
}

- (void)sceneChanged {
    [UIView transitionWithView:self.canvas
                      duration:0.2
                       options:UIViewAnimationOptionTransitionCrossDissolve
                    animations:^{
                        [self showSelectedScene];
                    }
                    completion:nil];
    [self.delegate pictureDidChangeScene:self];
}

- (void)showSelectedScene {
    [self.scenes enumerateObjectsUsingBlock:^(UIView *scene, NSUInteger index, __unused BOOL *stop) {
        scene.hidden = index != self.selectedScene;
    }];
}

- (NSUInteger)selectedScene {
    return (NSUInteger)MAX(0, _sceneControl.selectedSegmentIndex);
}

- (void)setSelectedScene:(NSUInteger)scene {
    if (scene >= self.scenes.count)
        return;
    _sceneControl.selectedSegmentIndex = (NSInteger)scene;
    [self showSelectedScene];
}

- (NSString *)sceneTitle {
    return [_sceneControl titleForSegmentAtIndex:self.selectedScene];
}

- (NSArray<SPKPictureElement *> *)visibleElements {
    return [self.elements filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(SPKPictureElement *element, __unused NSDictionary *bindings) {
                             return [self shows:element];
                         }]];
}

- (CGFloat)preferredHeight {
    return [self canvasTop] + _canvasHeight + kSPKPictureCaptionHeight + SPKSettingsGroupBandHeight();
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
    CGFloat canvasWidth = MAX(0.0, width - 2.0 * kSPKPictureSide);
    _sceneControl.frame = CGRectMake(kSPKPictureSide, kSPKPictureTop, canvasWidth, kSPKPictureSceneControlHeight);
    self.canvas.frame = CGRectMake(kSPKPictureSide, [self canvasTop], canvasWidth, _canvasHeight);
    // The ⓘ keeps its room on both sides, so the text stays centered.
    _caption.frame = CGRectMake(44.0, [self canvasTop] + _canvasHeight, MAX(0.0, width - 88.0), kSPKPictureCaptionHeight);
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

- (BOOL)hasOptions {
    for (SPKPictureElement *element in self.elements) {
        if (!element.hidingRow || element.rows.count > 1 || SPKSettingsPanelRows(element.hidingRow).count > 0)
            return YES;
    }
    return NO;
}

// "− Tap to hide or show   ••• Hold for options", with the signs of the picture.
- (void)showInstructions {
    NSArray<NSArray<NSString *> *> *gestures = @[ @[ @"minus", @"Tap", @" to hide or show" ] ];
    if ([self hasOptions])
        gestures = [gestures arrayByAddingObject:@[ @"ellipsis", @"Hold", @" for options" ]];
    _caption.attributedText = SPKPictureGestures(gestures, self.traitCollection);
    _caption.accessibilityLabel = [self hasOptions] ? @"Tap to hide or show. Hold for options." : @"Tap to hide or show.";
}

- (void)showChangeOf:(NSString *)name outcome:(NSString *)outcome {
    _caption.attributedText = SPKPictureChange(name, outcome);
    _caption.accessibilityLabel = _caption.attributedText.string;
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, _caption.accessibilityLabel);
    NSUInteger message = ++_messageCount;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(SPKPictureMessageDuration * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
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

// NO for an element of a scene that is not picked.
- (BOOL)shows:(SPKPictureElement *)element {
    for (UIView *scene in self.scenes) {
        if (scene.hidden && [element isDescendantOfView:scene])
            return NO;
    }
    return YES;
}

// A touch on something that cannot be changed points at what can.
- (void)canvasTapped:(UITapGestureRecognizer *)tap {
    for (SPKPictureElement *element in self.visibleElements) {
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
