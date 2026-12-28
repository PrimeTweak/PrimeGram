#import "SPKStoriesPicture.h"

static CGFloat const kSPKStoriesPictureHeight = 440.0;
static CGFloat const kSPKStoriesIconSide = 25.0;
static CGFloat const kSPKStoriesHiddenAlpha = 0.5;

@implementation SPKStoriesPictureRows
@end

@implementation SPKStoriesPicture {
    SPKStoriesPictureRows *_rows;
}

- (instancetype)initWithRows:(SPKStoriesPictureRows *)rows {
    if ((self = [super initWithCanvasHeight:kSPKStoriesPictureHeight])) {
        _rows = rows;
        [self build];
        [self finishBuilding];
    }
    return self;
}

- (void)build {
    SPKPicturePost *story = [SPKPictureContent story];
    SPKPicturePlace([[SPKPicturePhotoView alloc] initWithPost:story], self.canvas, 0.0, 0.0, 0.0, 0.0);
    SPKPicturePlace([SPKPictureShadeView new], self.canvas, 0.0, 0.0, 0.0, 0.0);
    SPKPicturePlace([self progress], self.canvas, 12.0, 14.0, SPKPictureFree, 14.0);
    SPKPicturePlace([self authorOf:story], self.canvas, 20.0, 14.0, SPKPictureFree, 14.0);
    [self addPoll];
    SPKPicturePlace([self buttons], self.canvas, SPKPictureFree, 12.0, 72.0, 12.0);
    SPKPicturePlace([self replyBar], self.canvas, SPKPictureFree, 14.0, 16.0, 16.0);
}

- (UIView *)progress {
    UIView *track = [UIView new];
    track.backgroundColor = [UIColor.whiteColor colorWithAlphaComponent:0.4];
    track.layer.cornerRadius = 1.0;
    SPKPictureSize(track, SPKPictureFree, 2.0);
    UIView *played = [UIView new];
    played.backgroundColor = UIColor.whiteColor;
    played.layer.cornerRadius = 1.0;
    SPKPicturePlace(played, track, 0.0, 0.0, 0.0, SPKPictureFree);
    [played.widthAnchor constraintEqualToAnchor:track.widthAnchor multiplier:0.45].active = YES;
    return track;
}

