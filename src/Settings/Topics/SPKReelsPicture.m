#import "SPKReelsPicture.h"

static CGFloat const kSPKReelsPictureHeight = 478.0;
static CGFloat const kSPKReelsColumnWidth = 56.0;
static CGFloat const kSPKReelsIconSide = 26.0;
static CGFloat const kSPKReelsHiddenAlpha = 0.5;

@implementation SPKReelsPictureRows
@end

@implementation SPKReelsPicture {
    SPKReelsPictureRows *_rows;
    SPKPicturePost *_reel;
}

- (instancetype)initWithRows:(SPKReelsPictureRows *)rows {
    if ((self = [super initWithCanvasHeight:kSPKReelsPictureHeight])) {
        _rows = rows;
        _reel = [SPKPictureContent reel];
        [self build];
        [self finishBuilding];
    }
    return self;
}

- (void)build {
    SPKPicturePlace([[SPKPicturePhotoView alloc] initWithPost:_reel], self.canvas, 0.0, 0.0, 0.0, 0.0);
    SPKPicturePlace([SPKPictureShadeView new], self.canvas, 0.0, 0.0, 0.0, 0.0);
    SPKPicturePlace([self header], self.canvas, 8.0, 14.0, SPKPictureFree, SPKPictureFree);
    SPKPicturePlace(SPKPictureWhite(SPKPictureSymbol(@"camera", 23.0)), self.canvas, 19.0, SPKPictureFree, SPKPictureFree, 22.0);
    SPKPicturePlace([self buttons], self.canvas, 60.0, SPKPictureFree, SPKPictureFree, 6.0);
    [self addFooter];
}

- (SPKPicturePart *)part:(UIView *)content rows:(NSArray<SPKSetting *> *)rows {
    SPKPicturePart *part = [[SPKPicturePart alloc] initWithContent:content rows:rows];
    part.hiddenAlpha = kSPKReelsHiddenAlpha;
    return part;
}

- (UIView *)header {
    UILabel *title = SPKPictureLabel(@"Reels", [UIFont systemFontOfSize:21.0 weight:UIFontWeightSemibold], UIColor.whiteColor);
    UIView *area = [UIView new];
    SPKPicturePlace(title, area, 0.0, 2.0, 0.0, 16.0);
    SPKPictureSize(area, SPKPictureFree, 46.0);
    SPKPictureElement *header = [[SPKPictureElement alloc] initWithName:@"Reel header" content:[self part:area rows:@[ _rows.header ]] rows:@[ _rows.header ]];
    [header addSignAtTrailing:-1.0 top:2.0];
    return header;
}

#pragma mark - Column

// An icon over its count. Only what `rows` starts with is hidden, unless the icon goes too.
- (SPKPictureElement *)buttonNamed:(NSString *)name icon:(UIView *)icon count:(NSString *)count countRows:(NSArray<SPKSetting *> *)countRows rows:(NSArray<SPKSetting *> *)rows {
    NSMutableArray<UIView *> *views = [NSMutableArray arrayWithObject:icon];
    if (count)
        [views addObject:[self part:SPKPictureLabel(count, [UIFont systemFontOfSize:12.0 weight:UIFontWeightSemibold], UIColor.whiteColor) rows:countRows]];
    UIStackView *column = SPKPictureColumn(views, 1.0, UIStackViewAlignmentCenter);
    column.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *area = [UIView new];
    [area addSubview:column];
    SPKPictureSize(area, kSPKReelsColumnWidth, 46.0);
    [column.centerXAnchor constraintEqualToAnchor:area.centerXAnchor].active = YES;
    [column.centerYAnchor constraintEqualToAnchor:area.centerYAnchor].active = YES;
    SPKPictureElement *button = [[SPKPictureElement alloc] initWithName:name content:area rows:rows];
    [button addSignAtTrailing:4.0 top:-2.0];
    return button;
}

- (UIView *)icon:(NSString *)name {
    return SPKPictureWhite(SPKPictureIcon(name, kSPKReelsIconSide));
}

- (UIView *)buttons {
    UIView *more = SPKPictureInset(SPKPictureRow(@[ [self icon:@"more"] ], 0.0), 32.0, 0.0, 15.0, 0.0);
    return SPKPictureColumn(@[
        [self buttonNamed:@"Action button" icon:[self part:[self icon:@"action"] rows:@[ _rows.actionButton ]] count:nil countRows:@[] rows:@[ _rows.actionButton ]],
        [self buttonNamed:@"Like count" icon:[self icon:@"heart"] count:_reel.likes countRows:@[ _rows.likeCount ] rows:@[ _rows.likeCount ]],
        [self buttonNamed:@"Comment count" icon:[self icon:@"comment"] count:_reel.comments countRows:@[ _rows.commentCount ] rows:@[ _rows.commentCount ]],
        [self buttonNamed:@"Repost" icon:[self part:[self icon:@"repost"] rows:@[ _rows.repostButton ]] count:_reel.reposts countRows:@[ _rows.repostButton, _rows.repostCount ]
                     rows:@[ _rows.repostButton, _rows.repostCount, _rows.repostDate ]],
        [self buttonNamed:@"Share" icon:[self icon:@"messages"] count:_reel.shares countRows:@[ _rows.shareCount ] rows:@[ _rows.shareCount, _rows.holdSend ]],
        [self buttonNamed:@"Save count" icon:[self icon:@"save"] count:_reel.saves countRows:@[ _rows.saveCount ] rows:@[ _rows.saveCount ]],
        [self buttonNamed:@"Visual search button" icon:[self part:[self icon:@"visual_search"] rows:@[ _rows.visualSearch ]] count:nil countRows:@[] rows:@[ _rows.visualSearch ]],
        more,
    ],
                            4.0, UIStackViewAlignmentCenter);
}

#pragma mark - Footer

- (void)addFooter {
    SPKPictureElement *commentBar = [[SPKPictureElement alloc] initWithName:@"Comment bar" content:[self part:SPKPictureOutlinedField(@"Add a comment") rows:@[ _rows.commentBar ]] rows:@[ _rows.commentBar ]];
    [commentBar addSignAtTrailing:6.0 top:-7.0];
    // Ends where the column of buttons starts.
    SPKPicturePlace(commentBar, self.canvas, SPKPictureFree, 14.0, 12.0, 84.0);

    UILabel *name = SPKPictureLabel(_reel.author.name, SPKPictureNameFont(), UIColor.whiteColor);
    [name setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *author = SPKPictureRow(@[ SPKPictureAvatar(_reel.author, 34.0), name, SPKPictureSpacer() ], 9.0);
    SPKPicturePlace(author, self.canvas, SPKPictureFree, 14.0, 67.0, 84.0);

    UIView *shop = SPKPictureBubble(@"View shop", SPKPictureNameFont(), UIColor.whiteColor, [UIColor.whiteColor colorWithAlphaComponent:0.28], 44.0, 13.0);
    shop.layer.cornerRadius = 10.0;
    SPKPictureElement *shopping = [[SPKPictureElement alloc] initWithName:@"Shopping button" content:[self part:shop rows:@[ _rows.shoppingButton ]] rows:@[ _rows.shoppingButton ]];
    [shopping addSignAtTrailing:-7.0 top:-7.0];
    SPKPicturePlace(shopping, self.canvas, SPKPictureFree, 14.0, 110.0, SPKPictureFree);
}

@end
