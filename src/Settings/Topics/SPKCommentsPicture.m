#import "SPKCommentsPicture.h"

#import "../../Utils.h"

static CGFloat const kSPKCommentsPictureHeight = 404.0;
static CGFloat const kSPKCommentsAvatarSide = 34.0;

@implementation SPKCommentsPictureRows
@end

@implementation SPKCommentsPicture {
    SPKCommentsPictureRows *_rows;
}

- (instancetype)initWithRows:(SPKCommentsPictureRows *)rows {
    if ((self = [super initWithCanvasHeight:kSPKCommentsPictureHeight])) {
        _rows = rows;
        [self build];
        [self finishBuilding];
    }
    return self;
}

- (void)build {
    UIView *grabber = [UIView new];
    grabber.backgroundColor = [SPKUtils SPKColor_InstagramSeparator];
    grabber.layer.cornerRadius = 2.0;
    SPKPictureSize(grabber, 38.0, 4.0);
    SPKPicturePlace(grabber, self.canvas, 9.0, SPKPictureFree, SPKPictureFree, SPKPictureFree);
    [grabber.centerXAnchor constraintEqualToAnchor:self.canvas.centerXAnchor].active = YES;

    UILabel *title = SPKPictureLabel(@"Comments", [UIFont systemFontOfSize:17.0 weight:UIFontWeightSemibold], [SPKUtils SPKColor_InstagramPrimaryText]);
    SPKPicturePlace(title, self.canvas, 26.0, SPKPictureFree, SPKPictureFree, SPKPictureFree);
    [title.centerXAnchor constraintEqualToAnchor:self.canvas.centerXAnchor].active = YES;

    SPKPicturePlace([self sortButton], self.canvas, 14.0, 12.0, SPKPictureFree, SPKPictureFree);
    UIStackView *thread = SPKPictureColumn(@[ [self shopping], [self firstComment], [self photoComment] ], 13.0, UIStackViewAlignmentFill);
    SPKPicturePlace(thread, self.canvas, 68.0, 16.0, SPKPictureFree, 16.0);
    SPKPicturePlace([self emojiBar], self.canvas, SPKPictureFree, 16.0, 60.0, 16.0);
    SPKPicturePlace([self composer], self.canvas, SPKPictureFree, 16.0, 8.0, 9.0);
}

- (UIView *)sortButton {
    UIView *circle = SPKPictureInset(SPKPictureRow(@[ SPKPictureIcon(@"sort", 24.0) ], 0.0), 44.0, 0.0, 10.0, 0.0);
    circle.layer.cornerRadius = 22.0;
    circle.backgroundColor = [SPKUtils SPKColor_InstagramSecondaryBackground];
    SPKPictureElement *sort = [[SPKPictureElement alloc] initWithName:@"Sort button"
                                                              content:[[SPKPicturePart alloc] initWithContent:circle rows:@[ _rows.sortButton ]]
                                                                 rows:@[ _rows.sortButton, _rows.commentOrder ]];
    [sort addSignAtTrailing:-4.0 top:-3.0];
    return sort;
}

#pragma mark - Thread

- (UIView *)shopping {
    NSMutableArray<UIView *> *products = [NSMutableArray array];
    for (SPKPicturePost *post in [[SPKPictureContent posts] subarrayWithRange:NSMakeRange(0, 3)]) {
        SPKPicturePhotoView *photo = [[SPKPicturePhotoView alloc] initWithPost:post];
        photo.layer.cornerRadius = 12.0;
        SPKPictureSize(photo, SPKPictureFree, 64.0);
        [products addObject:photo];
    }
    UIStackView *carousel = SPKPictureRow(products, 8.0);
    carousel.distribution = UIStackViewDistributionFillEqually;
    SPKPictureElement *shopping = [[SPKPictureElement alloc] initWithName:@"Shopping carousel"
                                                                  content:[[SPKPicturePart alloc] initWithContent:carousel rows:@[ _rows.shopping ]]
                                                                     rows:@[ _rows.shopping ]];
    [shopping addSignAtLeading:-7.0 top:-7.0];
    return shopping;
}

