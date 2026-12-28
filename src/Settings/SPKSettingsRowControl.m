#import "SPKSettingsRowControl.h"

#import "../Utils.h"
#import "SPKSettingsRowState.h"

static CGFloat const kSPKRoundSide = 32.0;
static CGFloat const kSPKRoundOverlap = 9.0;
static CGFloat const kSPKRoundBorder = 2.0;
static CGFloat const kSPKRoundIconSide = 17.0;
static CGFloat const kSPKRoundsToSwitch = 15.0;
// The ⓘ has its own margin, so it ends up as far from the switch as the rounds.
static CGFloat const kSPKHelpToSwitch = 3.0;

// Halfway to the color of the page, and opaque, since the rounds overlap.
static UIColor *SPKRoundPaleColor(void) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        CGFloat page[4] = {0.0}, full[4] = {0.0};
        [[[SPKUtils SPKColor_InstagramBackground] resolvedColorWithTraitCollection:traits] getRed:&page[0] green:&page[1] blue:&page[2] alpha:&page[3]];
        [[[SPKUtils SPKColor_InstagramSecondaryBackground] resolvedColorWithTraitCollection:traits] getRed:&full[0] green:&full[1] blue:&full[2] alpha:&full[3]];
        return [UIColor colorWithRed:(page[0] + full[0]) / 2.0 green:(page[1] + full[1]) / 2.0 blue:(page[2] + full[2]) / 2.0 alpha:1.0];
    }];
}

#pragma mark - Round

@interface SPKSettingsRound : UIView
- (instancetype)initWithRow:(nullable SPKSetting *)row owner:(SPKSetting *)owner;
- (void)refresh;
@end

@implementation SPKSettingsRound {
    SPKSetting *_row;    // nil for •••
    SPKSetting *_owner;
    UIImageView *_icon;
}

- (instancetype)initWithRow:(SPKSetting *)row owner:(SPKSetting *)owner {
    if ((self = [super initWithFrame:CGRectMake(0.0, 0.0, kSPKRoundSide, kSPKRoundSide)])) {
        _row = row;
        _owner = owner;
        self.layer.cornerRadius = kSPKRoundSide / 2.0;
        self.layer.borderWidth = kSPKRoundBorder;
        CGFloat inset = (kSPKRoundSide - kSPKRoundIconSide) / 2.0;
        _icon = [[UIImageView alloc] initWithFrame:CGRectInset(self.bounds, inset, inset)];
        _icon.contentMode = UIViewContentModeScaleAspectFit;
        [self addSubview:_icon];
        [self applyBorderColor];
    }
    return self;
}

// The border is the color of the page, so each round looks cut out of the one before it.
- (void)applyBorderColor {
    self.layer.borderColor = [[SPKUtils SPKColor_InstagramBackground] resolvedColorWithTraitCollection:self.traitCollection].CGColor;
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self applyBorderColor];
}

- (BOOL)isOn {
    SPKSetting *source = _row ?: (_owner.type == SPKTableCellGroup ? _owner : nil);
    BOOL isSwitch = source.type == SPKTableCellSwitch || source.type == SPKTableCellGroup;
    return !isSwitch || SPKSettingsSwitchRowIsOn(source);
}

- (void)refresh {
    BOOL on = [self isOn];
    UIImage *icon = _row ? SPKSettingsRowIcon(_row)
                         : [UIImage systemImageNamed:@"ellipsis" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:14.0 weight:UIImageSymbolWeightSemibold]];
    _icon.image = [icon imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    _icon.tintColor = on ? [SPKUtils SPKColor_InstagramPrimaryText] : [[SPKUtils SPKColor_InstagramSecondaryText] colorWithAlphaComponent:0.45];
    self.backgroundColor = on ? [SPKUtils SPKColor_InstagramSecondaryBackground] : SPKRoundPaleColor();
}

@end

#pragma mark - Rounds

@interface SPKSettingsRoundsView : UIView
@property (nonatomic, readonly) NSUInteger count;
@end

@implementation SPKSettingsRoundsView {
    NSArray<SPKSettingsRound *> *_rounds;
}

+ (NSArray<SPKSetting *> *)optionsOfRow:(SPKSetting *)row {
    return SPKSettingsVisibleRows(row.type == SPKTableCellGroup ? row.choices : row.rounds);
}

// ••• stands for every option after the first.
+ (BOOL)rowHasMoreRound:(SPKSetting *)row {
    return [self optionsOfRow:row].count > 1 || (row.hasMoreRound && SPKSettingsRowOpensPanel(row));
}

+ (NSUInteger)countForRow:(SPKSetting *)row {
    return MIN([self optionsOfRow:row].count, 1) + ([self rowHasMoreRound:row] ? 1 : 0);
}

