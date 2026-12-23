#import "SPKFeedPicture.h"

#import "../../Utils.h"
#import "../SPKSettingsViewController.h"
#import "SPKFeedContent.h"

// The post takes what the other rows leave: 272 pt.
static CGFloat const kSPKFeedPictureHeight = 691.0;
static CGFloat const kSPKFeedStorySide = 76.0;
static CGFloat const kSPKFeedAvatarSide = 34.0;
static CGFloat const kSPKFeedIconSide = 25.0;
static CGFloat const kSPKFeedMoreIconSide = 22.0;
static CGFloat const kSPKFeedButtonHeight = 56.0;
static CGFloat const kSPKFeedButtonMinWidth = 48.0;

static UIColor *SPKFeedColor(CGFloat red, CGFloat green, CGFloat blue) {
    return [UIColor colorWithRed:red / 255.0 green:green / 255.0 blue:blue / 255.0 alpha:1.0];
}

@implementation SPKFeedPictureRows
@end

#pragma mark - Avatar

static SPKPicturePhotoView *SPKFeedAvatar(SPKFeedPerson *person, CGFloat side) {
    SPKPicturePhotoView *avatar = [SPKPicturePhotoView new];
    avatar.translatesAutoresizingMaskIntoConstraints = NO;
    avatar.layer.cornerRadius = side / 2.0;
    [avatar.widthAnchor constraintEqualToConstant:side].active = YES;
    [avatar.heightAnchor constraintEqualToConstant:side].active = YES;
    [avatar showAvatarOfPK:person.pk URL:person.avatarURL sample:person.sample];
    return avatar;
}

// The avatar of a story in its ring: Instagram's gradient, or gray once watched.
@interface SPKFeedStoryView : UIView
@property (nonatomic) BOOL watched;
@end

@implementation SPKFeedStoryView

