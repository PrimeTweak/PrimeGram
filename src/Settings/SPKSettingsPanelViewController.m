#import "SPKSettingsPanelViewController.h"

#import "../Utils.h"
#import "../Shared/UI/SPKNotificationCenter.h"
#import "../Shared/UI/SPKSwitch.h"
#import "SPKSettingsHelpSheetViewController.h"
#import "SPKSettingsRowControl.h"
#import "SPKSettingsRowState.h"
#import "SPKSettingsViewController.h"

static CGFloat const kSPKPanelCornerRadius = 22.0;
static CGFloat const kSPKPanelTitleTop = 25.0;
static CGFloat const kSPKPanelTitleBottom = 13.0;
static CGFloat const kSPKPanelBottom = 10.0;  // above the home indicator
static CGFloat const kSPKPanelSide = 17.0;
static CGFloat const kSPKPanelRowHeight = 50.0;
static CGFloat const kSPKPanelCirclesSide = 12.0;
static CGFloat const kSPKPanelCircleSide = 60.0;
static CGFloat const kSPKPanelCircleIconSide = 26.0;
static CGFloat const kSPKPanelCircleLabelGap = 7.0;
static CGFloat const kSPKPanelCircleRowGap = 14.0;
static CGFloat const kSPKPanelBadgeSide = 22.0;
static CGFloat const kSPKPanelRadioSide = 24.0;
static CGFloat const kSPKPanelRowIconSide = 26.0;
static NSTimeInterval const kSPKPanelHoldDuration = 0.3;
static NSTimeInterval const kSPKPanelPickedDelay = 0.18;  // the check shows before the panel closes
static NSUInteger const kSPKPanelMaxCircles = 4;       // on a line
static CGFloat const kSPKPanelSharedCellWidth = 80.0;  // a circle, when two groups share a line

static UIFont *SPKPanelFont(UIFontTextStyle style, CGFloat size, UIFontWeight weight) {
    return [[UIFontMetrics metricsForTextStyle:style] scaledFontForFont:[UIFont systemFontOfSize:size weight:weight]];
}

static UILabel *SPKPanelLabel(NSString *text, CGFloat size, UIFontWeight weight, UIColor *color) {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = SPKPanelFont(UIFontTextStyleBody, size, weight);
    label.textColor = color;
    label.translatesAutoresizingMaskIntoConstraints = NO;
    return label;
}

static UILabel *SPKPanelGroupTitle(NSString *text) {
    return SPKPanelLabel(text, 14.0, UIFontWeightSemibold, [SPKUtils SPKColor_InstagramSecondaryText]);
}

static void SPKPanelTapFeedback(void) {
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
}

#pragma mark - Circle

// One switch, as a circle with its icon and its name. The black check means on.
@interface SPKPanelCircle : UIControl
@property (nonatomic, strong) SPKSetting *row;
- (void)refresh;
- (void)setLifted:(BOOL)lifted;
@end

@implementation SPKPanelCircle {
    UIView *_disc;
    UIImageView *_icon;
    UIImageView *_badge;
    UILabel *_label;
    BOOL _lifted;
}

- (instancetype)initWithRow:(SPKSetting *)row {
    if ((self = [super initWithFrame:CGRectZero])) {
        _row = row;
        _disc = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, kSPKPanelCircleSide, kSPKPanelCircleSide)];
        _disc.layer.cornerRadius = kSPKPanelCircleSide / 2.0;
        _disc.userInteractionEnabled = NO;
        [self addSubview:_disc];

        CGFloat inset = (kSPKPanelCircleSide - kSPKPanelCircleIconSide) / 2.0;
        _icon = [[UIImageView alloc] initWithFrame:CGRectInset(_disc.bounds, inset, inset)];
        _icon.contentMode = UIViewContentModeScaleAspectFit;
        [_disc addSubview:_icon];

        _badge = [[UIImageView alloc] initWithFrame:CGRectMake(kSPKPanelCircleSide + 2.0 - kSPKPanelBadgeSide, kSPKPanelCircleSide + 2.0 - kSPKPanelBadgeSide, kSPKPanelBadgeSide, kSPKPanelBadgeSide)];
        _badge.contentMode = UIViewContentModeCenter;
        _badge.image = [UIImage systemImageNamed:@"checkmark" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:9.0 weight:UIImageSymbolWeightBold]];
        _badge.tintColor = [SPKUtils SPKColor_InstagramBackground];
        _badge.backgroundColor = [SPKUtils SPKColor_InstagramPrimaryText];
        _badge.layer.cornerRadius = kSPKPanelBadgeSide / 2.0;
        _badge.layer.borderWidth = 2.0;
        [_disc addSubview:_badge];

        _label = [UILabel new];
        _label.font = SPKPanelFont(UIFontTextStyleCaption1, 12.5, UIFontWeightRegular);
        _label.textAlignment = NSTextAlignmentCenter;
        // Two for the name, one for what is under it.
        _label.numberOfLines = row.subtitle.length > 0 ? 3 : 2;
        [self addSubview:_label];

        [self addTarget:self action:@selector(pressed) forControlEvents:UIControlEventTouchDown | UIControlEventTouchDragEnter];
        [self addTarget:self action:@selector(released) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit];
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        [self refresh];
    }
    return self;
}

