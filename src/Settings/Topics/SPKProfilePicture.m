#import "SPKProfilePicture.h"

#import "../../Utils.h"
#import "../SPKSettingsViewController.h"

static CGFloat const kSPKProfilePictureHeight = 436.0;
static CGFloat const kSPKProfileAvatarSide = 84.0;
static CGFloat const kSPKProfileButtonHeight = 38.0;
static CGFloat const kSPKProfileIconSide = 25.0;

@implementation SPKProfilePictureRows
@end

@implementation SPKProfilePicture {
    SPKProfilePictureRows *_rows;
    NSArray<SPKPicturePost *> *_posts;
    SPKPicturePerson *_person;
    UILabel *_followers;
    UIImageView *_badgeIcon;
    UILabel *_badgeText;
    SPKPictureGridView *_grid;
}

- (instancetype)initWithRows:(SPKProfilePictureRows *)rows {
    if ((self = [super initWithCanvasHeight:kSPKProfilePictureHeight])) {
        _rows = rows;
        _posts = [SPKPictureContent posts];
        _person = _posts.firstObject.author;
        [self build];
        [self finishBuilding];
    }
    return self;
}

- (void)build {
    SPKPicturePlace([self titleBar], self.canvas, 2.0, 14.0, SPKPictureFree, 14.0);
    SPKPicturePlace([self header], self.canvas, 50.0, 12.0, SPKPictureFree, 16.0);
    SPKPicturePlace([self buttons], self.canvas, 187.0, 16.0, SPKPictureFree, 14.0);
    _grid = [[SPKPictureGridView alloc] initWithPosts:_posts];
    SPKPictureElement *grid = [self elementOfRow:_rows.squareGrid content:_grid];
    [grid addSignAtLeading:11.0 top:11.0];
    SPKPicturePlace(grid, self.canvas, 243.0, 0.0, 0.0, 0.0);
}

- (SPKPictureElement *)elementNamed:(NSString *)name content:(UIView *)content rows:(NSArray<SPKSetting *> *)rows {
    return [[SPKPictureElement alloc] initWithName:name content:[[SPKPicturePart alloc] initWithContent:content rows:@[ rows.firstObject ]] rows:rows];
}

// Something Instagram always shows, with a setting of its own.
- (SPKPictureElement *)elementOfRow:(SPKSetting *)row content:(UIView *)content {
    SPKPictureElement *element = [[SPKPictureElement alloc] initWithName:row.title content:content rows:@[ row ]];
    element.staysVisible = YES;
    return element;
}

