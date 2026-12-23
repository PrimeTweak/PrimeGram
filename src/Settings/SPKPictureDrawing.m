#import "SPKPictureDrawing.h"

#import "../AssetUtils.h"
#import "../Shared/Avatars/SPKAvatarCache.h"
#import "../Shared/MediaPreview/SPKMediaCacheManager.h"
#import "../Shared/MediaPreview/SPKMediaItem.h"
#import "../Utils.h"

CGFloat const SPKPictureFree = NAN;

static CGFloat const kSPKPictureButtonMinWidth = 48.0;
static CGFloat const kSPKPictureOverlayButtonSide = 44.0;
static CGFloat const kSPKPictureGridGap = 1.5;
static NSUInteger const kSPKPictureGridColumns = 3;

#pragma mark - Photos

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

- (instancetype)initWithSample:(UIImage *)sample {
    if ((self = [self initWithFrame:CGRectZero]))
        self.image = sample;
    return self;
}

- (instancetype)initWithPost:(SPKPicturePost *)post {
    if (!post.photoURL)
        return [self initWithSample:post.samplePhoto];
    if ((self = [self initWithFrame:CGRectZero])) {
        __weak typeof(self) weakSelf = self;
        [[SPKMediaCacheManager sharedManager] loadImageForItem:[SPKMediaItem itemWithFileURL:post.photoURL]
                                                    completion:^(UIImage *image, __unused NSError *error) {
                                                        [weakSelf reveal:image ?: post.samplePhoto];
                                                    }];
    }
    return self;
}

- (instancetype)initWithAvatarOfPerson:(SPKPicturePerson *)person {
    if (person.pk.length == 0)
        return [self initWithSample:person.sample];
    if ((self = [self initWithSample:[[SPKAvatarCache shared] cachedImageForPK:person.pk]]) && !self.image) {
        __weak typeof(self) weakSelf = self;
        [[SPKAvatarCache shared] avatarForPK:person.pk
                                   urlString:person.avatarURL
                                  completion:^(UIImage *image) {
                                      [weakSelf reveal:image ?: person.sample];
                                  }];
    }
    return self;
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

@implementation SPKPictureGridView {
    NSArray<SPKPicturePhotoView *> *_photos;
}

- (instancetype)initWithPosts:(NSArray<SPKPicturePost *> *)posts {
    if ((self = [super initWithFrame:CGRectZero])) {
        NSMutableArray<SPKPicturePhotoView *> *photos = [NSMutableArray array];
        for (SPKPicturePost *post in posts) {
            SPKPicturePhotoView *photo = [[SPKPicturePhotoView alloc] initWithPost:post];
            [self addSubview:photo];
            [photos addObject:photo];
        }
        _photos = photos;
    }
    return self;
}

- (void)setSquare:(BOOL)square {
    if (_square == square)
        return;
    _square = square;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = (CGRectGetWidth(self.bounds) - (kSPKPictureGridColumns - 1) * kSPKPictureGridGap) / kSPKPictureGridColumns;
    // Instagram's tiles are 3:4 unless the square grid is on.
    CGFloat height = self.square ? width : width * 4.0 / 3.0;
    [_photos enumerateObjectsUsingBlock:^(SPKPicturePhotoView *photo, NSUInteger index, __unused BOOL *stop) {
        photo.frame = CGRectMake((index % kSPKPictureGridColumns) * (width + kSPKPictureGridGap),
                                 (index / kSPKPictureGridColumns) * (height + kSPKPictureGridGap), width, height);
    }];
}

@end

@implementation SPKPictureShadeView

+ (Class)layerClass {
    return [CAGradientLayer class];
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO;
        CAGradientLayer *gradient = (CAGradientLayer *)self.layer;
        UIColor *black = UIColor.blackColor;
        gradient.colors = @[
            (id)[black colorWithAlphaComponent:0.45].CGColor, (id)[black colorWithAlphaComponent:0.0].CGColor,
            (id)[black colorWithAlphaComponent:0.0].CGColor, (id)[black colorWithAlphaComponent:0.5].CGColor
        ];
        gradient.locations = @[ @0.0, @0.22, @0.62, @1.0 ];
    }
    return self;
}

@end

#pragma mark - Placing

