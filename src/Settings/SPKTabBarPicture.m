#import "SPKTabBarPicture.h"

#import "../Shared/Navigation/SPKTabConfiguration.h"
#import "../Utils.h"
#import "SPKSettingsPicture.h"
#import "SPKSettingsViewController.h"

static CGFloat const kSPKTabPictureTop = 6.0;
static CGFloat const kSPKTabPictureSide = 16.0;
static CGFloat const kSPKTabPictureRadius = 24.0;
static CGFloat const kSPKTabPictureCanvasHeight = 196.0;
static CGFloat const kSPKTabPictureHeaderHeight = 52.0;
static CGFloat const kSPKTabPictureBarHeight = 78.0;
static CGFloat const kSPKTabPictureIconSide = 25.0;
static CGFloat const kSPKTabPictureCaptionHeight = 42.0;
static CGFloat const kSPKTabPictureControlHeight = 34.0;
static CGFloat const kSPKTabPictureBottom = 12.0;
static CGFloat const kSPKTabPictureHiddenAlpha = 0.3;
static NSTimeInterval const kSPKTabPictureHoldDuration = 0.3;

#pragma mark - Tab

@interface SPKTabBarPictureItem : UIControl
@property (nonatomic, copy, readonly) NSString *identifier;
- (instancetype)initWithIdentifier:(NSString *)identifier;
- (void)showHidden:(BOOL)hidden opensAtLaunch:(BOOL)opensAtLaunch;
/// Drawn above the others while the finger moves it.
- (void)setLifted:(BOOL)lifted;
@end

@implementation SPKTabBarPictureItem {
    UIImageView *_icon;
    UILabel *_name;
    UIView *_dot;
    SPKPictureSign *_sign;
}

