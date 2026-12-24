#import "SPKChipBar.h"
#import "../../AssetUtils.h"
#import "../../Utils.h"
#import "SPKChipGlass.h"

@interface SPKChipBar ()
@property (nonatomic, strong) UIScrollView *scroll;
@property (nonatomic, strong) UIStackView *stack;
@property (nonatomic, strong) NSArray<UIButton *> *chips;
@property (nonatomic, copy) NSArray<NSString *> *symbols;
@property (nonatomic, copy) NSArray<NSString *> *selectedSymbols;
@property (nonatomic, strong) NSLayoutConstraint *fitWidthConstraint;
@end

@implementation SPKChipBar

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self)
        return self;
    self.backgroundColor = [UIColor clearColor];

    _scroll = [UIScrollView new];
    _scroll.translatesAutoresizingMaskIntoConstraints = NO;
    _scroll.showsHorizontalScrollIndicator = NO;
    _scroll.showsVerticalScrollIndicator = NO;
    _scroll.contentInset = UIEdgeInsetsMake(0, 14, 0, 14);
    [self addSubview:_scroll];

    _stack = [UIStackView new];
    _stack.translatesAutoresizingMaskIntoConstraints = NO;
    _stack.axis = UILayoutConstraintAxisHorizontal;
    _stack.spacing = 8;
    _stack.alignment = UIStackViewAlignmentCenter;
    [_scroll addSubview:_stack];

    [NSLayoutConstraint activateConstraints:@[
        [_scroll.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [_scroll.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [_scroll.topAnchor constraintEqualToAnchor:self.topAnchor],
        [_scroll.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [_stack.leadingAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.leadingAnchor],
        [_stack.trailingAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.trailingAnchor],
        [_stack.topAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.topAnchor
                                         constant:6],
        [_stack.bottomAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.bottomAnchor
                                            constant:-6],
        [_stack.heightAnchor constraintEqualToAnchor:_scroll.frameLayoutGuide.heightAnchor
                                            constant:-12],
    ]];
    return self;
}

- (CGSize)intrinsicContentSize {
    return CGSizeMake(UIViewNoIntrinsicMetric, 50);
}

- (void)ensureFitWidthConstraint {
    if (!self.fitWidthConstraint) {
        // Uses the whole width.
        self.fitWidthConstraint = [self.stack.widthAnchor
            constraintEqualToAnchor:self.scroll.frameLayoutGuide.widthAnchor
                           constant:-(self.scroll.contentInset.left + self.scroll.contentInset.right)];
    }
}

- (void)setDistributesToFit:(BOOL)distributesToFit {
    _distributesToFit = distributesToFit;
    self.scroll.scrollEnabled = !distributesToFit;
    self.stack.distribution = distributesToFit ? UIStackViewDistributionFillEqually : UIStackViewDistributionFill;
    [self ensureFitWidthConstraint];
    self.fitWidthConstraint.active = distributesToFit;
}

// A long title becomes smaller, not the others.
- (CGFloat)chipFontSize {
    return 13.0;
}
- (CGFloat)chipIconPointSize {
    return 14.0;
}

- (void)setItems:(NSArray<NSString *> *)titles symbols:(NSArray<NSString *> *)symbols {
    [self setItems:titles symbols:symbols selectedSymbols:nil];
}

- (void)setItems:(NSArray<NSString *> *)titles
            symbols:(NSArray<NSString *> *)symbols
    selectedSymbols:(NSArray<NSString *> *)selectedSymbols {
    self.symbols = symbols;
    self.selectedSymbols = selectedSymbols;
    for (UIView *v in self.stack.arrangedSubviews) {
        [self.stack removeArrangedSubview:v];
        [v removeFromSuperview];
    }
    NSMutableArray<UIButton *> *chips = [NSMutableArray arrayWithCapacity:titles.count];
    for (NSInteger i = 0; i < (NSInteger)titles.count; i++) {
        NSString *sym = (i < (NSInteger)symbols.count) ? symbols[i] : nil;
        UIButton *c = [UIButton buttonWithType:UIButtonTypeSystem];
        c.titleLabel.font = [UIFont systemFontOfSize:[self chipFontSize] weight:UIFontWeightSemibold];
        // A smaller text rather than a cut one.
        c.titleLabel.adjustsFontSizeToFitWidth = self.distributesToFit;
        c.titleLabel.minimumScaleFactor = self.distributesToFit ? 0.7 : 1.0;
        c.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [c setTitle:titles[i] forState:UIControlStateNormal];
        if (sym.length) {
            UIImage *image = [SPKAssetUtils instagramIconNamed:sym pointSize:[self chipIconPointSize] renderingMode:UIImageRenderingModeAlwaysTemplate];
            [c setImage:image forState:UIControlStateNormal];
            c.imageView.contentMode = UIViewContentModeScaleAspectFit;
            // The same space on both sides.
            c.titleEdgeInsets = UIEdgeInsetsMake(0, 6, 0, -6);
            c.contentEdgeInsets = UIEdgeInsetsMake(7, 12, 7, 18);
        } else {
            c.contentEdgeInsets = UIEdgeInsetsMake(7, 12, 7, 12);
        }
        c.layer.cornerRadius = 15.0;
        c.tag = i;
        [c addTarget:self action:@selector(chipTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self.stack addArrangedSubview:c];
        [chips addObject:c];
    }
    self.chips = chips;
    if (self.selectedIndex < 0 || self.selectedIndex >= (NSInteger)self.chips.count)
        _selectedIndex = 0;
    [self refreshSelection];
}

- (void)setSelectedIndex:(NSInteger)selectedIndex {
    if (_selectedIndex == selectedIndex)
        return;
    _selectedIndex = selectedIndex;
    [self refreshSelection];
}

- (void)refreshSelection {
    for (NSInteger i = 0; i < (NSInteger)self.chips.count; i++) {
        UIButton *chip = self.chips[i];
        BOOL selected = i == self.selectedIndex;
        // A filled icon when chosen.
        NSString *baseSym = (i < (NSInteger)self.symbols.count) ? self.symbols[i] : nil;
        NSString *selSym = (selected && i < (NSInteger)self.selectedSymbols.count) ? self.selectedSymbols[i] : nil;
        NSString *sym = selSym.length ? selSym : baseSym;
        if (sym.length) {
            UIImage *image = [SPKAssetUtils instagramIconNamed:sym pointSize:[self chipIconPointSize] renderingMode:UIImageRenderingModeAlwaysTemplate];
            [chip setImage:image forState:UIControlStateNormal];
        }
        // After the icon, which the glass uses.
        if (!SPKChipApplyGlass(chip, selected, chip.layer.cornerRadius, [SPKUtils SPKColor_InstagramPrimaryText])) {
            chip.backgroundColor = selected ? [SPKUtils SPKColor_InstagramPrimaryText] : [SPKUtils SPKColor_InstagramSecondaryBackground];
            chip.tintColor = selected ? [SPKUtils SPKColor_InstagramBackground] : [SPKUtils SPKColor_InstagramPrimaryText];
            [chip setTitleColor:(selected ? [SPKUtils SPKColor_InstagramBackground] : [SPKUtils SPKColor_InstagramPrimaryText]) forState:UIControlStateNormal];
        }
    }
}

- (void)chipTapped:(UIButton *)chip {
    if (self.selectedIndex == chip.tag)
        return;
    self.selectedIndex = chip.tag;
    if ([self.delegate respondsToSelector:@selector(chipBar:didSelectIndex:)])
        [self.delegate chipBar:self didSelectIndex:chip.tag];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
}

@end