- (UIView *)authorOf:(SPKPicturePost *)story {
    UILabel *name = SPKPictureLabel(story.author.name, SPKPictureNameFont(), UIColor.whiteColor);
    [name setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *row = SPKPictureRow(@[
        SPKPictureAvatar(story.author, 34.0), name, [self age], SPKPictureSpacer(), SPKPictureIcon(@"more", kSPKStoriesIconSide), SPKPictureIcon(@"xmark", kSPKStoriesIconSide)
    ],
                                     9.0);
    return SPKPictureWhite(row);
}

// Instagram shows the hours; PrimeGram adds the minutes.
- (UIView *)age {
    UIFont *font = [UIFont systemFontOfSize:15.0];
    UIView *hours = SPKPictureLabel(@"3h", font, UIColor.whiteColor);
    hours.alpha = 0.8;
    SPKPicturePart *minutes = [[SPKPicturePart alloc] initWithContent:SPKPictureLabel(@"12m", font, UIColor.whiteColor) rows:@[ _rows.exactTime ]];
    minutes.hiddenAlpha = kSPKStoriesHiddenAlpha;
    UIStackView *text = SPKPictureInset(SPKPictureRow(@[ hours, minutes ], 4.0), 44.0, 0.0, 0.0, 0.0);
    SPKPictureElement *age = [[SPKPictureElement alloc] initWithName:@"Exact story time" content:text rows:@[ _rows.exactTime ]];
    [age addSignAtTrailing:-14.0 top:-1.0];
    return age;
}

#pragma mark - Poll

// One answer, with the badge PrimeGram adds over its top edge.
- (UIView *)answer:(NSString *)answer share:(NSString *)share votes:(NSString *)votes {
    UIColor *ink = [UIColor colorWithRed:0.06 green:0.08 blue:0.10 alpha:1.0];
    UIView *box = [UIView new];
    box.backgroundColor = [UIColor colorWithRed:0.94 green:0.95 blue:0.96 alpha:1.0];
    box.layer.cornerRadius = 10.0;
    SPKPictureSize(box, SPKPictureFree, 40.0);
    UIStackView *text = SPKPictureRow(@[ SPKPictureLabel(share, SPKPictureNameFont(), ink), SPKPictureLabel(answer, [UIFont systemFontOfSize:15.0], ink) ], 5.0);
    text.translatesAutoresizingMaskIntoConstraints = NO;
    [box addSubview:text];
    UIView *badge = SPKPictureBubble(votes, [UIFont systemFontOfSize:11.0], UIColor.whiteColor, ink, 20.0, 8.0);
    SPKPicturePart *part = [[SPKPicturePart alloc] initWithContent:badge rows:@[ _rows.pollVotes ]];
    part.hiddenAlpha = kSPKStoriesHiddenAlpha;
    part.translatesAutoresizingMaskIntoConstraints = NO;
    [box addSubview:part];
    [NSLayoutConstraint activateConstraints:@[
        [text.centerXAnchor constraintEqualToAnchor:box.centerXAnchor],
        [text.centerYAnchor constraintEqualToAnchor:box.centerYAnchor constant:3.0],
        [part.centerXAnchor constraintEqualToAnchor:box.centerXAnchor],
        [part.topAnchor constraintEqualToAnchor:box.topAnchor constant:-11.0],
    ]];
    return box;
}

- (void)addPoll {
    UIView *card = [UIView new];
    card.backgroundColor = UIColor.whiteColor;
    card.layer.cornerRadius = 16.0;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    UILabel *question = SPKPictureLabel(@"Coffee or tea?", SPKPictureNameFont(), UIColor.blackColor);
    question.textAlignment = NSTextAlignmentCenter;
    SPKPicturePlace(question, card, 13.0, 13.0, SPKPictureFree, 13.0);
    UIStackView *answers = SPKPictureRow(@[ [self answer:@"Coffee" share:@"61%" votes:@"38 votes"], [self answer:@"Tea" share:@"39%" votes:@"24 votes"] ], 8.0);
    answers.distribution = UIStackViewDistributionFillEqually;
    SPKPicturePlace(answers, card, SPKPictureFree, 13.0, 13.0, 13.0);
    SPKPictureSize(card, 240.0, 104.0);

    SPKPictureElement *poll = [[SPKPictureElement alloc] initWithName:@"Poll votes" content:card rows:@[ _rows.pollVotes ]];
    [poll addSignAtTrailing:7.0 top:7.0];
    SPKPicturePlace(poll, self.canvas, 150.0, SPKPictureFree, SPKPictureFree, SPKPictureFree);
    [poll.centerXAnchor constraintEqualToAnchor:self.canvas.centerXAnchor].active = YES;
}

#pragma mark - Buttons

- (SPKPictureElement *)buttonNamed:(NSString *)name views:(NSArray<UIView *> *)views rows:(NSArray<SPKSetting *> *)rows {
    SPKPicturePart *part = [[SPKPicturePart alloc] initWithContent:SPKPictureOverlayButton(views) rows:@[ rows.firstObject ]];
    part.hiddenAlpha = kSPKStoriesHiddenAlpha;
    SPKPictureElement *button = [[SPKPictureElement alloc] initWithName:name content:part rows:rows];
    [button addSignAtTrailing:0.0 top:0.0];
    return button;
}

- (UIView *)buttons {
    SPKPicturePart *count = [[SPKPicturePart alloc] initWithContent:SPKPictureLabel(@"3", SPKPictureNameFont(), UIColor.whiteColor) rows:@[ _rows.mentionCount ]];
    count.hiddenAlpha = kSPKStoriesHiddenAlpha;
    return SPKPictureRow(@[
        [self buttonNamed:@"Mute button" views:@[ SPKPictureIcon(@"volume_off", kSPKStoriesIconSide) ] rows:@[ _rows.muteButton ]],
        [self buttonNamed:@"Playback controls" views:@[ SPKPictureLabel(@"2×", SPKPictureNameFont(), UIColor.whiteColor) ] rows:@[ _rows.playbackControls, _rows.keepSpeed ]],
        SPKPictureSpacer(),
        [self buttonNamed:@"Mentions button" views:@[ SPKPictureIcon(@"mention", kSPKStoriesIconSide), count ] rows:@[ _rows.mentionsButton, _rows.mentionCount ]],
        [self buttonNamed:@"Action button" views:@[ SPKPictureIcon(@"action", kSPKStoriesIconSide) ] rows:@[ _rows.actionButton ]],
    ],
                         6.0);
}

- (UIView *)replyBar {
    return SPKPictureWhite(SPKPictureRow(@[ SPKPictureOutlinedField(@"Send message"), SPKPictureIcon(@"heart", kSPKStoriesIconSide), SPKPictureIcon(@"messages", kSPKStoriesIconSide) ], 15.0));
}

@end