- (void)refresh {
    BOOL on = SPKSettingsSwitchRowIsOn(self.row);
    BOOL enabled = SPKSettingsRowEnabled(self.row);
    self.enabled = enabled;
    self.alpha = enabled ? 1.0 : 0.4;
    _icon.image = [SPKSettingsRowIcon(self.row) imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    _icon.tintColor = on ? [SPKUtils SPKColor_InstagramPrimaryText] : [SPKUtils SPKColor_InstagramTertiaryText];
    _disc.backgroundColor = on ? [SPKUtils SPKColor_InstagramSecondaryBackground] : [SPKUtils SPKColor_InstagramBackground];
    _disc.layer.borderWidth = on ? 0.0 : 1.5;
    _badge.transform = on ? CGAffineTransformIdentity : CGAffineTransformMakeScale(0.01, 0.01);
    _badge.alpha = on ? 1.0 : 0.0;
    _label.textColor = on ? [SPKUtils SPKColor_InstagramPrimaryText] : [SPKUtils SPKColor_InstagramTertiaryText];
    [self showName];
    self.accessibilityLabel = self.row.subtitle.length > 0 ? [NSString stringWithFormat:@"%@, %@", self.row.title, self.row.subtitle] : self.row.title;
    self.accessibilityValue = on ? @"On" : @"Off";
    [self applyLayerColors];
}

// The name, then a smaller line when the row has a subtitle.
- (void)showName {
    if (self.row.subtitle.length == 0) {
        _label.text = self.row.title;
        return;
    }
    NSMutableParagraphStyle *centered = [NSMutableParagraphStyle new];
    centered.alignment = NSTextAlignmentCenter;
    NSMutableAttributedString *text = [NSMutableAttributedString new];
    void (^add)(NSString *, CGFloat) = ^(NSString *line, CGFloat size) {
        [text appendAttributedString:[[NSAttributedString alloc] initWithString:line
                                                                     attributes:@{
                                                                         NSFontAttributeName : SPKPanelFont(UIFontTextStyleCaption1, size, UIFontWeightRegular),
                                                                         NSForegroundColorAttributeName : self->_label.textColor,
                                                                         NSParagraphStyleAttributeName : centered
                                                                     }]];
    };
    add(self.row.title, 12.5);
    add([@"\n" stringByAppendingString:self.row.subtitle], 11.5);
    _label.attributedText = text;
}

// Follows the finger, a little larger and above the others.
- (void)setLifted:(BOOL)lifted {
    _lifted = lifted;
    self.layer.zPosition = lifted ? 1.0 : 0.0;
    [self released];
}

// A layer color does not follow the appearance on its own.
- (void)applyLayerColors {
    _disc.layer.borderColor = [[SPKUtils SPKColor_InstagramSeparator] resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    _badge.layer.borderColor = [[SPKUtils SPKColor_InstagramBackground] resolvedColorWithTraitCollection:self.traitCollection].CGColor;
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self applyLayerColors];
}

- (void)pressed {
    [self scaleTo:0.92];
}

- (void)released {
    [self scaleTo:_lifted ? 1.12 : 1.0];
}

- (void)scaleTo:(CGFloat)scale {
    [UIView animateWithDuration:0.25
                          delay:0.0
         usingSpringWithDamping:0.65
          initialSpringVelocity:0.0
                        options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
                         self->_disc.transform = CGAffineTransformMakeScale(scale, scale);
                     }
                     completion:nil];
}

- (CGFloat)labelHeightForWidth:(CGFloat)width {
    return ceil([_label sizeThatFits:CGSizeMake(width - 6.0, CGFLOAT_MAX)].height);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.bounds);
    _disc.center = CGPointMake(width / 2.0, kSPKPanelCircleSide / 2.0);
    _label.frame = CGRectMake(3.0, kSPKPanelCircleSide + kSPKPanelCircleLabelGap, width - 6.0, [self labelHeightForWidth:width]);
}

@end

#pragma mark - Circles

// One or more titled groups of circles. Several groups share a line when it has room.
@interface SPKPanelCirclesView : UIView
@property (nonatomic, copy, readonly) NSArray<SPKPanelCircle *> *circles;
- (instancetype)initWithSections:(NSArray<NSDictionary *> *)sections;
@end

@implementation SPKPanelCirclesView {
    NSArray<NSDictionary *> *_sections;
    NSArray<UILabel *> *_titles;
    NSArray<NSMutableArray<SPKPanelCircle *> *> *_groups;
    CGFloat _height;
    // The circle being moved, its place before that, and where the finger holds it.
    SPKPanelCircle *_moving;
    NSUInteger _movingFrom;
    CGPoint _movingGrip;
}

- (instancetype)initWithSections:(NSArray<NSDictionary *> *)sections {
    if ((self = [super initWithFrame:CGRectZero])) {
        NSMutableArray *titles = [NSMutableArray array], *groups = [NSMutableArray array];
        for (NSDictionary *section in sections) {
            UILabel *title = SPKPanelGroupTitle(section[@"header"]);
            title.translatesAutoresizingMaskIntoConstraints = YES;
            title.adjustsFontSizeToFitWidth = YES;
            title.minimumScaleFactor = 0.8;
            [self addSubview:title];
            [titles addObject:title];
            NSMutableArray<SPKPanelCircle *> *group = [NSMutableArray array];
            for (SPKSetting *row in SPKSettingsVisibleRows(section[@"rows"])) {
                SPKPanelCircle *circle = [[SPKPanelCircle alloc] initWithRow:row];
                [self addSubview:circle];
                if (group.count < SPKPanelMovableCount(section)) {
                    UILongPressGestureRecognizer *hold = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(circleHeld:)];
                    hold.minimumPressDuration = kSPKPanelHoldDuration;
                    [circle addGestureRecognizer:hold];
                }
                [group addObject:circle];
            }
            [groups addObject:group];
        }
        _sections = [sections copy];
        _titles = titles;
        _groups = groups;
    }
    return self;
}