- (instancetype)initWithIdentifier:(NSString *)identifier {
    if ((self = [super initWithFrame:CGRectZero])) {
        _identifier = [identifier copy];
        _icon = SPKPictureIcon(SPKTabIconName(identifier), kSPKTabPictureIconSide);
        _name = SPKPictureLabel(SPKTabTitle(identifier), [UIFont systemFontOfSize:11.0], [SPKUtils SPKColor_InstagramPrimaryText]);
        _dot = [UIView new];
        _dot.backgroundColor = [SPKUtils SPKColor_InstagramPrimaryText];
        _dot.layer.cornerRadius = 2.0;
        _sign = [SPKPictureSign new];
        for (UIView *view in @[ _icon, _name, _dot, _sign ]) {
            view.translatesAutoresizingMaskIntoConstraints = NO;
            view.userInteractionEnabled = NO;
            [self addSubview:view];
        }
        SPKPictureSize(_dot, 4.0, 4.0);
        [NSLayoutConstraint activateConstraints:@[
            [_icon.topAnchor constraintEqualToAnchor:self.topAnchor constant:12.0],
            [_icon.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
            [_name.topAnchor constraintEqualToAnchor:_icon.bottomAnchor constant:4.0],
            [_name.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
            [_dot.topAnchor constraintEqualToAnchor:_name.bottomAnchor constant:4.0],
            [_dot.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
            [_sign.topAnchor constraintEqualToAnchor:self.topAnchor constant:5.0],
            [_sign.leadingAnchor constraintEqualToAnchor:self.centerXAnchor constant:7.0]
        ]];
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        self.accessibilityLabel = _name.text;
    }
    return self;
}

- (void)showHidden:(BOOL)hidden opensAtLaunch:(BOOL)opensAtLaunch {
    _icon.alpha = _name.alpha = hidden ? kSPKTabPictureHiddenAlpha : 1.0;
    _dot.hidden = !opensAtLaunch;
    [_sign showHidden:hidden options:NO];
    self.accessibilityValue = hidden ? @"Hidden" : opensAtLaunch ? @"Shown, opens at launch" : @"Shown";
}

- (void)setLifted:(BOOL)lifted {
    self.layer.zPosition = lifted ? 1.0 : 0.0;
    self.transform = lifted ? CGAffineTransformMakeScale(1.15, 1.15) : CGAffineTransformIdentity;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    [UIView animateWithDuration:0.2 animations:^{
        self->_icon.transform = highlighted ? CGAffineTransformMakeScale(0.86, 0.86) : CGAffineTransformIdentity;
    }];
}

@end

#pragma mark - Picture

@implementation SPKTabBarPicture {
    UIView *_canvas;
    // Classic starts with the name and ends with Messages. The others center the name.
    NSArray<UIView *> *_centeredHeaderViews;
    UIView *_headerMessages;
    UIView *_bar;
    UILabel *_caption;
    UISegmentedControl *_layoutControl;
    NSMutableArray<SPKTabBarPictureItem *> *_items;
    NSString *_layout;
    NSUInteger _messageCount;
    // The tab being moved, the order before that, and where the finger holds it.
    SPKTabBarPictureItem *_moving;
    NSArray<NSString *> *_orderBefore;
    CGFloat _movingGrip;
}

static NSArray<NSString *> *SPKTabPictureLayouts(void) {
    return @[ SPKTabLayoutDefault, SPKTabLayoutCustom, SPKTabLayoutClassic ];
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _items = [NSMutableArray array];
        self.backgroundColor = [SPKUtils SPKColor_InstagramBackground];
        _canvas = [UIView new];
        _canvas.backgroundColor = [SPKUtils SPKColor_InstagramBackground];
        _canvas.clipsToBounds = YES;
        _canvas.layer.cornerRadius = kSPKTabPictureRadius;
        _canvas.layer.cornerCurve = kCACornerCurveContinuous;
        _canvas.layer.borderWidth = 1.0;
        [self addSubview:_canvas];
        [self addScreen];

        _caption = [UILabel new];
        _caption.textAlignment = NSTextAlignmentCenter;
        _caption.adjustsFontSizeToFitWidth = YES;
        _caption.minimumScaleFactor = 0.8;
        [self addSubview:_caption];
        UIButton *info = SPKSettingsHelpButton(NO);
        [info addTarget:self action:@selector(infoTapped) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:info];
        [NSLayoutConstraint activateConstraints:@[
            [info.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-6.0],
            [info.centerYAnchor constraintEqualToAnchor:self.topAnchor constant:kSPKTabPictureTop + kSPKTabPictureCanvasHeight + kSPKTabPictureCaptionHeight / 2.0]
        ]];

        _layoutControl = [[UISegmentedControl alloc] initWithItems:@[ @"Default", @"Custom", @"Classic" ]];
        [_layoutControl addTarget:self action:@selector(layoutPicked) forControlEvents:UIControlEventValueChanged];
        [self addSubview:_layoutControl];
        UIView *band = SPKSettingsGroupBandView();
        SPKPicturePlace(band, self, SPKPictureFree, 0.0, 0.0, 0.0);
        SPKPictureSize(band, SPKPictureFree, SPKSettingsGroupBandHeight());
        [self applyBorderColor];
    }
    return self;
}

// The top of the feed, then the bar.
- (void)addScreen {
    _headerMessages = SPKPictureIcon(SPKTabIconName(SPKTabIdentifierDirect), kSPKTabPictureIconSide);
    UILabel *name = SPKPictureLabel(@"Instagram", [UIFont systemFontOfSize:20.0 weight:UIFontWeightSemibold], [SPKUtils SPKColor_InstagramPrimaryText]);
    UIView *before = SPKPictureSpacer(), *after = SPKPictureSpacer();
    _centeredHeaderViews = @[ SPKPictureIcon(@"plus", kSPKTabPictureIconSide), before ];
    UIStackView *header = SPKPictureRow([_centeredHeaderViews arrayByAddingObjectsFromArray:@[ name, after, SPKPictureIcon(@"heart", kSPKTabPictureIconSide), _headerMessages ]], 16.0);
    NSLayoutConstraint *centered = [before.widthAnchor constraintEqualToAnchor:after.widthAnchor];
    centered.priority = UILayoutPriorityDefaultLow;
    centered.active = YES;
    SPKPicturePlace(SPKPictureInset(header, kSPKTabPictureHeaderHeight, 0.0, 14.0, 0.0), _canvas, 0.0, 0.0, SPKPictureFree, 0.0);
    SPKPicturePlace([[SPKPicturePhotoView alloc] initWithPost:[SPKPictureContent posts].firstObject], _canvas, kSPKTabPictureHeaderHeight, 0.0, kSPKTabPictureBarHeight, 0.0);
    _bar = [UIView new];
    SPKPicturePlace(_bar, _canvas, SPKPictureFree, 4.0, 0.0, 4.0);
    SPKPictureSize(_bar, SPKPictureFree, kSPKTabPictureBarHeight);
}

- (CGFloat)preferredHeight {
    return kSPKTabPictureTop + kSPKTabPictureCanvasHeight + kSPKTabPictureCaptionHeight + kSPKTabPictureControlHeight + kSPKTabPictureBottom + SPKSettingsGroupBandHeight();
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.bounds), canvasWidth = MAX(0.0, width - 2.0 * kSPKTabPictureSide);
    _canvas.frame = CGRectMake(kSPKTabPictureSide, kSPKTabPictureTop, canvasWidth, kSPKTabPictureCanvasHeight);
    _caption.frame = CGRectMake(44.0, CGRectGetMaxY(_canvas.frame), MAX(0.0, width - 88.0), kSPKTabPictureCaptionHeight);
    _layoutControl.frame = CGRectMake(kSPKTabPictureSide, CGRectGetMaxY(_caption.frame), canvasWidth, kSPKTabPictureControlHeight);
    [_canvas layoutIfNeeded];
    [self placeItems];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self applyBorderColor];
    [self showInstructions];
}

