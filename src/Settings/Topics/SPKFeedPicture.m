#import "SPKFeedPicture.h"

#import "../../Utils.h"
#import "../SPKSettingsViewController.h"

static CGFloat const kSPKFeedPictureHeight = 520.0;
static CGFloat const kSPKFeedStorySide = 57.0;
static CGFloat const kSPKFeedAvatarSide = 34.0;
static CGFloat const kSPKFeedIconSide = 25.0;

static UIColor *SPKFeedColor(CGFloat red, CGFloat green, CGFloat blue) {
    return [UIColor colorWithRed:red / 255.0 green:green / 255.0 blue:blue / 255.0 alpha:1.0];
}

@implementation SPKFeedPictureRows
@end

#pragma mark - Story

// An avatar in its ring: Instagram's gradient, or gray once watched.
@interface SPKFeedStoryView : UIView
@property (nonatomic, strong) UIColor *color;
@property (nonatomic) BOOL watched;
@end

@implementation SPKFeedStoryView

- (instancetype)initWithColor:(UIColor *)color {
    if ((self = [super initWithFrame:CGRectZero])) {
        _color = color;
        self.opaque = NO;
        self.contentMode = UIViewContentModeRedraw;
        [self.widthAnchor constraintEqualToConstant:kSPKFeedStorySide].active = YES;
        [self.heightAnchor constraintEqualToConstant:kSPKFeedStorySide].active = YES;
    }
    return self;
}

- (void)setWatched:(BOOL)watched {
    if (_watched == watched)
        return;
    _watched = watched;
    [self setNeedsDisplay];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    CGRect bounds = self.bounds;
    [self.color setFill];
    [[UIBezierPath bezierPathWithOvalInRect:CGRectInset(bounds, 4.0, 4.0)] fill];

    UIBezierPath *ring = [UIBezierPath bezierPathWithOvalInRect:bounds];
    [ring appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectInset(bounds, 2.0, 2.0)]];
    ring.usesEvenOddFillRule = YES;
    if (self.watched) {
        [[SPKUtils SPKColor_InstagramSeparator] setFill];
        [ring fill];
        return;
    }
    CGContextRef context = UIGraphicsGetCurrentContext();
    [ring addClip];
    NSArray *colors = @[ (id)SPKFeedColor(255, 198, 0).CGColor, (id)SPKFeedColor(255, 0, 80).CGColor, (id)SPKFeedColor(214, 0, 197).CGColor ];
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGGradientRef gradient = CGGradientCreateWithColors(space, (__bridge CFArrayRef)colors, NULL);
    CGContextDrawLinearGradient(context, gradient, CGPointMake(0.0, CGRectGetMaxY(bounds)), CGPointMake(CGRectGetMaxX(bounds), 0.0), 0);
    CGGradientRelease(gradient);
    CGColorSpaceRelease(space);
}

@end

#pragma mark - Photo

// A lake with a sail, scaled to fill whatever height the post is given.
@interface SPKFeedPhotoView : UIView
@end

@implementation SPKFeedPhotoView

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.contentMode = UIViewContentModeRedraw;
        self.clipsToBounds = YES;
    }
    return self;
}

- (void)drawRect:(CGRect)rect {
    CGFloat width = CGRectGetWidth(self.bounds), height = CGRectGetHeight(self.bounds);
    [SPKFeedColor(191, 224, 234) setFill];
    UIRectFill(self.bounds);

    CGContextRef context = UIGraphicsGetCurrentContext();
    CGFloat scale = MAX(width, height) / 60.0;
    CGContextTranslateCTM(context, (width - 60.0 * scale) / 2.0, (height - 60.0 * scale) / 2.0);
    CGContextScaleCTM(context, scale, scale);

    [SPKFeedColor(63, 143, 168) setFill];
    UIRectFill(CGRectMake(0.0, 34.0, 60.0, 26.0));

    UIBezierPath *sand = [UIBezierPath bezierPath];
    [sand moveToPoint:CGPointMake(0.0, 46.0)];
    [sand addQuadCurveToPoint:CGPointMake(30.0, 46.0) controlPoint:CGPointMake(15.0, 40.0)];
    [sand addQuadCurveToPoint:CGPointMake(60.0, 46.0) controlPoint:CGPointMake(45.0, 52.0)];
    [sand addLineToPoint:CGPointMake(60.0, 60.0)];
    [sand addLineToPoint:CGPointMake(0.0, 60.0)];
    [SPKFeedColor(233, 217, 184) setFill];
    [sand fill];

    UIBezierPath *sail = [UIBezierPath bezierPath];
    [sail moveToPoint:CGPointMake(34.0, 34.0)];
    [sail addLineToPoint:CGPointMake(34.0, 16.0)];
    [sail addLineToPoint:CGPointMake(46.0, 34.0)];
    [UIColor.whiteColor setFill];
    [sail fill];
}