- (UIView *)titleBar {
    UILabel *name = SPKPictureLabel(_person.name, [UIFont systemFontOfSize:18.0 weight:UIFontWeightSemibold], [SPKUtils SPKColor_InstagramPrimaryText]);
    [name setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    SPKPictureElement *action = [self elementNamed:@"Action button" content:SPKPictureButtonArea(@[ SPKPictureIcon(@"action", kSPKProfileIconSide) ], 48.0) rows:@[ _rows.actionButton ]];
    [action addSignAtTrailing:0.0 top:1.0];
    return SPKPictureRow(@[
        SPKPictureIcon(@"chevron_left", kSPKProfileIconSide), name, SPKPictureSpacer(), action, SPKPictureIcon(@"notification", kSPKProfileIconSide), SPKPictureIcon(@"more", kSPKProfileIconSide)
    ],
                         10.0);
}

#pragma mark - Header

- (UIView *)header {
    UIView *note = SPKPictureBubble(@"Note", [UIFont systemFontOfSize:12.0], [SPKUtils SPKColor_InstagramPrimaryText], [SPKUtils SPKColor_InstagramSecondaryBackground], 30.0, 13.0);
    // Room around it for the finger.
    UIStackView *area = SPKPictureInset(SPKPictureRow(@[ note ], 0.0), 44.0, 8.0, 14.0, 6.0);
    SPKPictureElement *notes = [self elementNamed:@"Notes bubble" content:area rows:@[ _rows.notesBubble ]];
    [notes addSignAtTrailing:6.0 top:0.0];
    SPKPictureElement *avatar = [self elementOfRow:_rows.fullResolution content:SPKPictureAvatar(_person, kSPKProfileAvatarSide)];
    [avatar addSignAtTrailing:0.0 top:2.0];
    UIStackView *photo = SPKPictureColumn(@[ notes, avatar ], 0.0, UIStackViewAlignmentCenter);
    SPKPictureSize(photo, 92.0, SPKPictureFree);

    UILabel *name = SPKPictureLabel(_person.fullName ?: _person.name, [UIFont systemFontOfSize:16.0 weight:UIFontWeightSemibold], [SPKUtils SPKColor_InstagramPrimaryText]);
    [name setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    _followers = [self statistic:nil];
    SPKPictureElement *followers = [self elementOfRow:_rows.exactFollowers content:SPKPictureColumn(@[ _followers, [self caption:@"followers"] ], 0.0, UIStackViewAlignmentLeading)];
    [followers addSignAtTrailing:-13.0 top:-9.0];
    UIStackView *statistics = SPKPictureRow(@[
        SPKPictureColumn(@[ [self statistic:SPKPictureProfileCount(_person.postCount ?: @24, YES)], [self caption:@"posts"] ], 0.0, UIStackViewAlignmentLeading),
        followers
    ],
                                            26.0);
    UIStackView *details = SPKPictureColumn(@[ name, statistics, [self badges] ], 4.0, UIStackViewAlignmentLeading);
    UIStackView *header = SPKPictureRow(@[ photo, details, SPKPictureSpacer() ], 18.0);
    header.alignment = UIStackViewAlignmentTop;
    return header;
}

- (UILabel *)statistic:(NSString *)text {
    return SPKPictureLabel(text, [UIFont systemFontOfSize:17.0 weight:UIFontWeightSemibold], [SPKUtils SPKColor_InstagramPrimaryText]);
}

- (UILabel *)caption:(NSString *)text {
    return SPKPictureLabel(text, [UIFont systemFontOfSize:15.0], [SPKUtils SPKColor_InstagramPrimaryText]);
}

- (UIView *)badges {
    _badgeIcon = SPKPictureIcon(@"user_check", 18.0);
    _badgeText = SPKPictureLabel(@"Follows you", [UIFont systemFontOfSize:13.0 weight:UIFontWeightMedium], [SPKUtils SPKColor_InstagramSecondaryText]);
    SPKPictureElement *follows = [self elementNamed:@"Follows you badge"
                                            content:SPKPictureButtonArea(@[ _badgeIcon, _badgeText ], 44.0)
                                               rows:@[ _rows.followsBadge, _rows.badgeIcon, _rows.badgeText, _rows.coloredBadge ]];
    [follows addSignAtTrailing:-5.0 top:1.0];
    SPKPictureElement *threads = [self elementNamed:@"Threads badge" content:SPKPictureButtonArea(@[ SPKPictureIcon(@"threads", 22.0) ], 44.0) rows:@[ _rows.threadsBadge ]];
    [threads addSignAtTrailing:1.0 top:1.0];
    return SPKPictureRow(@[ follows, threads ], 4.0);
}

#pragma mark - Buttons

- (UIView *)buttonTitled:(NSString *)title color:(UIColor *)color ground:(UIColor *)ground {
    UIView *button = SPKPictureField(title, SPKPictureNameFont(), color, ground, kSPKProfileButtonHeight, 8.0);
    button.layer.cornerRadius = 11.0;
    ((UILabel *)button.subviews.firstObject).textAlignment = NSTextAlignmentCenter;
    return button;
}

- (UIView *)buttons {
    UIColor *gray = [SPKUtils SPKColor_InstagramSecondaryBackground];
    UIView *follow = [self buttonTitled:@"Follow" color:UIColor.whiteColor ground:[SPKUtils SPKColor_InstagramBlue]];
    UIView *message = [self buttonTitled:@"Message" color:[SPKUtils SPKColor_InstagramPrimaryText] ground:gray];
    UIStackView *suggest = SPKPictureInset(SPKPictureRow(@[ SPKPictureIcon(@"user_follow", 21.0) ], 0.0), kSPKProfileButtonHeight, 0.0, 12.5, 0.0);
    suggest.backgroundColor = gray;
    suggest.layer.cornerRadius = 11.0;
    UIView *area = SPKPictureInset(SPKPictureRow(@[ suggest ], 0.0), 44.0, 3.0, 0.0, 3.0);
    SPKPictureElement *suggested = [self elementNamed:@"Suggested accounts" content:area rows:@[ _rows.suggestedAccounts ]];
    [suggested addSignAtTrailing:-5.0 top:-4.0];
    UIStackView *row = SPKPictureRow(@[ follow, message, suggested ], 7.0);
    [follow.widthAnchor constraintEqualToAnchor:message.widthAnchor].active = YES;
    return row;
}

#pragma mark - State

- (void)showFollowers {
    NSNumber *count = _person.followerCount.doubleValue > 0.0 ? _person.followerCount : @12431;
    _followers.text = SPKPictureProfileCount(count, SPKSettingsSwitchRowIsOn(_rows.exactFollowers));
}

// Hidden, the badge keeps both halves, pale.
- (void)showBadge {
    BOOL shown = SPKSettingsSwitchRowIsOn(_rows.followsBadge);
    _badgeIcon.hidden = shown && !SPKSettingsSwitchRowIsOn(_rows.badgeIcon);
    _badgeText.hidden = shown && !SPKSettingsSwitchRowIsOn(_rows.badgeText);
    UIColor *color = SPKSettingsSwitchRowIsOn(_rows.coloredBadge) ? [UIColor colorWithRed:0.30 green:0.75 blue:0.40 alpha:1.0] : [SPKUtils SPKColor_InstagramSecondaryText];
    _badgeIcon.tintColor = color;
    _badgeText.textColor = color;
}

- (void)refreshAnimated:(BOOL)animated {
    [super refreshAnimated:animated];
    [self showFollowers];
    [self showBadge];
    _grid.square = SPKSettingsSwitchRowIsOn(_rows.squareGrid);
    [UIView animateWithDuration:animated ? 0.3 : 0.0 animations:^{
        [self->_grid layoutIfNeeded];
    }];
}

@end