// A layer color does not follow the appearance on its own.
- (void)applyBorderColor {
    _canvas.layer.borderColor = [[SPKUtils SPKColor_InstagramSeparator] resolvedColorWithTraitCollection:self.traitCollection].CGColor;
}

#pragma mark Tabs

- (BOOL)canMoveTabs {
    return [_layout isEqualToString:SPKTabLayoutCustom];
}

- (NSArray<NSString *> *)order {
    return [_items valueForKey:@"identifier"];
}

- (void)showTabs:(NSArray<NSString *> *)identifiers hidden:(NSSet<NSString *> *)hidden launchTab:(NSString *)launchTab layout:(NSString *)layout {
    BOOL sameLayout = [layout isEqualToString:_layout];
    _layout = [layout copy];
    _layoutControl.selectedSegmentIndex = (NSInteger)[SPKTabPictureLayouts() indexOfObject:layout];
    BOOL classic = [layout isEqualToString:SPKTabLayoutClassic];
    _headerMessages.hidden = !classic;
    for (UIView *view in _centeredHeaderViews)
        view.hidden = classic;
    if (!sameLayout)
        [self showInstructions];
    if (!sameLayout || ![[self order] isEqualToArray:identifiers])
        [self drawTabs:identifiers];
    [UIView animateWithDuration:0.25 animations:^{
        for (SPKTabBarPictureItem *item in self->_items)
            [item showHidden:[hidden containsObject:item.identifier] opensAtLaunch:[item.identifier isEqualToString:launchTab]];
    }];
}

- (void)drawTabs:(NSArray<NSString *> *)identifiers {
    for (SPKTabBarPictureItem *item in _items)
        [item removeFromSuperview];
    [_items removeAllObjects];
    _moving = nil;
    for (NSString *identifier in identifiers) {
        SPKTabBarPictureItem *item = [[SPKTabBarPictureItem alloc] initWithIdentifier:identifier];
        [item addTarget:self action:@selector(itemTapped:) forControlEvents:UIControlEventTouchUpInside];
        if ([self canMoveTabs]) {
            UILongPressGestureRecognizer *hold = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(itemHeld:)];
            hold.minimumPressDuration = kSPKTabPictureHoldDuration;
            [item addGestureRecognizer:hold];
            [self addMoveActionsTo:item];
        }
        [_bar addSubview:item];
        [_items addObject:item];
    }
    [self placeItems];
}

- (void)placeItems {
    CGFloat width = CGRectGetWidth(_bar.bounds) / MAX(_items.count, 1);
    [_items enumerateObjectsUsingBlock:^(SPKTabBarPictureItem *item, NSUInteger index, __unused BOOL *stop) {
        if (item == self->_moving)
            return;
        item.bounds = CGRectMake(0.0, 0.0, width, kSPKTabPictureBarHeight);
        item.center = CGPointMake((index + 0.5) * width, kSPKTabPictureBarHeight / 2.0);
    }];
}

- (void)itemTapped:(SPKTabBarPictureItem *)item {
    [self.delegate tabBarPicture:self didTapTab:item.identifier];
}