@end

#pragma mark - Picture

@implementation SPKFeedPicture {
    SPKFeedPictureRows *_rows;
    UILabel *_feedName;
    NSArray<SPKFeedStoryView *> *_watchedStories;
    UIView *_playMark;
}

- (instancetype)initWithRows:(SPKFeedPictureRows *)rows {
    if ((self = [super initWithCanvasHeight:kSPKFeedPictureHeight])) {
        _rows = rows;
        [self build];
        [self finishBuilding];
    }
    return self;
}

- (void)build {
    UIStackView *page = [[UIStackView alloc] initWithArrangedSubviews:@[
        [self header], [self stories], [self author], [self photo], [self buttons], [self ad], [self suggestion]
    ]];
    page.axis = UILayoutConstraintAxisVertical;
    page.frame = self.canvas.bounds;
    page.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.canvas addSubview:page];
}

// Every row but the post has a fixed height: the post takes what is left.
static UIStackView *SPKFeedInset(UIStackView *row, CGFloat height, CGFloat top, CGFloat side, CGFloat bottom) {
    row.layoutMarginsRelativeArrangement = YES;
    row.insetsLayoutMarginsFromSafeArea = NO;
    row.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(top, side, bottom, side);
    [row.heightAnchor constraintEqualToConstant:height].active = YES;
    return row;
}

static UIView *SPKFeedAvatar(UIColor *color) {
    UIView *avatar = SPKPictureShape(kSPKFeedAvatarSide, kSPKFeedAvatarSide, kSPKFeedAvatarSide / 2.0);
    avatar.backgroundColor = color;
    return avatar;
}

- (UIView *)header {
    _feedName = SPKPictureLabel(@"", [UIFont systemFontOfSize:21.0 weight:UIFontWeightSemibold], [SPKUtils SPKColor_InstagramPrimaryText]);
    UIImageView *chevron = [[UIImageView alloc] initWithImage:
        [UIImage systemImageNamed:@"chevron.down"
                withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12.0 weight:UIImageSymbolWeightSemibold]]];
    chevron.tintColor = [SPKUtils SPKColor_InstagramPrimaryText];
    SPKPictureElement *name = [[SPKPictureElement alloc] initWithName:@"Default feed"
                                                              content:SPKPictureRow(@[ _feedName, chevron ], 5.0)
                                                                 rows:@[ _rows.defaultFeed ]];
    UIStackView *row = SPKPictureRow(@[ SPKPictureShape(24.0, 24.0, 9.0), name, SPKPictureShape(24.0, 24.0, 9.0) ], 0.0);
    row.distribution = UIStackViewDistributionEqualSpacing;
    return SPKFeedInset(row, 50.0, 0.0, 16.0, 0.0);
}