// Who wrote it and when, over what they wrote.
- (UIView *)commentBy:(SPKPicturePerson *)person body:(UIView *)body {
    UILabel *age = SPKPictureLabel(@"2h", [UIFont systemFontOfSize:13.0], [SPKUtils SPKColor_InstagramSecondaryText]);
    UIStackView *author = SPKPictureRow(@[ SPKPictureLabel(person.name, SPKPictureNameFont(), [SPKUtils SPKColor_InstagramPrimaryText]), age ], 5.0);
    UIImageView *heart = SPKPictureIcon(@"heart", 18.0);
    heart.tintColor = [SPKUtils SPKColor_InstagramSecondaryText];
    UIStackView *row = SPKPictureRow(@[ SPKPictureAvatar(person, kSPKCommentsAvatarSide), SPKPictureColumn(@[ author, body ], 2.0, UIStackViewAlignmentLeading), SPKPictureSpacer(), heart ], 11.0);
    row.alignment = UIStackViewAlignmentTop;
    return row;
}

- (UIView *)firstComment {
    SPKPicturePerson *commenter = [SPKPictureContent commenter];
    UILabel *text = SPKPictureLabel(commenter.line, [UIFont systemFontOfSize:15.0], [SPKUtils SPKColor_InstagramPrimaryText]);
    [text setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    return [self commentBy:commenter body:text];
}

- (UIView *)photoComment {
    SPKPicturePhotoView *photo = [[SPKPicturePhotoView alloc] initWithSample:SPKPictureSampleImage(SPKPictureSampleCat)];
    photo.layer.cornerRadius = 12.0;
    SPKPictureSize(photo, 120.0, 62.0);
    return [self commentBy:[SPKPictureContent exampleNamed:@"deep.sky" sample:SPKPictureSampleStars line:nil] body:photo];
}

#pragma mark - Composer

- (UIView *)emojiBar {
    NSMutableArray<UIView *> *emojis = [NSMutableArray array];
    for (NSString *emoji in @[ @"🤣", @"🙌", @"🔥", @"👏", @"😢", @"😍", @"😮", @"😂" ])
        [emojis addObject:SPKPictureLabel(emoji, [UIFont systemFontOfSize:25.0], [SPKUtils SPKColor_InstagramPrimaryText])];
    UIStackView *row = SPKPictureInset(SPKPictureRow(emojis, 0.0), 44.0, 0.0, 0.0, 0.0);
    row.distribution = UIStackViewDistributionEqualSpacing;
    SPKPictureElement *bar = [[SPKPictureElement alloc] initWithName:@"Emoji bar"
                                                             content:[[SPKPicturePart alloc] initWithContent:row rows:@[ _rows.emojiBar ]]
                                                                rows:@[ _rows.emojiBar ]];
    [bar addSignAtLeading:-7.0 top:-5.0];
    return bar;
}

- (UIView *)composer {
    UIView *field = SPKPictureField(@"Add a comment", [UIFont systemFontOfSize:15.0], [SPKUtils SPKColor_InstagramSecondaryText], [SPKUtils SPKColor_InstagramSecondaryBackground], 44.0, 14.0);
    UIView *gift = SPKPictureButtonArea(@[ SPKPictureIcon(@"gift", 25.0) ], 48.0);
    SPKPictureElement *gifts = [[SPKPictureElement alloc] initWithName:@"Gifts button"
                                                               content:[[SPKPicturePart alloc] initWithContent:gift rows:@[ _rows.giftsButton ]]
                                                                  rows:@[ _rows.giftsButton ]];
    [gifts addSignAtTrailing:0.0 top:0.0];
    SPKPicturePerson *me = [SPKPictureContent storyPeople].firstObject;
    return SPKPictureRow(@[ SPKPictureAvatar(me, kSPKCommentsAvatarSide), field, SPKPictureIcon(@"photo", 24.0), gifts ], 8.0);
}

@end