- (instancetype)initWithPerson:(SPKFeedPerson *)person watched:(BOOL)watched {
    if ((self = [super initWithFrame:CGRectZero])) {
        _watched = watched;
        self.opaque = NO;
        self.contentMode = UIViewContentModeRedraw;
        [self.widthAnchor constraintEqualToConstant:kSPKFeedStorySide].active = YES;
        [self.heightAnchor constraintEqualToConstant:kSPKFeedStorySide].active = YES;
        UIView *avatar = SPKFeedAvatar(person, kSPKFeedStorySide - 11.0);
        [self addSubview:avatar];
        [avatar.centerXAnchor constraintEqualToAnchor:self.centerXAnchor].active = YES;
        [avatar.centerYAnchor constraintEqualToAnchor:self.centerYAnchor].active = YES;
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
    UIBezierPath *ring = [UIBezierPath bezierPathWithOvalInRect:bounds];
    [ring appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectInset(bounds, 2.5, 2.5)]];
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

#pragma mark - Picture

@implementation SPKFeedPicture {
    SPKFeedPictureRows *_rows;
    SPKFeedContent *_content;
    UILabel *_feedName;
    NSArray<SPKFeedStoryView *> *_watchedStories;
    UIView *_playMark;
}

- (instancetype)initWithRows:(SPKFeedPictureRows *)rows {
    if ((self = [super initWithCanvasHeight:kSPKFeedPictureHeight])) {
        _rows = rows;
        _content = [SPKFeedContent loadedContent];
        [self build];
        [self finishBuilding];
    }
    return self;
}

- (void)build {
    UIStackView *page = [[UIStackView alloc] initWithArrangedSubviews:@[
        [self header], [self stories], [self author], [self photo], [self buttons], [self caption], [self ad], [self suggestion]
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

static UIFont *SPKFeedNameFont(void) {
    return [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold];
}

// A name over a smaller line, which some posts do not have.
static UIStackView *SPKFeedNames(NSString *name, NSString *detail) {
    NSMutableArray<UIView *> *lines = [NSMutableArray arrayWithObject:SPKPictureLabel(name, SPKFeedNameFont(), [SPKUtils SPKColor_InstagramPrimaryText])];
    if (detail.length > 0)
        [lines addObject:SPKPictureLabel(detail, [UIFont systemFontOfSize:12.0], [SPKUtils SPKColor_InstagramSecondaryText])];
    UIStackView *text = [[UIStackView alloc] initWithArrangedSubviews:lines];
    text.axis = UILayoutConstraintAxisVertical;
    text.alignment = UIStackViewAlignmentLeading;
    return text;
}

// An avatar, the names, and what ends the row.
static UIStackView *SPKFeedPersonRow(SPKFeedPerson *person, NSString *detail, UIView *trailing, CGFloat top, CGFloat bottom) {
    UIStackView *row = SPKPictureRow(@[ SPKFeedAvatar(person, kSPKFeedAvatarSide), SPKFeedNames(person.name, detail), SPKPictureSpacer(), trailing ], 10.0);
    [trailing setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    return SPKFeedInset(row, top + kSPKFeedAvatarSide + bottom, top, 14.0, bottom);
}

// Touchable over the height of its row, and never narrower than a finger.
static UIView *SPKFeedButtonContent(NSArray<UIView *> *views, CGFloat height) {
    UIStackView *row = SPKPictureRow(views, 5.0);
    row.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *area = [UIView new];
    [area addSubview:row];
    NSLayoutConstraint *hug = [area.widthAnchor constraintEqualToAnchor:row.widthAnchor constant:14.0];
    hug.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        [area.heightAnchor constraintEqualToConstant:height],
        [area.widthAnchor constraintGreaterThanOrEqualToConstant:kSPKFeedButtonMinWidth],
        [area.widthAnchor constraintGreaterThanOrEqualToAnchor:row.widthAnchor constant:14.0],
        hug,
        [row.centerXAnchor constraintEqualToAnchor:area.centerXAnchor],
        [row.centerYAnchor constraintEqualToAnchor:area.centerYAnchor],
    ]];
    return area;
}

- (UIView *)header {
    _feedName = SPKPictureLabel(nil, [UIFont systemFontOfSize:21.0 weight:UIFontWeightSemibold], [SPKUtils SPKColor_InstagramPrimaryText]);
    UIImageView *chevron = [[UIImageView alloc] initWithImage:
        [UIImage systemImageNamed:@"chevron.down"
                withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12.0 weight:UIImageSymbolWeightSemibold]]];
    chevron.tintColor = [SPKUtils SPKColor_InstagramPrimaryText];
    // Its chevron is Instagram's own sign for a menu.
    SPKPictureElement *name = [[SPKPictureElement alloc] initWithName:@"Default feed"
                                                              content:SPKFeedButtonContent(@[ _feedName, chevron ], 50.0)
                                                                 rows:@[ _rows.defaultFeed ]];
    UIStackView *row = SPKPictureRow(@[ SPKPictureIcon(@"plus", kSPKFeedIconSide), name, SPKPictureIcon(@"heart", kSPKFeedIconSide) ], 0.0);
    row.distribution = UIStackViewDistributionEqualSpacing;
    return SPKFeedInset(row, 50.0, 0.0, 16.0, 0.0);
}

- (UIView *)stories {
    NSMutableArray<UIView *> *columns = [NSMutableArray array];
    NSMutableArray<SPKFeedStoryView *> *rings = [NSMutableArray array];
    for (SPKFeedPerson *person in _content.stories) {
        SPKFeedStoryView *ring = [[SPKFeedStoryView alloc] initWithPerson:person watched:rings.count == 0];
        [rings addObject:ring];
        UILabel *name = SPKPictureLabel(person.name, [UIFont systemFontOfSize:12.0], [SPKUtils SPKColor_InstagramPrimaryText]);
        name.textAlignment = NSTextAlignmentCenter;
        [name setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
        UIStackView *column = [[UIStackView alloc] initWithArrangedSubviews:@[ ring, name ]];
        column.axis = UILayoutConstraintAxisVertical;
        column.spacing = 5.0;
        [columns addObject:column];
    }
    // The last ones on screen show what "Gray out watched stories" does.
    NSUInteger watched = MIN(2, rings.count - 1);
    _watchedStories = [rings subarrayWithRange:NSMakeRange(MIN(rings.count, 5) - watched, watched)];

    // Runs past the edge, as the tray does in Instagram.
    UIStackView *row = SPKPictureRow(columns, 11.0);
    row.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *tray = [UIView new];
    [tray addSubview:row];
    [NSLayoutConstraint activateConstraints:@[
        [row.leadingAnchor constraintEqualToAnchor:tray.leadingAnchor constant:12.0],
        [row.topAnchor constraintEqualToAnchor:tray.topAnchor constant:4.0],
        [tray.heightAnchor constraintEqualToConstant:111.0],
    ]];
    SPKPictureElement *element = [[SPKPictureElement alloc] initWithName:@"Stories tray"
                                                                 content:[[SPKPicturePart alloc] initWithContent:tray rows:@[ _rows.storiesTray ]]
                                                                    rows:@[ _rows.storiesTray, _rows.grayWatched ]];
    [element addSignAtLeading:9.0 top:6.0];
    return element;
}

- (UIView *)author {
    return SPKFeedPersonRow(_content.author, _content.place, SPKPictureIcon(@"more", kSPKFeedMoreIconSide), 0.0, 9.0);
}

- (UIView *)photo {
    SPKPicturePhotoView *photo = [SPKPicturePhotoView new];
    [photo showPhotoAtURL:_content.photoURL sample:_content.samplePhoto];
    SPKPicturePart *posts = [[SPKPicturePart alloc] initWithContent:photo rows:@[ _rows.posts ]];

    _playMark = [UIView new];
    _playMark.translatesAutoresizingMaskIntoConstraints = NO;
    _playMark.layer.cornerRadius = 28.0;
    _playMark.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:0.45];
    UIImageView *play = SPKPictureIcon(@"play_filled", 26.0);
    play.tintColor = UIColor.whiteColor;
    [_playMark addSubview:play];
    [posts addSubview:_playMark];
    [NSLayoutConstraint activateConstraints:@[
        [_playMark.widthAnchor constraintEqualToConstant:56.0],
        [_playMark.heightAnchor constraintEqualToConstant:56.0],
        [_playMark.centerXAnchor constraintEqualToAnchor:posts.centerXAnchor],
        [_playMark.centerYAnchor constraintEqualToAnchor:posts.centerYAnchor],
        [play.centerXAnchor constraintEqualToAnchor:_playMark.centerXAnchor],
        [play.centerYAnchor constraintEqualToAnchor:_playMark.centerYAnchor],
    ]];

    SPKPictureElement *element = [[SPKPictureElement alloc] initWithName:@"Post"
                                                                 content:posts
                                                                    rows:@[ _rows.posts, _rows.tapToPlay, _rows.holdFullScreen ]];
    [element addSignAtLeading:11.0 top:11.0];
    return element;
}

// A button of the post. Its count fades while one of `countRows` is off.
- (SPKPictureElement *)buttonNamed:(NSString *)name icon:(UIView *)icon count:(NSString *)count countRows:(NSArray<SPKSetting *> *)countRows rows:(NSArray<SPKSetting *> *)rows {
    NSMutableArray<UIView *> *views = [NSMutableArray arrayWithObject:icon];
    if (count) {
        UILabel *label = SPKPictureLabel(count, SPKFeedNameFont(), [SPKUtils SPKColor_InstagramPrimaryText]);
        // Long counts shrink a little rather than push the row out of the picture.
        label.adjustsFontSizeToFitWidth = YES;
        label.minimumScaleFactor = 0.7;
        [label setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
        [views addObject:[[SPKPicturePart alloc] initWithContent:label rows:countRows]];
    }
    SPKPictureElement *button = [[SPKPictureElement alloc] initWithName:name content:SPKFeedButtonContent(views, kSPKFeedButtonHeight) rows:rows];
    [button addSignAtTrailing:0.0 top:4.0];
    return button;
}

- (UIView *)buttons {
    // Hiding the repost button takes its count along.
    UIView *repost = [[SPKPicturePart alloc] initWithContent:SPKPictureIcon(@"repost", kSPKFeedIconSide) rows:@[ _rows.repostButton ]];
    UIView *action = [[SPKPicturePart alloc] initWithContent:SPKPictureIcon(@"action", kSPKFeedIconSide) rows:@[ _rows.actionButton ]];
    UIStackView *row = SPKPictureRow(@[
        [self buttonNamed:@"Like count" icon:SPKPictureIcon(@"heart", kSPKFeedIconSide) count:_content.likes countRows:@[ _rows.likeCount ] rows:@[ _rows.likeCount ]],
        [self buttonNamed:@"Comment count" icon:SPKPictureIcon(@"comment", kSPKFeedIconSide) count:_content.comments countRows:@[ _rows.commentCount ] rows:@[ _rows.commentCount ]],
        [self buttonNamed:@"Repost" icon:repost count:_content.reposts countRows:@[ _rows.repostButton, _rows.repostCount ] rows:@[ _rows.repostButton, _rows.repostCount ]],
        [self buttonNamed:@"Share" icon:SPKPictureIcon(@"messages", kSPKFeedIconSide) count:_content.shares countRows:@[ _rows.shareCount ] rows:@[ _rows.shareCount, _rows.holdSend ]],
        SPKPictureSpacer(),
        [self buttonNamed:@"Action button" icon:action count:nil countRows:@[] rows:@[ _rows.actionButton ]],
        SPKFeedInset(SPKPictureRow(@[ SPKPictureIcon(@"save", kSPKFeedIconSide) ], 0.0), kSPKFeedButtonHeight, 0.0, 7.0, 0.0),
    ],
                                     0.0);
    return SPKFeedInset(row, kSPKFeedButtonHeight, 0.0, 7.0, 0.0);
}

- (UIView *)caption {
    UIColor *color = [SPKUtils SPKColor_InstagramPrimaryText];
    NSMutableAttributedString *text = [[NSMutableAttributedString alloc]
        initWithString:_content.author.name
            attributes:@{NSFontAttributeName : [UIFont systemFontOfSize:14.0 weight:UIFontWeightSemibold], NSForegroundColorAttributeName : color}];
    if (_content.caption.length > 0)
        [text appendAttributedString:[[NSAttributedString alloc] initWithString:[@" " stringByAppendingString:_content.caption]
                                                                     attributes:@{NSFontAttributeName : [UIFont systemFontOfSize:14.0], NSForegroundColorAttributeName : color}]];
    UILabel *caption = [UILabel new];
    caption.attributedText = text;
    caption.lineBreakMode = NSLineBreakByTruncatingTail;
    UILabel *age = SPKPictureLabel(_content.age, [UIFont systemFontOfSize:12.0], [SPKUtils SPKColor_InstagramSecondaryText]);
    [age setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *lines = [[UIStackView alloc] initWithArrangedSubviews:@[ caption, age, SPKPictureSpacer() ]];
    lines.axis = UILayoutConstraintAxisVertical;
    lines.spacing = 3.0;
    return SPKFeedInset(lines, 50.0, 0.0, 14.0, 0.0);
}

- (UIView *)ad {
    UIView *content = SPKFeedPersonRow(_content.ad, @"Sponsored", SPKPictureIcon(@"more", kSPKFeedMoreIconSide), 9.0, 9.0);
    SPKPictureElement *element = [[SPKPictureElement alloc] initWithName:@"Ads"
                                                                 content:[[SPKPicturePart alloc] initWithContent:content rows:@[ _rows.ads ]]
                                                                    rows:@[ _rows.ads ]];
    [element addSignAtLeading:7.0 top:3.0];
    return element;
}

- (UIView *)suggestion {
    UILabel *follow = SPKPictureLabel(@"Follow", SPKFeedNameFont(), [SPKUtils SPKColor_InstagramBlue]);
    UIView *content = SPKFeedPersonRow(_content.suggestion, @"Suggested for you", follow, 8.0, 15.0);
    SPKPictureElement *element = [[SPKPictureElement alloc] initWithName:@"Suggested accounts"
                                                                 content:[[SPKPicturePart alloc] initWithContent:content rows:@[ _rows.suggestedAccounts ]]
                                                                    rows:@[ _rows.suggestedAccounts ]];
    [element addSignAtLeading:7.0 top:2.0];
    return element;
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