- (UIView *)stories {
    NSArray<UIColor *> *colors = @[ SPKFeedColor(231, 198, 165), SPKFeedColor(201, 214, 226), SPKFeedColor(217, 207, 228),
                                    SPKFeedColor(207, 224, 207), SPKFeedColor(236, 208, 196), SPKFeedColor(213, 220, 203) ];
    NSMutableArray<SPKFeedStoryView *> *stories = [NSMutableArray array];
    for (UIColor *color in colors)
        [stories addObject:[[SPKFeedStoryView alloc] initWithColor:color]];
    _watchedStories = [stories subarrayWithRange:NSMakeRange(4, 2)];

    // Runs past the edge on a narrow screen, as the tray does in Instagram.
    UIStackView *row = SPKPictureRow(stories, 8.0);
    row.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *tray = [UIView new];
    [tray addSubview:row];
    [NSLayoutConstraint activateConstraints:@[
        [row.leadingAnchor constraintEqualToAnchor:tray.leadingAnchor constant:12.0],
        [row.topAnchor constraintEqualToAnchor:tray.topAnchor constant:4.0],
        [row.bottomAnchor constraintEqualToAnchor:tray.bottomAnchor constant:-11.0],
    ]];
    return [[SPKPictureElement alloc] initWithName:@"Stories tray"
                                           content:[[SPKPicturePart alloc] initWithContent:tray row:_rows.storiesTray marked:NO]
                                              rows:@[ _rows.storiesTray, _rows.grayWatched ]];
}

- (UIView *)author {
    UIStackView *row = SPKPictureRow(@[ SPKPictureShape(kSPKFeedAvatarSide, kSPKFeedAvatarSide, kSPKFeedAvatarSide / 2.0),
                                        SPKPictureShape(82.0, 10.0, 5.0), SPKPictureSpacer(), SPKPictureShape(24.0, 24.0, 9.0) ],
                                     10.0);
    return SPKFeedInset(row, 43.0, 0.0, 14.0, 9.0);
}

- (UIView *)photo {
    SPKPicturePart *posts = [[SPKPicturePart alloc] initWithContent:[SPKFeedPhotoView new] row:_rows.posts marked:YES];

    _playMark = SPKPictureShape(56.0, 56.0, 28.0);
    _playMark.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:0.42];
    UIImageView *play = SPKPictureIcon(@"play_filled", 26.0);
    play.tintColor = UIColor.whiteColor;
    [_playMark addSubview:play];
    [posts addSubview:_playMark];
    [NSLayoutConstraint activateConstraints:@[
        [play.centerXAnchor constraintEqualToAnchor:_playMark.centerXAnchor],
        [play.centerYAnchor constraintEqualToAnchor:_playMark.centerYAnchor],
        [_playMark.centerXAnchor constraintEqualToAnchor:posts.centerXAnchor],
        [_playMark.centerYAnchor constraintEqualToAnchor:posts.centerYAnchor],
    ]];

    return [[SPKPictureElement alloc] initWithName:@"Post"
                                           content:posts
                                              rows:@[ _rows.posts, _rows.tapToPlay, _rows.holdFullScreen ]];
}

// A button of the post followed by its count.
- (SPKPictureElement *)buttonNamed:(NSString *)name icon:(UIView *)icon count:(NSString *)count countRow:(SPKSetting *)countRow rows:(NSArray<SPKSetting *> *)rows {
    UILabel *label = SPKPictureLabel(count, [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold], [SPKUtils SPKColor_InstagramPrimaryText]);
    SPKPicturePart *part = [[SPKPicturePart alloc] initWithContent:label row:countRow marked:NO];
    return [[SPKPictureElement alloc] initWithName:name content:SPKPictureRow(@[ icon, part ], 5.0) rows:rows];
}