// Every circle, in the order of the groups.
- (NSArray<SPKPanelCircle *> *)circles {
    NSMutableArray<SPKPanelCircle *> *circles = [NSMutableArray array];
    for (NSArray<SPKPanelCircle *> *group in _groups)
        [circles addObjectsFromArray:group];
    return circles;
}

// Four at most. A short list of 3, 5, 6 or 9 is better balanced on lines of three.
- (NSUInteger)columnsForCount:(NSUInteger)count {
    if (_groups.count > 1)
        return count;
    return count == 3 || count == 5 || count == 6 || count == 9 ? 3 : kSPKPanelMaxCircles;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat available = CGRectGetWidth(self.bounds) - 2.0 * kSPKPanelCirclesSide;
    if (available <= 0.0)
        return;

    NSUInteger totalColumns = 0;
    for (NSArray *group in _groups)
        totalColumns += [self columnsForCount:group.count];
    CGFloat cell = available / MAX(totalColumns, 1);
    if (_groups.count > 1)
        cell = MIN(cell, kSPKPanelSharedCellWidth);

    CGFloat x = kSPKPanelCirclesSide;
    CGFloat height = 0.0;
    for (NSUInteger index = 0; index < _groups.count; index++) {
        NSArray<SPKPanelCircle *> *group = _groups[index];
        NSUInteger columns = [self columnsForCount:group.count];
        CGFloat titleHeight = ceil(_titles[index].font.lineHeight);
        _titles[index].frame = CGRectMake(x + 5.0, 11.0, columns * cell - 10.0, titleHeight);
        CGFloat y = 11.0 + titleHeight + 12.0;
        for (NSUInteger first = 0; first < group.count; first += columns) {
            CGFloat rowHeight = 0.0;
            for (NSUInteger column = 0; column < columns && first + column < group.count; column++) {
                SPKPanelCircle *circle = group[first + column];
                CGFloat circleHeight = kSPKPanelCircleSide + kSPKPanelCircleLabelGap + [circle labelHeightForWidth:cell];
                if (circle != _moving)
                    circle.frame = CGRectMake(x + column * cell, y, cell, circleHeight);
                rowHeight = MAX(rowHeight, circleHeight);
            }
            y += rowHeight + kSPKPanelCircleRowGap;
        }
        height = MAX(height, y - kSPKPanelCircleRowGap + 8.0);
        x += columns * cell;
    }
    if (fabs(height - _height) > 0.5) {
        _height = height;
        [self invalidateIntrinsicContentSize];
    }
}

- (CGSize)intrinsicContentSize {
    return CGSizeMake(UIViewNoIntrinsicMetric, _height);
}

#pragma mark Moving a circle

- (NSUInteger)groupIndexOfCircle:(SPKPanelCircle *)circle {
    return [_groups indexOfObjectPassingTest:^BOOL(NSArray *group, __unused NSUInteger index, __unused BOOL *stop) {
        return [group containsObject:circle];
    }];
}

- (void)circleHeld:(UILongPressGestureRecognizer *)hold {
    SPKPanelCircle *circle = (SPKPanelCircle *)hold.view;
    NSUInteger groupIndex = [self groupIndexOfCircle:circle];
    if (groupIndex == NSNotFound)
        return;
    NSMutableArray<SPKPanelCircle *> *group = _groups[groupIndex];
    CGPoint finger = [hold locationInView:self];
    switch (hold.state) {
    case UIGestureRecognizerStateBegan:
        _moving = circle;
        _movingFrom = [group indexOfObject:circle];
        _movingGrip = CGPointMake(circle.center.x - finger.x, circle.center.y - finger.y);
        [circle setLifted:YES];
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
        break;
    case UIGestureRecognizerStateChanged:
        if (_moving != circle)
            return;
        circle.center = CGPointMake(finger.x + _movingGrip.x, finger.y + _movingGrip.y);
        [self makeRoomFor:circle inGroup:group count:SPKPanelMovableCount(_sections[groupIndex])];
        break;
    default:
        if (_moving != circle)
            return;
        _moving = nil;
        [circle setLifted:NO];
        [self slideIntoPlace];
        NSUInteger to = [group indexOfObject:circle];
        if (to != _movingFrom)
            SPKPanelMoveHandler(_sections[groupIndex])(_movingFrom, to);
        break;
    }
}

// The held circle takes the place of the one it is over.
- (void)makeRoomFor:(SPKPanelCircle *)circle inGroup:(NSMutableArray<SPKPanelCircle *> *)group count:(NSUInteger)count {
    for (NSUInteger index = 0; index < MIN(count, group.count); index++) {
        SPKPanelCircle *other = group[index];
        if (other == circle || !CGRectContainsPoint(other.frame, circle.center))
            continue;
        [group removeObject:circle];
        [group insertObject:circle atIndex:index];
        [[UISelectionFeedbackGenerator new] selectionChanged];
        [self slideIntoPlace];
        return;
    }
}

- (void)slideIntoPlace {
    [self setNeedsLayout];
    [UIView animateWithDuration:0.25
                          delay:0.0
                        options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
                         [self layoutIfNeeded];
                     }
                     completion:nil];
}

@end

#pragma mark - Row

// A plain row of the panel: a title, then a switch, a radio button, a stepper, a field or a
// value.
@interface SPKPanelRow : UIControl
@property (nonatomic, strong) SPKSetting *row;
@property (nonatomic, strong, nullable) UICommand *command;  // radio rows only
@property (nonatomic, strong, nullable) SPKSwitch *toggle;
@property (nonatomic, strong, nullable) UIStepper *stepper;
@property (nonatomic, strong, nullable) UITextField *field;
/// YES for a row that opens another screen.
@property (nonatomic, readonly) BOOL leadsElsewhere;
- (void)refreshAnimated:(BOOL)animated;
@end