- (void)layoutPicked {
    [self.delegate tabBarPicture:self didPickLayout:SPKTabPictureLayouts()[_layoutControl.selectedSegmentIndex]];
}

- (void)infoTapped {
    [self.delegate tabBarPictureDidTapInfo:self];
}

- (void)shakeTab:(NSString *)identifier {
    CAKeyframeAnimation *shake = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.x"];
    shake.values = @[ @0, @-6, @6, @-4, @4, @-2, @0 ];
    shake.duration = 0.35;
    for (SPKTabBarPictureItem *item in _items) {
        if ([item.identifier isEqualToString:identifier])
            [item.layer addAnimation:shake forKey:@"spk_shake"];
    }
}

#pragma mark Moving a tab

- (void)itemHeld:(UILongPressGestureRecognizer *)hold {
    SPKTabBarPictureItem *item = (SPKTabBarPictureItem *)hold.view;
    CGFloat finger = [hold locationInView:_bar].x;
    if (hold.state == UIGestureRecognizerStateBegan) {
        _moving = item;
        _orderBefore = [self order];
        _movingGrip = item.center.x - finger;
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
        [UIView animateWithDuration:0.2 animations:^{
            [item setLifted:YES];
        }];
        return;
    }
    if (item != _moving)
        return;

    if (hold.state == UIGestureRecognizerStateChanged) {
        item.center = CGPointMake(finger + _movingGrip, item.center.y);
        CGFloat place = floor(item.center.x / (CGRectGetWidth(_bar.bounds) / _items.count));
        NSUInteger to = (NSUInteger)MIN(MAX(place, 0.0), (CGFloat)(_items.count - 1));
        if (to == [_items indexOfObject:item])
            return;
        [_items removeObject:item];
        [_items insertObject:item atIndex:to];
        [[UISelectionFeedbackGenerator new] selectionChanged];
        [self slideIntoPlace:nil];
        return;
    }

    _moving = nil;
    [item setLifted:NO];
    [self slideIntoPlace:^{
        if (![self->_orderBefore isEqualToArray:[self order]])
            [self.delegate tabBarPicture:self didMoveTabsTo:[self order]];
    }];
}

- (void)slideIntoPlace:(void (^)(void))completion {
    [UIView animateWithDuration:0.25
                          delay:0.0
                        options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
                         [self placeItems];
                     }
                     completion:^(__unused BOOL finished) {
                         if (completion)
                             completion();
                     }];
}

// VoiceOver moves a tab one place at a time.
- (void)addMoveActionsTo:(SPKTabBarPictureItem *)item {
    __weak typeof(self) weakSelf = self;
    NSString *identifier = item.identifier;
    UIAccessibilityCustomAction * (^action)(NSString *, NSInteger) = ^(NSString *name, NSInteger step) {
        return [[UIAccessibilityCustomAction alloc] initWithName:name
                                                   actionHandler:^BOOL(__unused UIAccessibilityCustomAction *custom) {
                                                       return [weakSelf moveTab:identifier by:step];
                                                   }];
    };
    item.accessibilityCustomActions = @[ action(@"Move left", -1), action(@"Move right", 1) ];
}

- (BOOL)moveTab:(NSString *)identifier by:(NSInteger)step {
    NSMutableArray<NSString *> *order = [[self order] mutableCopy];
    NSInteger to = (NSInteger)[order indexOfObject:identifier] + step;
    if (to < 0 || to >= (NSInteger)order.count)
        return NO;
    [order removeObject:identifier];
    [order insertObject:identifier atIndex:(NSUInteger)to];
    [self.delegate tabBarPicture:self didMoveTabsTo:order];
    return YES;
}

#pragma mark Line under the bar

- (void)showInstructions {
    NSArray<NSArray<NSString *> *> *gestures = @[ @[ @"minus", @"Tap", @" to hide or show" ] ];
    if ([self canMoveTabs])
        gestures = [gestures arrayByAddingObject:@[ @"arrow.left.and.right", @"Hold", @" to move" ]];
    _caption.attributedText = SPKPictureGestures(gestures, self.traitCollection);
    _caption.accessibilityLabel = [self canMoveTabs] ? @"Tap to hide or show. Hold to move." : @"Tap to hide or show.";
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

@end
