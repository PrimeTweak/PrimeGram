#import "SPKSettingsFooterView.h"

#import "../Tweak.h"

// Shared by the Prime tweaks: the height of the link, the middle of its line, and the space
// around the name and the credit.
static CGFloat const kSPKFooterLinkHeight = 44.0;
static CGFloat const kSPKFooterLinkCenter = 25.0;
static CGFloat const kSPKFooterGap = 8.0;
static CGFloat const kSPKFooterNameHeight = 17.0;
static CGFloat const kSPKFooterCreditHeight = 15.0;
static CGFloat const kSPKFooterBottom = 24.0;
static CGFloat const kSPKFooterMargin = 14.0;
// Where the rows above have the middle of their icon, and the start of their title.
static CGFloat const kSPKFooterIconCenter = 28.0;
static CGFloat const kSPKFooterTitleStart = 55.0;

@interface SPKSettingsFooterLink : UIControl
@end

@implementation SPKSettingsFooterLink

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.5 : 1.0;
}

@end

@interface SPKSettingsFooterView ()
@property (nonatomic, strong) UIImageView *linkIcon;
@property (nonatomic, strong) UILabel *linkTitle;
@property (nonatomic, strong) UILabel *name;
@property (nonatomic, strong) UILabel *credit;
@end

@implementation SPKSettingsFooterView

static UILabel *SPKFooterLabel(NSString *text, UIFont *font, NSTextAlignment alignment) {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = font;
    label.textColor = [UIColor tertiaryLabelColor];
    label.textAlignment = alignment;
    // A narrow iPhone shrinks the text a little instead of cutting it.
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = 0.8;
    return label;
}

- (instancetype)initWithFrame:(CGRect)frame {
    frame.size.height = kSPKFooterLinkHeight + kSPKFooterGap + kSPKFooterNameHeight + kSPKFooterCreditHeight + kSPKFooterBottom;
    self = [super initWithFrame:frame];
    if (!self)
        return nil;

    UIImageSymbolConfiguration *size = [UIImageSymbolConfiguration configurationWithPointSize:15.0 weight:UIImageSymbolWeightRegular];
    _linkIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"info.circle" withConfiguration:size]];
    _linkIcon.tintColor = [UIColor tertiaryLabelColor];
    _linkTitle = SPKFooterLabel(@"How it works", [UIFont systemFontOfSize:15.0], NSTextAlignmentNatural);
    _howItWorks = [SPKSettingsFooterLink new];
    [_howItWorks addSubview:_linkIcon];
    [_howItWorks addSubview:_linkTitle];
    _howItWorks.isAccessibilityElement = YES;
    _howItWorks.accessibilityLabel = _linkTitle.text;
    _howItWorks.accessibilityTraits = UIAccessibilityTraitButton;

    NSString *version = [SPKVersionString stringByTrimmingCharactersInSet:NSCharacterSet.letterCharacterSet];
    _name = SPKFooterLabel([@"PrimeGram " stringByAppendingString:version],
                           [UIFont systemFontOfSize:14.0 weight:UIFontWeightSemibold], NSTextAlignmentCenter);
    _credit = SPKFooterLabel(@"Based on Sparkle — original work by @efibalogh", [UIFont systemFontOfSize:12.0], NSTextAlignmentCenter);
    for (UIView *part in @[ _howItWorks, _name, _credit ])
        [self addSubview:part];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.bounds);
    CGFloat room = MAX(0.0, width - 2.0 * kSPKFooterMargin);
    self.howItWorks.frame = CGRectMake(0.0, 0.0, width, kSPKFooterLinkHeight);
    CGSize icon = self.linkIcon.image.size;
    self.linkIcon.frame = CGRectMake(kSPKFooterIconCenter - icon.width / 2.0, kSPKFooterLinkCenter - icon.height / 2.0, icon.width, icon.height);
    CGFloat titleHeight = ceil(self.linkTitle.font.lineHeight);
    self.linkTitle.frame = CGRectMake(kSPKFooterTitleStart, kSPKFooterLinkCenter - titleHeight / 2.0,
                                      MAX(0.0, width - kSPKFooterTitleStart - kSPKFooterMargin), titleHeight);
    self.name.frame = CGRectMake(kSPKFooterMargin, kSPKFooterLinkHeight + kSPKFooterGap, room, kSPKFooterNameHeight);
    self.credit.frame = CGRectMake(kSPKFooterMargin, CGRectGetMaxY(self.name.frame), room, kSPKFooterCreditHeight);
}

@end