- (NSUInteger)count {
    return _rounds.count;
}

- (instancetype)initWithRow:(SPKSetting *)row {
    if ((self = [super initWithFrame:CGRectZero])) {
        NSMutableArray<SPKSettingsRound *> *rounds = [NSMutableArray array];
        SPKSetting *first = [SPKSettingsRoundsView optionsOfRow:row].firstObject;
        if (first)
            [rounds addObject:[[SPKSettingsRound alloc] initWithRow:first owner:row]];
        if ([SPKSettingsRoundsView rowHasMoreRound:row])
            [rounds addObject:[[SPKSettingsRound alloc] initWithRow:nil owner:row]];
        _rounds = [rounds copy];

        CGFloat step = kSPKRoundSide - kSPKRoundOverlap;
        [_rounds enumerateObjectsUsingBlock:^(SPKSettingsRound *round, NSUInteger index, __unused BOOL *stop) {
            round.frame = CGRectMake(index * step, 0.0, kSPKRoundSide, kSPKRoundSide);
            [self addSubview:round];
        }];
        self.frame = CGRectMake(0.0, 0.0, _rounds.count > 0 ? (_rounds.count - 1) * step + kSPKRoundSide : 0.0, kSPKRoundSide);
        self.userInteractionEnabled = NO;
        [self refreshAnimated:NO];
    }
    return self;
}

- (void)refreshAnimated:(BOOL)animated {
    [UIView animateWithDuration:animated ? 0.25 : 0.0 animations:^{
        for (SPKSettingsRound *round in self->_rounds)
            [round refresh];
    }];
}

@end

#pragma mark - Row control

@implementation SPKSettingsRowControl {
    SPKSetting *_row;
    SPKSettingsRoundsView *_rounds;
    UIButton *_helpButton;
}

- (instancetype)initWithRow:(SPKSetting *)row toggle:(UISwitch *)toggle {
    return [self initWithRow:row toggle:toggle helpButton:nil];
}

- (instancetype)initWithRow:(SPKSetting *)row toggle:(UISwitch *)toggle helpButton:(UIButton *)helpButton {
    if ((self = [super initWithFrame:CGRectZero])) {
        _row = row;
        _toggle = toggle;
        _helpButton = helpButton;
        if (toggle)
            [self addSubview:toggle];
        if (helpButton) {
            helpButton.translatesAutoresizingMaskIntoConstraints = YES;
            [helpButton sizeToFit];
            [self addSubview:helpButton];
        }
        [self rebuildRounds];
    }
    return self;
}

- (void)rebuildRounds {
    [_rounds removeFromSuperview];
    _rounds = [[SPKSettingsRoundsView alloc] initWithRow:_row];
    [self addSubview:_rounds];

    CGSize toggleSize = _toggle.bounds.size;
    CGFloat roundsWidth = CGRectGetWidth(_rounds.bounds);
    CGFloat gap = _toggle && roundsWidth > 0.0 ? kSPKRoundsToSwitch : 0.0;
    CGSize helpSize = _helpButton.bounds.size;
    CGFloat helpWidth = _helpButton ? helpSize.width + kSPKHelpToSwitch : 0.0;
    CGFloat height = MAX(MAX(kSPKRoundSide, toggleSize.height), helpSize.height);
    CGRect bounds = self.bounds;
    bounds.size = CGSizeMake(roundsWidth + gap + helpWidth + toggleSize.width, height);
    self.bounds = bounds;
    _rounds.center = CGPointMake(roundsWidth / 2.0, height / 2.0);
    _helpButton.center = CGPointMake(roundsWidth + gap + helpSize.width / 2.0, height / 2.0);
    _toggle.center = CGPointMake(roundsWidth + gap + helpWidth + toggleSize.width / 2.0, height / 2.0);
}

- (void)refreshAnimated:(BOOL)animated {
    // Turning the switch on can bring options, and their rounds with them.
    if (_rounds.count != [SPKSettingsRoundsView countForRow:_row]) {
        [UIView performWithoutAnimation:^{
            [self rebuildRounds];
            [self.superview setNeedsLayout];
            [self.superview layoutIfNeeded];
        }];
        if (animated) {
            _rounds.alpha = 0.0;
            [UIView animateWithDuration:0.25 animations:^{
                self->_rounds.alpha = 1.0;
            }];
        }
    }
    [_rounds refreshAnimated:animated];
    BOOL on = SPKSettingsSwitchRowIsOn(_row);
    if (_toggle && _toggle.isOn != on)
        [_toggle setOn:on animated:animated];
}

@end