@implementation SPKPanelRow {
    UIImageView *_icon;
    UILabel *_title;
    UILabel *_value;
    UIView *_radio;
    UIStackView *_stack;
}

- (instancetype)initWithRow:(SPKSetting *)row command:(UICommand *)command showsIcon:(BOOL)showsIcon {
    if ((self = [super initWithFrame:CGRectZero])) {
        _row = row;
        _command = command;
        _title = SPKPanelLabel(nil, 17.0, UIFontWeightRegular, [SPKUtils SPKColor_InstagramPrimaryText]);
        _title.numberOfLines = 2;
        _stack = [[UIStackView alloc] initWithArrangedSubviews:@[ _title ]];
        if (showsIcon) {
            _icon = [UIImageView new];
            _icon.contentMode = UIViewContentModeScaleAspectFit;
            [_icon.widthAnchor constraintEqualToConstant:kSPKPanelRowIconSide].active = YES;
            [_icon.heightAnchor constraintEqualToConstant:kSPKPanelRowIconSide].active = YES;
            [_stack insertArrangedSubview:_icon atIndex:0];
        }
        _stack.translatesAutoresizingMaskIntoConstraints = NO;
        _stack.alignment = UIStackViewAlignmentCenter;
        _stack.spacing = 12.0;
        [_title setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
        [_title setContentCompressionResistancePriority:UILayoutPriorityDefaultHigh forAxis:UILayoutConstraintAxisHorizontal];

        [self addTrailingViews];
        BOOL hasControl = _toggle || _stepper || _field;
        [self addSubview:_stack];
        [NSLayoutConstraint activateConstraints:@[
            [_stack.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:kSPKPanelSide + row.indentation],
            [_stack.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-kSPKPanelSide],
            [_stack.topAnchor constraintEqualToAnchor:self.topAnchor],
            [_stack.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [self.heightAnchor constraintGreaterThanOrEqualToConstant:kSPKPanelRowHeight]
        ]];
        self.isAccessibilityElement = !hasControl;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        [self refreshAnimated:NO];
    }
    return self;
}

- (void)addTrailingViews {
    if (self.command) {
        _radio = [UIView new];
        _radio.translatesAutoresizingMaskIntoConstraints = NO;
        _radio.layer.cornerRadius = kSPKPanelRadioSide / 2.0;
        [_radio.widthAnchor constraintEqualToConstant:kSPKPanelRadioSide].active = YES;
        [_radio.heightAnchor constraintEqualToConstant:kSPKPanelRadioSide].active = YES;
        [_stack addArrangedSubview:_radio];
        return;
    }
    if (self.row.type == SPKTableCellSwitch) {
        _toggle = [SPKSwitch new];
        [_stack addArrangedSubview:_toggle];
        return;
    }
    if (self.row.type == SPKTableCellTextField) {
        _field = [UITextField new];
        _field.placeholder = self.row.placeholder;
        _field.keyboardType = self.row.keyboardType;
        _field.returnKeyType = UIReturnKeyDone;
        _field.textAlignment = NSTextAlignmentRight;
        _field.font = SPKPanelFont(UIFontTextStyleBody, 17.0, UIFontWeightRegular);
        _field.textColor = [SPKUtils SPKColor_InstagramSecondaryText];
        [_field.widthAnchor constraintGreaterThanOrEqualToConstant:150.0].active = YES;
        [_stack addArrangedSubview:_field];
        return;
    }

    BOOL isStepper = self.row.type == SPKTableCellStepper;
    _value = SPKPanelLabel(nil, isStepper ? 17.0 : 14.0, isStepper ? UIFontWeightSemibold : UIFontWeightRegular,
                           isStepper ? [SPKUtils SPKColor_InstagramPrimaryText] : [SPKUtils SPKColor_InstagramSecondaryText]);
    [_value setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [_stack addArrangedSubview:_value];
    if (isStepper) {
        _stepper = [UIStepper new];
        _stepper.minimumValue = self.row.min;
        _stepper.maximumValue = self.row.max;
        _stepper.stepValue = self.row.step;
        [_stack addArrangedSubview:_stepper];
        return;
    }
    if (self.row.rounds.count > 0) {
        SPKSettingsRowControl *rounds = [[SPKSettingsRowControl alloc] initWithRow:self.row toggle:nil];
        [rounds.widthAnchor constraintEqualToConstant:CGRectGetWidth(rounds.bounds)].active = YES;
        [rounds.heightAnchor constraintEqualToConstant:CGRectGetHeight(rounds.bounds)].active = YES;
        [_stack addArrangedSubview:rounds];
    }
    if (self.leadsElsewhere && ![self.row.userInfo[@"hidesDisclosure"] boolValue]) {
        UIImageView *chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"
                                                                          withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13.0 weight:UIImageSymbolWeightSemibold]]];
        chevron.tintColor = [SPKUtils SPKColor_InstagramTertiaryText];
        [chevron setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [_stack addArrangedSubview:chevron];
    }
}

// Only the switch, the stepper and the field take touches of their own.
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    for (UIView *control in @[ _toggle ?: self, _stepper ?: self, _field ?: self ]) {
        if (control != self && [hit isDescendantOfView:control])
            return hit;
    }
    return hit ? self : nil;
}