void SPKPicturePlace(UIView *view, UIView *host, CGFloat top, CGFloat leading, CGFloat bottom, CGFloat trailing) {
    view.translatesAutoresizingMaskIntoConstraints = NO;
    [host addSubview:view];
    if (!isnan(top))
        [view.topAnchor constraintEqualToAnchor:host.topAnchor constant:top].active = YES;
    if (!isnan(leading))
        [view.leadingAnchor constraintEqualToAnchor:host.leadingAnchor constant:leading].active = YES;
    if (!isnan(bottom))
        [view.bottomAnchor constraintEqualToAnchor:host.bottomAnchor constant:-bottom].active = YES;
    if (!isnan(trailing))
        [view.trailingAnchor constraintEqualToAnchor:host.trailingAnchor constant:-trailing].active = YES;
}

void SPKPictureSize(UIView *view, CGFloat width, CGFloat height) {
    view.translatesAutoresizingMaskIntoConstraints = NO;
    if (!isnan(width))
        [view.widthAnchor constraintEqualToConstant:width].active = YES;
    if (!isnan(height))
        [view.heightAnchor constraintEqualToConstant:height].active = YES;
}

UIStackView *SPKPictureRow(NSArray<UIView *> *views, CGFloat spacing) {
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:views];
    row.alignment = UIStackViewAlignmentCenter;
    row.spacing = spacing;
    return row;
}

UIStackView *SPKPictureColumn(NSArray<UIView *> *views, CGFloat spacing, UIStackViewAlignment alignment) {
    UIStackView *column = [[UIStackView alloc] initWithArrangedSubviews:views];
    column.axis = UILayoutConstraintAxisVertical;
    column.alignment = alignment;
    column.spacing = spacing;
    return column;
}

UIStackView *SPKPictureInset(UIStackView *row, CGFloat height, CGFloat top, CGFloat side, CGFloat bottom) {
    row.layoutMarginsRelativeArrangement = YES;
    row.insetsLayoutMarginsFromSafeArea = NO;
    row.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(top, side, bottom, side);
    [row.heightAnchor constraintEqualToConstant:height].active = YES;
    return row;
}

UIView *SPKPictureSpacer(void) {
    UIView *spacer = [UIView new];
    [spacer setContentHuggingPriority:1.0 forAxis:UILayoutConstraintAxisHorizontal];
    return spacer;
}

#pragma mark - Pieces

static UIImageView *SPKPictureGlyph(UIImage *image, CGFloat side) {
    UIImageView *icon = [[UIImageView alloc] initWithImage:image];
    icon.contentMode = UIViewContentModeScaleAspectFit;
    icon.tintColor = [SPKUtils SPKColor_InstagramPrimaryText];
    SPKPictureSize(icon, side, side);
    return icon;
}

UIImageView *SPKPictureIcon(NSString *iconName, CGFloat side) {
    return SPKPictureGlyph([SPKAssetUtils instagramIconNamed:iconName pointSize:side renderingMode:UIImageRenderingModeAlwaysTemplate], side);
}

UIImageView *SPKPictureSymbol(NSString *symbolName, CGFloat side) {
    UIImageSymbolConfiguration *configuration = [UIImageSymbolConfiguration configurationWithPointSize:side weight:UIImageSymbolWeightRegular];
    return SPKPictureGlyph([UIImage systemImageNamed:symbolName withConfiguration:configuration], side);
}

UILabel *SPKPictureLabel(NSString *text, UIFont *font, UIColor *color) {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = font;
    label.textColor = color;
    // Just under required: a label pinned to both sides of its host still stretches.
    [label setContentHuggingPriority:UILayoutPriorityRequired - 1.0 forAxis:UILayoutConstraintAxisHorizontal];
    return label;
}

UIFont *SPKPictureNameFont(void) {
    return [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold];
}

UIView *SPKPictureAvatar(SPKPicturePerson *person, CGFloat side) {
    SPKPicturePhotoView *avatar = [[SPKPicturePhotoView alloc] initWithAvatarOfPerson:person];
    avatar.layer.cornerRadius = side / 2.0;
    SPKPictureSize(avatar, side, side);
    return avatar;
}