- (UIView *)buttons {
    SPKPicturePart *repost = [[SPKPicturePart alloc] initWithContent:SPKPictureIcon(@"repost", kSPKFeedIconSide) row:_rows.repostButton marked:NO];
    SPKPicturePart *action = [[SPKPicturePart alloc] initWithContent:SPKPictureIcon(@"action", kSPKFeedIconSide) row:_rows.actionButton marked:NO];
    UIStackView *row = SPKPictureRow(@[
        [self buttonNamed:@"Like" icon:SPKPictureIcon(@"heart", kSPKFeedIconSide) count:@"248" countRow:_rows.likeCount rows:@[ _rows.likeCount ]],
        [self buttonNamed:@"Comments" icon:SPKPictureIcon(@"comment", kSPKFeedIconSide) count:@"17" countRow:_rows.commentCount rows:@[ _rows.commentCount ]],
        [self buttonNamed:@"Repost" icon:repost count:@"6" countRow:_rows.repostCount rows:@[ _rows.repostButton, _rows.repostCount ]],
        [self buttonNamed:@"Share" icon:SPKPictureIcon(@"messages", kSPKFeedIconSide) count:@"9" countRow:_rows.shareCount rows:@[ _rows.shareCount, _rows.holdSend ]],
        SPKPictureSpacer(),
        [[SPKPictureElement alloc] initWithName:@"Action button" content:action rows:@[ _rows.actionButton, _rows.actionButtonSettings ]],
        SPKPictureShape(24.0, 24.0, 9.0),
    ],
                                     14.0);
    return SPKFeedInset(row, 50.0, 12.0, 14.0, 13.0);
}

- (UIView *)profileWithColor:(UIColor *)color name:(NSString *)name detail:(NSString *)detail trailing:(NSArray<UIView *> *)trailing top:(CGFloat)top bottom:(CGFloat)bottom {
    UIStackView *text = [[UIStackView alloc] initWithArrangedSubviews:@[
        SPKPictureLabel(name, [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold], [SPKUtils SPKColor_InstagramPrimaryText]),
        SPKPictureLabel(detail, [UIFont systemFontOfSize:12.0], [SPKUtils SPKColor_InstagramSecondaryText]),
    ]];
    text.axis = UILayoutConstraintAxisVertical;
    text.alignment = UIStackViewAlignmentLeading;
    NSArray<UIView *> *views = [@[ SPKFeedAvatar(color), text, SPKPictureSpacer() ] arrayByAddingObjectsFromArray:trailing];
    return SPKFeedInset(SPKPictureRow(views, 10.0), top + kSPKFeedAvatarSide + bottom, top, 16.0, bottom);
}

- (UIView *)ad {
    UIView *band = SPKSettingsGroupBandView();
    [band.heightAnchor constraintEqualToConstant:SPKSettingsGroupBandHeight()].active = YES;
    UIView *content = [self profileWithColor:SPKFeedColor(223, 227, 210) name:@"lumen.lamps" detail:@"Sponsored" trailing:@[] top:10.0 bottom:8.0];
    SPKPictureElement *ad = [[SPKPictureElement alloc] initWithName:@"Ad"
                                                            content:[[SPKPicturePart alloc] initWithContent:content row:_rows.ads marked:YES]
                                                               rows:@[ _rows.ads ]];
    UIStackView *block = [[UIStackView alloc] initWithArrangedSubviews:@[ band, ad ]];
    block.axis = UILayoutConstraintAxisVertical;
    return block;
}

- (UIView *)suggestion {
    UILabel *follow = SPKPictureLabel(@"Follow", [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold], [SPKUtils SPKColor_InstagramBlue]);
    UIView *content = [self profileWithColor:SPKFeedColor(236, 208, 196) name:@"nina.draws" detail:@"Suggested for you" trailing:@[ follow ] top:8.0 bottom:14.0];
    return [[SPKPictureElement alloc] initWithName:@"Suggested account"
                                           content:[[SPKPicturePart alloc] initWithContent:content row:_rows.suggestedAccounts marked:YES]
                                              rows:@[ _rows.suggestedAccounts ]];
}

- (void)refreshAnimated:(BOOL)animated {
    [super refreshAnimated:animated];
    _feedName.text = SPKSettingsMenuRowValue(_rows.defaultFeed);
    BOOL gray = !_rows.grayWatched.hiddenProvider() && SPKSettingsSwitchRowIsOn(_rows.grayWatched);
    for (SPKFeedStoryView *story in _watchedStories)
        story.watched = gray;
    BOOL waits = SPKSettingsSwitchRowIsOn(_rows.tapToPlay) && SPKSettingsSwitchRowIsOn(_rows.posts);
    [UIView animateWithDuration:animated ? 0.3 : 0.0 animations:^{
        self->_playMark.alpha = waits ? 1.0 : 0.0;
    }];
}

@end