- (BOOL)leadsElsewhere {
    return !self.command && (self.row.type == SPKTableCellNavigation || self.row.type == SPKTableCellButton);
}

- (void)refreshAnimated:(BOOL)animated {
    BOOL enabled = SPKSettingsRowEnabled(self.row) && (!self.command || SPKSettingsCommandIsAvailable(self.command));
    self.enabled = enabled;
    _stack.alpha = enabled ? 1.0 : 0.4;
    _toggle.enabled = enabled;
    _stepper.enabled = enabled;
    _field.enabled = enabled;
    _title.text = self.command ? self.command.title : self.row.title;
    _title.textColor = self.row.tintColor ?: [SPKUtils SPKColor_InstagramPrimaryText];
    _icon.image = [SPKSettingsRowIcon(self.row) imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    _icon.tintColor = _title.textColor;
    _value.text = self.row.type == SPKTableCellValue ? self.row.subtitle : SPKSettingsRowValue(self.row);
    self.accessibilityLabel = _title.text;
    self.accessibilityValue = _value.text;

    if (_stepper)
        _stepper.value = SPKSettingsStepperRowValue(self.row);
    if (_field && !_field.isEditing)
        _field.text = self.row.textValueProvider ? self.row.textValueProvider() : [SPKUtils getStringPref:self.row.defaultsKey];
    if (_toggle) {
        BOOL on = SPKSettingsSwitchRowIsOn(self.row);
        if (_toggle.isOn != on)
            [_toggle setOn:on animated:animated];
        _toggle.accessibilityLabel = _title.text;
    }
    if (_radio) {
        BOOL picked = SPKSettingsCommandIsPicked(self.row, self.command);
        self.accessibilityTraits = UIAccessibilityTraitButton | (picked ? UIAccessibilityTraitSelected : 0);
        [self applyRadioPicked:picked animated:animated];
    }
}

- (void)applyRadioPicked:(BOOL)picked animated:(BOOL)animated {
    UIColor *color = picked ? [SPKUtils SPKColor_InstagramPrimaryText] : [SPKUtils SPKColor_InstagramTertiaryText];
    CGFloat width = picked ? 7.5 : 1.5;
    if (animated && _radio.layer.borderWidth != width) {
        CABasicAnimation *grow = [CABasicAnimation animationWithKeyPath:@"borderWidth"];
        grow.fromValue = @(_radio.layer.borderWidth);
        grow.duration = 0.2;
        [_radio.layer addAnimation:grow forKey:@"spk_radio"];
    }
    _radio.layer.borderWidth = width;
    _radio.layer.borderColor = [color resolvedColorWithTraitCollection:self.traitCollection].CGColor;
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (_radio)
        [self applyRadioPicked:SPKSettingsCommandIsPicked(self.row, self.command) animated:NO];
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.backgroundColor = highlighted && (self.command || self.leadsElsewhere) ? [SPKUtils SPKColor_InstagramPressedBackground] : UIColor.clearColor;
}

@end

#pragma mark - Main button

@interface SPKPanelMainButton : UIView
@property (nonatomic, strong) SPKSetting *row;
- (instancetype)initWithRow:(SPKSetting *)row action:(void (^)(void))action;
- (void)refresh;
@end

@implementation SPKPanelMainButton {
    UIButton *_button;
}

- (instancetype)initWithRow:(SPKSetting *)row action:(void (^)(void))action {
    if ((self = [super initWithFrame:CGRectZero])) {
        _row = row;
        UIButtonConfiguration *configuration = [UIButtonConfiguration filledButtonConfiguration];
        configuration.title = row.title;
        configuration.baseBackgroundColor = [SPKUtils SPKColor_InstagramPrimaryText];
        configuration.baseForegroundColor = [SPKUtils SPKColor_InstagramBackground];
        configuration.background.cornerRadius = 12.0;
        configuration.cornerStyle = UIButtonConfigurationCornerStyleFixed;
        configuration.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id> *(NSDictionary<NSAttributedStringKey, id> *attributes) {
            NSMutableDictionary *bold = [attributes mutableCopy];
            bold[NSFontAttributeName] = SPKPanelFont(UIFontTextStyleBody, 16.0, UIFontWeightSemibold);
            return bold;
        };
        _button = [UIButton buttonWithConfiguration:configuration
                                      primaryAction:[UIAction actionWithHandler:^(__unused UIAction *tap) {
                                          action();
                                      }]];
        _button.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_button];
        [NSLayoutConstraint activateConstraints:@[
            [_button.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16.0],
            [_button.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-16.0],
            [_button.topAnchor constraintEqualToAnchor:self.topAnchor constant:12.0],
            [_button.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [_button.heightAnchor constraintEqualToConstant:46.0]
        ]];
        [self refresh];
    }
    return self;
}

- (void)refresh {
    _button.enabled = SPKSettingsRowEnabled(self.row);
}

@end

#pragma mark - Panel

@interface SPKSettingsPanelViewController () <UIAdaptivePresentationControllerDelegate, UITextFieldDelegate>
@property (nonatomic, copy) NSArray<NSDictionary *> * (^sectionsProvider)(void);
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UIStackView *stack;
/// What is drawn now. The panel is only built again when this changes.
@property (nonatomic, copy, nullable) NSArray<NSString *> *signature;
@property (nonatomic, assign) CGFloat measuredHeight;
@end

@implementation SPKSettingsPanelViewController

- (instancetype)initWithTitle:(NSString *)title sections:(NSArray<NSDictionary *> * (^)(void))sections {
    if ((self = [super init])) {
        self.title = title;
        _sectionsProvider = [sections copy];
    }
    return self;
}

- (void)setTitle:(NSString *)title {
    [super setTitle:title];
    self.titleLabel.text = title;
}

- (void)presentFromViewController:(UIViewController *)presenter {
    self.modalPresentationStyle = UIModalPresentationPageSheet;
    UISheetPresentationController *sheet = self.sheetPresentationController;
    sheet.prefersGrabberVisible = YES;
    sheet.preferredCornerRadius = kSPKPanelCornerRadius;
    if (@available(iOS 16.0, *)) {
        __weak typeof(self) weakSelf = self;
        sheet.detents = @[ [UISheetPresentationControllerDetent customDetentWithIdentifier:@"spk.panel.fitted"
                                                                                  resolver:^CGFloat(id<UISheetPresentationControllerDetentResolutionContext> context) {
                                                                                      CGFloat height = weakSelf.measuredHeight;
                                                                                      return height > 0.0 ? MIN(height, context.maximumDetentValue) : context.maximumDetentValue * 0.5;
                                                                                  }] ];
    } else {
        sheet.detents = @[ UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent ];
    }
    self.presentationController.delegate = self;

    // Laid out at its final width first, so the sheet opens at the right height.
    CGFloat width = CGRectGetWidth(presenter.view.window.bounds) ?: CGRectGetWidth(UIScreen.mainScreen.bounds);
    self.view.frame = CGRectMake(0.0, 0.0, width, 600.0);
    // Twice: the circles only know their height once they have a width.
    [self.view layoutIfNeeded];
    [self.view setNeedsLayout];
    [self.view layoutIfNeeded];
    [self measure];
    [presenter presentViewController:self animated:YES completion:nil];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SPKUtils SPKColor_InstagramBackground];

    UILabel *title = SPKPanelLabel(self.title, 16.0, UIFontWeightBold, [SPKUtils SPKColor_InstagramPrimaryText]);
    self.titleLabel = title;
    title.textAlignment = NSTextAlignmentCenter;
    title.accessibilityTraits = UIAccessibilityTraitHeader;
    UIView *line = [self hairline];

    self.scrollView = [UIScrollView new];
    self.scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    self.scrollView.alwaysBounceVertical = NO;
    self.scrollView.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    self.stack = [UIStackView new];
    self.stack.axis = UILayoutConstraintAxisVertical;
    self.stack.translatesAutoresizingMaskIntoConstraints = NO;

    [self.view addSubview:title];
    [self.view addSubview:line];
    [self.view addSubview:self.scrollView];
    [self.scrollView addSubview:self.stack];
    [NSLayoutConstraint activateConstraints:@[
        [title.topAnchor constraintEqualToAnchor:self.view.topAnchor constant:kSPKPanelTitleTop],
        [title.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:kSPKPanelSide],
        [title.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-kSPKPanelSide],
        [line.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:kSPKPanelTitleBottom],
        [line.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [line.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.scrollView.topAnchor constraintEqualToAnchor:line.bottomAnchor],
        [self.scrollView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.scrollView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.scrollView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [self.stack.topAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.topAnchor constant:6.0],
        [self.stack.bottomAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.bottomAnchor],
        [self.stack.leadingAnchor constraintEqualToAnchor:self.scrollView.frameLayoutGuide.leadingAnchor],
        [self.stack.trailingAnchor constraintEqualToAnchor:self.scrollView.frameLayoutGuide.trailingAnchor]
    ]];
    if ([self explanations].count > 0) {
        UIButton *info = SPKSettingsHelpButton(NO);
        [info addTarget:self action:@selector(infoTapped) forControlEvents:UIControlEventTouchUpInside];
        [self.view addSubview:info];
        [NSLayoutConstraint activateConstraints:@[
            [info.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-6.0],
            [info.centerYAnchor constraintEqualToAnchor:title.centerYAnchor]
        ]];
    }
    [self refresh];
}

- (NSArray<SPKSetting *> *)explanations {
    NSMutableArray<SPKSetting *> *rows = [NSMutableArray array];
    if (self.explainedRow.helpText.length > 0)
        [rows addObject:self.explainedRow];
    for (NSDictionary *section in self.sectionsProvider()) {
        for (SPKSetting *row in SPKSettingsHelpRowsInSection(section)) {
            if (row != self.explainedRow)
                [rows addObject:row];
        }
    }
    return rows;
}

- (void)infoTapped {
    [SPKSettingsHelpSheetViewController presentForSectionTitle:self.title rows:[self explanations] fromViewController:self];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    // Saves the field being edited.
    [self.view endEditing:YES];
    [[SPKNotificationCenter shared] updatePosition];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self measure];
    // A banner stays above the panel, whatever its height.
    [[SPKNotificationCenter shared] updatePosition];
}

// The sheet follows the height of its content.
- (void)measure {
    CGFloat content = self.scrollView.contentSize.height;
    if (content <= 0.0)
        return;
    CGFloat height = ceil(CGRectGetMinY(self.scrollView.frame) + content + kSPKPanelBottom);
    if (fabs(height - self.measuredHeight) < 0.5)
        return;
    self.measuredHeight = height;
    if (@available(iOS 16.0, *)) {
        if (self.presentingViewController) {
            [self.sheetPresentationController animateChanges:^{
                [self.sheetPresentationController invalidateDetents];
            }];
        }
    }
}

- (UIView *)hairline {
    UIView *line = [UIView new];
    line.translatesAutoresizingMaskIntoConstraints = NO;
    line.backgroundColor = [[SPKUtils SPKColor_InstagramSeparator] colorWithAlphaComponent:0.6];
    [line.heightAnchor constraintEqualToConstant:1.0].active = YES;
    return line;
}

#pragma mark Content

// Why a row cannot be used, when the reason is on another page.
static NSString *SPKPanelRowNote(SPKSetting *row) {
    if (row.requirementText.length == 0 || SPKSettingsRowEnabled(row))
        return nil;
    return [NSString stringWithFormat:@"%@ to use %@.", row.requirementText, row.title];
}

static NSString *SPKPanelRowSignature(SPKSetting *row) {
    return [NSString stringWithFormat:@"%ld|%@|%@|%@", (long)row.type, row.title, row.defaultsKey, SPKPanelRowNote(row)];
}

- (void)refresh {
    if (!self.isViewLoaded)
        return;
    NSMutableArray<NSDictionary *> *sections = [NSMutableArray array];
    NSMutableArray<NSString *> *signature = [NSMutableArray array];
    for (NSDictionary *section in self.sectionsProvider()) {
        NSArray<SPKSetting *> *rows = SPKSettingsVisibleRows(section[@"rows"]);
        if (rows.count == 0)
            continue;
        [sections addObject:section];
        [signature addObject:section[@"header"] ?: @""];
        for (SPKSetting *row in rows)
            [signature addObject:SPKPanelRowSignature(row)];
    }

    if ([signature isEqualToArray:self.signature]) {
        [self refreshInPlace:sections];
        return;
    }
    BOOL first = self.signature == nil;
    self.signature = signature;
    void (^build)(void) = ^{
        [self buildSections:sections];
    };
    if (first)
        build();
    else
        [UIView transitionWithView:self.stack duration:0.2 options:UIViewAnimationOptionTransitionCrossDissolve animations:build completion:nil];
}

// The same rows as before, read again. The rows can be new objects, in the same order.
- (void)refreshInPlace:(NSArray<NSDictionary *> *)sections {
    NSMutableArray<SPKSetting *> *rows = [NSMutableArray array];
    for (NSDictionary *section in sections)
        [rows addObjectsFromArray:SPKSettingsVisibleRows(section[@"rows"])];

    __block NSUInteger next = 0;
    __block SPKSetting *previous = nil;
    [UIView animateWithDuration:0.25
                          delay:0.0
         usingSpringWithDamping:0.7
          initialSpringVelocity:0.0
                        options:UIViewAnimationOptionAllowUserInteraction
                     animations:^{
                         for (UIView *view in self.stack.arrangedSubviews) {
                             if ([view isKindOfClass:[SPKPanelCirclesView class]]) {
                                 for (SPKPanelCircle *circle in ((SPKPanelCirclesView *)view).circles) {
                                     circle.row = rows[next++];
                                     [circle refresh];
                                 }
                             } else if ([view isKindOfClass:[SPKPanelRow class]]) {
                                 SPKPanelRow *line = (SPKPanelRow *)view;
                                 // The radio buttons of one menu share the same row.
                                 if (line.row != previous) {
                                     previous = line.row;
                                     line.row = rows[next++];
                                 } else {
                                     line.row = rows[next - 1];
                                 }
                                 [line refreshAnimated:YES];
                             } else if ([view isKindOfClass:[SPKPanelMainButton class]]) {
                                 ((SPKPanelMainButton *)view).row = rows[next++];
                                 [(SPKPanelMainButton *)view refresh];
                             }
                         }
                     }
                     completion:nil];
}

- (void)buildSections:(NSArray<NSDictionary *> *)sections {
    for (UIView *view in self.stack.arrangedSubviews)
        [view removeFromSuperview];

    NSMutableArray<NSDictionary *> *circles = [NSMutableArray array];
    __block NSUInteger circleCount = 0;
    void (^flushCircles)(void) = ^{
        if (circles.count > 0)
            [self addCircles:circles];
        [circles removeAllObjects];
        circleCount = 0;
    };
    for (NSDictionary *section in sections) {
        if (SPKPanelSectionIsCircles(section)) {
            NSUInteger count = SPKSettingsVisibleRows(section[@"rows"]).count;
            if (circleCount + count > kSPKPanelMaxCircles)
                flushCircles();
            circleCount += count;
            [circles addObject:section];
            continue;
        }
        flushCircles();
        BOOL showsIcons = SPKPanelSectionShowsIcons(section);
        if (showsIcons && self.stack.arrangedSubviews.count > 0)
            [self addLine];
        for (SPKSetting *row in SPKSettingsVisibleRows(section[@"rows"]))
            [self addRow:row showsIcon:showsIcons];
    }
    flushCircles();
}

- (void)addCircles:(NSArray<NSDictionary *> *)sections {
    SPKPanelCirclesView *view = [[SPKPanelCirclesView alloc] initWithSections:sections];
    for (SPKPanelCircle *circle in view.circles)
        [circle addTarget:self action:@selector(circleTapped:) forControlEvents:UIControlEventTouchUpInside];
    [self.stack addArrangedSubview:view];
    for (SPKPanelCircle *circle in view.circles)
        [self addNoteOfRow:circle.row];
}

- (void)addNoteOfRow:(SPKSetting *)row {
    NSString *text = SPKPanelRowNote(row);
    if (!text)
        return;
    UILabel *label = SPKPanelLabel(text, 13.5, UIFontWeightRegular, [SPKUtils SPKColor_InstagramSecondaryText]);
    label.numberOfLines = 0;
    UIStackView *note = [[UIStackView alloc] initWithArrangedSubviews:@[ label ]];
    note.layoutMarginsRelativeArrangement = YES;
    note.layoutMargins = UIEdgeInsetsMake(0.0, kSPKPanelSide, 8.0, kSPKPanelSide);
    [self.stack addArrangedSubview:note];
}

- (void)addRow:(SPKSetting *)row showsIcon:(BOOL)showsIcon {
    if (row.type == SPKTableCellMenu) {
        [self addChoicesOfRow:row];
        return;
    }
    if (row.prominent) {
        __weak typeof(self) weakSelf = self;
        [self.stack addArrangedSubview:[[SPKPanelMainButton alloc] initWithRow:row action:^{
            [weakSelf openRow:row];
        }]];
        return;
    }
    // A line between a list of choices and what follows it.
    SPKPanelRow *last = (SPKPanelRow *)self.stack.arrangedSubviews.lastObject;
    if ([last isKindOfClass:[SPKPanelRow class]] && last.command)
        [self addLine];

    SPKPanelRow *line = [[SPKPanelRow alloc] initWithRow:row command:nil showsIcon:showsIcon];
    [line.toggle addTarget:self action:@selector(toggleChanged:) forControlEvents:UIControlEventValueChanged];
    [line.stepper addTarget:self action:@selector(stepperChanged:) forControlEvents:UIControlEventValueChanged];
    line.field.delegate = self;
    [line addTarget:self action:@selector(rowTapped:) forControlEvents:UIControlEventTouchUpInside];
    [self.stack addArrangedSubview:line];
    [self addNoteOfRow:row];
}

- (void)addLine {
    UIView *line = [self hairline];
    UIView *before = self.stack.arrangedSubviews.lastObject;
    [self.stack setCustomSpacing:9.0 afterView:before];
    [self.stack addArrangedSubview:line];
    [self.stack setCustomSpacing:5.0 afterView:line];
}

- (void)addChoicesOfRow:(SPKSetting *)row {
    // The panel already says it when it has the same title.
    if (![row.title isEqualToString:self.title]) {
        if ([self.stack.arrangedSubviews.lastObject isKindOfClass:[SPKPanelRow class]])
            [self addLine];
        UILabel *label = SPKPanelGroupTitle(row.title);
        UIView *box = [UIView new];
        [box addSubview:label];
        [NSLayoutConstraint activateConstraints:@[
            [label.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:kSPKPanelSide],
            [label.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-kSPKPanelSide],
            [label.topAnchor constraintEqualToAnchor:box.topAnchor constant:9.0],
            [label.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-3.0]
        ]];
        [self.stack addArrangedSubview:box];
    }
    for (UICommand *command in SPKSettingsMenuCommands(row.baseMenu)) {
        SPKPanelRow *line = [[SPKPanelRow alloc] initWithRow:row command:command showsIcon:NO];
        [line addTarget:self action:@selector(choiceTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self.stack addArrangedSubview:line];
    }
}

#pragma mark Actions

- (void)circleTapped:(SPKPanelCircle *)sender {
    SPKSetting *row = sender.row;
    SPKPanelTapFeedback();
    [self.delegate panel:self setSwitchRow:row on:!SPKSettingsSwitchRowIsOn(row)];
    if (row.closesPanel)
        [self closeAfterPick];
}

- (void)choiceTapped:(SPKPanelRow *)sender {
    SPKSetting *row = sender.row;
    if (!SPKSettingsCommandIsPicked(row, sender.command)) {
        SPKPanelTapFeedback();
        [self.delegate panel:self pickCommand:sender.command ofRow:row];
    }
    if (row.closesPanel)
        [self closeAfterPick];
}

- (void)closeAfterPick {
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kSPKPanelPickedDelay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf closeThen:nil];
    });
}