UIStackView *SPKPictureNames(NSString *name, NSString *detail) {
    NSMutableArray<UIView *> *lines = [NSMutableArray arrayWithObject:SPKPictureLabel(name, SPKPictureNameFont(), [SPKUtils SPKColor_InstagramPrimaryText])];
    if (detail.length > 0)
        [lines addObject:SPKPictureLabel(detail, [UIFont systemFontOfSize:12.0], [SPKUtils SPKColor_InstagramSecondaryText])];
    return SPKPictureColumn(lines, 0.0, UIStackViewAlignmentLeading);
}

UIStackView *SPKPicturePersonRow(SPKPicturePerson *person, NSString *name, NSString *detail, UIView *trailing, CGFloat avatarSide, CGFloat top, CGFloat side, CGFloat bottom) {
    UIStackView *row = SPKPictureRow(@[ SPKPictureAvatar(person, avatarSide), SPKPictureNames(name, detail), SPKPictureSpacer(), trailing ], 10.0);
    [trailing setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    return SPKPictureInset(row, top + avatarSide + bottom, top, side, bottom);
}

// `views` in the middle of `area`, which hugs them down to a smallest width.
static UIView *SPKPictureHug(UIView *area, NSArray<UIView *> *views, CGFloat minWidth, CGFloat height, CGFloat margin) {
    UIStackView *row = SPKPictureRow(views, 5.0);
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [area addSubview:row];
    NSLayoutConstraint *hug = [area.widthAnchor constraintEqualToAnchor:row.widthAnchor constant:margin];
    hug.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        [area.heightAnchor constraintEqualToConstant:height],
        [area.widthAnchor constraintGreaterThanOrEqualToConstant:minWidth],
        [area.widthAnchor constraintGreaterThanOrEqualToAnchor:row.widthAnchor constant:margin],
        hug,
        [row.centerXAnchor constraintEqualToAnchor:area.centerXAnchor],
        [row.centerYAnchor constraintEqualToAnchor:area.centerYAnchor],
    ]];
    return area;
}

UIView *SPKPictureButtonArea(NSArray<UIView *> *views, CGFloat height) {
    return SPKPictureHug([UIView new], views, kSPKPictureButtonMinWidth, height, 14.0);
}

UIView *SPKPictureOverlayButton(NSArray<UIView *> *views) {
    UIView *button = [UIView new];
    button.backgroundColor = [UIColor colorWithRed:0.08 green:0.06 blue:0.09 alpha:0.6];
    button.layer.cornerRadius = kSPKPictureOverlayButtonSide / 2.0;
    return SPKPictureWhite(SPKPictureHug(button, views, kSPKPictureOverlayButtonSide, kSPKPictureOverlayButtonSide, views.count > 1 ? 24.0 : 0.0));
}

UIView *SPKPictureBubble(NSString *text, UIFont *font, UIColor *textColor, UIColor *ground, CGFloat height, CGFloat side) {
    UIView *bubble = [UIView new];
    bubble.backgroundColor = ground;
    bubble.layer.cornerRadius = height / 2.0;
    bubble.layer.cornerCurve = kCACornerCurveContinuous;
    UILabel *label = SPKPictureLabel(text, font, textColor);
    SPKPicturePlace(label, bubble, SPKPictureFree, side, SPKPictureFree, side);
    [label.centerYAnchor constraintEqualToAnchor:bubble.centerYAnchor].active = YES;
    SPKPictureSize(bubble, SPKPictureFree, height);
    return bubble;
}

UIView *SPKPictureField(NSString *text, UIFont *font, UIColor *textColor, UIColor *ground, CGFloat height, CGFloat side) {
    UIView *field = SPKPictureBubble(text, font, textColor, ground, height, side);
    [field.subviews.firstObject setContentHuggingPriority:2.0 forAxis:UILayoutConstraintAxisHorizontal];
    return field;
}

UIView *SPKPictureOutlinedField(NSString *text) {
    UIView *field = SPKPictureField(text, [UIFont systemFontOfSize:15.0], UIColor.whiteColor, UIColor.clearColor, 44.0, 16.0);
    field.layer.borderWidth = 1.0;
    field.layer.borderColor = [UIColor.whiteColor colorWithAlphaComponent:0.65].CGColor;
    return field;
}

UIView *SPKPictureWhite(UIView *view) {
    if ([view isKindOfClass:[UILabel class]])
        ((UILabel *)view).textColor = UIColor.whiteColor;
    else
        view.tintColor = UIColor.whiteColor;
    for (UIView *subview in view.subviews)
        SPKPictureWhite(subview);
    return view;
}