static SPKPanelRow *SPKPanelRowAround(UIView *view) {
    while (view && ![view isKindOfClass:[SPKPanelRow class]])
        view = view.superview;
    return (SPKPanelRow *)view;
}

- (void)toggleChanged:(UISwitch *)sender {
    SPKSetting *row = SPKPanelRowAround(sender).row;
    [self.delegate panel:self setSwitchRow:row on:sender.isOn];
    if ([self.delegate respondsToSelector:@selector(panel:didToggleRow:on:)])
        [self.delegate panel:self didToggleRow:row on:sender.isOn];
}

- (void)stepperChanged:(UIStepper *)sender {
    [self.delegate panel:self setStepperRow:SPKPanelRowAround(sender).row value:sender.value];
}

// The whole row opens its page or its field. A switch only answers to a tap on the switch itself.
- (void)rowTapped:(SPKPanelRow *)sender {
    if (sender.leadsElsewhere)
        [self openRow:sender.row];
    else
        [sender.field becomeFirstResponder];
}

- (void)closeThen:(void (^)(void))next {
    if (self.isBeingDismissed)
        return;
    id<SPKSettingsPanelDelegate> delegate = self.delegate;
    [self dismissViewControllerAnimated:YES completion:^{
        [delegate panelDidClose:self];
        if (next)
            next();
    }];
}

// The page behind opens the next screen, so the panel closes first.
- (void)openRow:(SPKSetting *)row {
    id<SPKSettingsPanelDelegate> delegate = self.delegate;
    if (row.keepsPanel) {
        [delegate panel:self openRow:row];
        return;
    }
    [self closeThen:^{
        [delegate panel:self openRow:row];
    }];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

- (void)textFieldDidEndEditing:(UITextField *)textField {
    NSString *text = [textField.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    [self.delegate panel:self setText:text ?: @"" ofRow:SPKPanelRowAround(textField).row];
}

- (void)presentationControllerDidDismiss:(UIPresentationController *)presentationController {
    [self.delegate panelDidClose:self];
}

@end
