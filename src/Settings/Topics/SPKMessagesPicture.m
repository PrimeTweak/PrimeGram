#import "SPKMessagesPicture.h"

#import "../../Utils.h"

static CGFloat const kSPKMessagesPictureHeight = 448.0;
static CGFloat const kSPKMessagesNoteWidth = 78.0;
static CGFloat const kSPKMessagesNoteSide = 64.0;
static CGFloat const kSPKMessagesIconSide = 25.0;
static CGFloat const kSPKMessagesMutedSide = 44.0;

@implementation SPKMessagesPictureRows
@end

@implementation SPKMessagesPicture {
    SPKMessagesPictureRows *_rows;
}

- (instancetype)initWithRows:(SPKMessagesPictureRows *)rows {
    if ((self = [super initWithCanvasHeight:kSPKMessagesPictureHeight sceneTitles:@[ @"Inbox", @"Chat" ]])) {
        _rows = rows;
        [self buildInbox:self.scenes.firstObject];
        [self buildChat:self.scenes.lastObject];
        [self finishBuilding];
    }
    return self;
}

- (SPKPictureElement *)elementNamed:(NSString *)name content:(UIView *)content rows:(NSArray<SPKSetting *> *)rows {
    return [[SPKPictureElement alloc] initWithName:name content:[[SPKPicturePart alloc] initWithContent:content rows:@[ rows.firstObject ]] rows:rows];
}

#pragma mark - Inbox

- (void)buildInbox:(UIView *)scene {
    NSArray<SPKPicturePerson *> *people = [SPKPictureContent storyPeople];
    UILabel *name = SPKPictureLabel(people.firstObject.name, [UIFont systemFontOfSize:20.0 weight:UIFontWeightBold], [SPKUtils SPKColor_InstagramPrimaryText]);
    [name setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    SPKPicturePlace(SPKPictureInset(SPKPictureRow(@[ name, SPKPictureSpacer(), SPKPictureIcon(@"edit", kSPKMessagesIconSide) ], 8.0), 28.0, 0.0, 0.0, 0.0),
                    scene, 13.0, 16.0, SPKPictureFree, 16.0);

    UIStackView *notes = SPKPictureRow(@[ [self notesOf:people], [self friendsMap] ], 4.0);
    notes.alignment = UIStackViewAlignmentBottom;
    SPKPicturePlace(notes, scene, 54.0, 8.0, SPKPictureFree, SPKPictureFree);

    NSMutableArray<UIView *> *chats = [NSMutableArray array];
    for (SPKPicturePerson *person in [SPKPictureContent chatPeople]) {
        UIImageView *camera = SPKPictureSymbol(@"camera", 22.0);
        camera.tintColor = [SPKUtils SPKColor_InstagramSecondaryText];
        // Real chats show who, never what was said.
        UIStackView *chat = SPKPicturePersonRow(person, person.fullName ?: person.name, person.line ?: person.name, camera, 44.0, 6.0, 16.0, 6.0);
        if (chats.count == 0)
            [self addMutedIconTo:chat before:camera];
        [chats addObject:chat];
    }
    [chats addObject:[self suggestedChat]];
    SPKPicturePlace(SPKPictureColumn(chats, 0.0, UIStackViewAlignmentFill), scene, 160.0, 0.0, SPKPictureFree, 0.0);
}

// Where Instagram puts it: right after the second line of the chat.
- (void)addMutedIconTo:(UIStackView *)chat before:(UIView *)camera {
    UIImageView *icon = SPKPictureIcon(@"notification_off", 13.0);
    icon.tintColor = [SPKUtils SPKColor_InstagramSecondaryText];
    UIStackView *content = SPKPictureInset(SPKPictureRow(@[ icon, SPKPictureSpacer() ], 0.0), kSPKMessagesMutedSide, 0.0, 0.0, 0.0);
    SPKPictureElement *muted = [self elementNamed:@"Muted icon" content:content rows:@[ _rows.mutedIcon ]];
    [muted addSignAtLeading:16.0 top:12.5];
    SPKPictureSize(muted, kSPKMessagesMutedSide, SPKPictureFree);
    muted.translatesAutoresizingMaskIntoConstraints = NO;
    [chat addSubview:muted];
    UIStackView *names = chat.arrangedSubviews[1];
    UIView *line = names.arrangedSubviews.lastObject;
    [NSLayoutConstraint activateConstraints:@[
        [muted.leadingAnchor constraintEqualToAnchor:line.trailingAnchor constant:4.0],
        [muted.centerYAnchor constraintEqualToAnchor:line.centerYAnchor],
        [muted.trailingAnchor constraintLessThanOrEqualToAnchor:camera.leadingAnchor],
    ]];
}

- (UIView *)notesOf:(NSArray<SPKPicturePerson *> *)people {
    NSMutableArray<UIView *> *columns = [NSMutableArray array];
    for (SPKPicturePerson *person in [people subarrayWithRange:NSMakeRange(0, MIN(people.count, 3))]) {
        UIView *note = SPKPictureBubble(person.line ?: @"Note", [UIFont systemFontOfSize:11.0], [SPKUtils SPKColor_InstagramPrimaryText], [SPKUtils SPKColor_InstagramSecondaryBackground], 25.0, 9.0);
        UIStackView *column = SPKPictureColumn(@[ note, SPKPictureAvatar(person, kSPKMessagesNoteSide) ], 5.0, UIStackViewAlignmentCenter);
        SPKPictureSize(column, kSPKMessagesNoteWidth, SPKPictureFree);
        [columns addObject:column];
    }
    UIStackView *tray = SPKPictureInset(SPKPictureRow(columns, 10.0), 94.0, 0.0, 5.0, 0.0);
    SPKPictureElement *notes = [self elementNamed:@"Notes tray" content:tray rows:@[ _rows.notesTray, _rows.noteText, _rows.downloadNotesAudio ]];
    [notes addSignAtLeading:2.0 top:-4.0];
    return notes;
}

- (UIView *)friendsMap {
    UIView *map = SPKPictureInset(SPKPictureRow(@[ SPKPictureIcon(@"map", 27.0) ], 0.0), kSPKMessagesNoteSide, 0.0, (kSPKMessagesNoteSide - 27.0) / 2.0, 0.0);
    map.backgroundColor = [UIColor colorWithRed:0.35 green:0.72 blue:0.47 alpha:0.3];
    map.layer.cornerRadius = kSPKMessagesNoteSide / 2.0;
    SPKPictureElement *element = [self elementNamed:@"Friends map" content:map rows:@[ _rows.friendsMap ]];
    [element addSignAtTrailing:-1.0 top:-2.0];
    return element;
}

- (UIView *)suggestedChat {
    UILabel *title = SPKPictureLabel(@"Suggested", SPKPictureNameFont(), [SPKUtils SPKColor_InstagramPrimaryText]);
    SPKPicturePerson *person = [SPKPictureContent exampleNamed:@"blue.sky" sample:SPKPictureSampleRocket line:nil];
    UIStackView *content = SPKPictureColumn(@[
        SPKPictureInset(SPKPictureRow(@[ title, SPKPictureSpacer() ], 0.0), 30.0, 8.0, 16.0, 2.0),
        SPKPicturePersonRow(person, person.name, @"Tap to chat", SPKPictureSpacer(), 44.0, 6.0, 16.0, 6.0)
    ],
                                            0.0, UIStackViewAlignmentFill);
    SPKPictureElement *chats = [self elementNamed:@"Suggested chats" content:content rows:@[ _rows.suggestedChats ]];
    [chats addSignAtLeading:5.0 top:27.0];
    return chats;
}

#pragma mark - Chat

// An example from end to end, so no words are put in a real person's mouth.
- (void)buildChat:(UIView *)scene {
    SPKPicturePlace([self chatHeader], scene, 9.0, 16.0, SPKPictureFree, 4.0);
    SPKPicturePlace([self bubble:@"See you at 6?"], scene, 71.0, 16.0, SPKPictureFree, SPKPictureFree);
    UIView *mine = SPKPictureBubble(@"On my way", [UIFont systemFontOfSize:15.0], UIColor.whiteColor, [UIColor colorWithRed:0.42 green:0.30 blue:0.96 alpha:1.0], 39.0, 15.0);
    SPKPicturePlace(mine, scene, 118.0, SPKPictureFree, SPKPictureFree, 16.0);

    UIImageView *undo = SPKPictureIcon(@"undo_circle", 20.0);
    undo.tintColor = [SPKUtils SPKColor_InstagramSecondaryText];
    UIStackView *unsent = SPKPictureInset(SPKPictureRow(@[ [self bubble:@"Never mind"], undo ], 7.0), 44.0, 0.0, 0.0, 0.0);
    SPKPictureElement *kept = [self elementNamed:@"Unsent messages" content:unsent rows:@[ _rows.keepUnsent, _rows.logDeleted, _rows.logReactions, _rows.skipExcluded, _rows.backgroundNotification ]];
    [kept addSignAtLeading:-7.0 top:-5.0];
    SPKPicturePlace(kept, scene, 166.0, 16.0, SPKPictureFree, SPKPictureFree);

    SPKPicturePhotoView *photo = [[SPKPicturePhotoView alloc] initWithSample:SPKPictureSampleImage(SPKPictureSampleCat)];
    photo.layer.cornerRadius = 18.0;
    SPKPictureSize(photo, 150.0, 92.0);
    SPKPicturePlace(photo, scene, 220.0, 16.0, SPKPictureFree, SPKPictureFree);

    UILabel *blend = SPKPictureLabel(@"Reels blend", [UIFont systemFontOfSize:15.0], [SPKUtils SPKColor_InstagramPrimaryText]);
    UIStackView *pill = SPKPictureInset(SPKPictureRow(@[ SPKPictureIcon(@"blend", 22.0), blend ], 7.0), 44.0, 0.0, 15.0, 0.0);
    pill.backgroundColor = [SPKUtils SPKColor_InstagramSecondaryBackground];
    pill.layer.cornerRadius = 22.0;
    SPKPictureElement *reelsBlend = [self elementNamed:@"Reels blend" content:pill rows:@[ _rows.reelsBlend ]];
    [reelsBlend addSignAtTrailing:-6.0 top:-6.0];
    SPKPicturePlace(reelsBlend, scene, SPKPictureFree, 16.0, 66.0, SPKPictureFree);

    SPKPicturePlace([self messageField], scene, SPKPictureFree, 16.0, 12.0, 16.0);
}

- (UIView *)bubble:(NSString *)text {
    return SPKPictureBubble(text, [UIFont systemFontOfSize:15.0], [SPKUtils SPKColor_InstagramPrimaryText], [SPKUtils SPKColor_InstagramSecondaryBackground], 39.0, 15.0);
}

- (UIView *)chatHeader {
    SPKPicturePerson *person = [SPKPictureContent exampleNamed:@"mia.cat" sample:SPKPictureSampleCat line:nil];
    NSMutableArray<UIView *> *views = [NSMutableArray arrayWithObjects:SPKPictureAvatar(person, 38.0), SPKPictureNames(person.name, @"Active 2h ago"), SPKPictureSpacer(), nil];
    NSArray<NSArray *> *buttons = @[ @[ @"Flag button", @"flag", _rows.flagButton ], @[ @"Audio call", @"call", _rows.audioCall ], @[ @"Video call", @"video", _rows.videoCall ] ];
    for (NSArray *button in buttons) {
        SPKPictureElement *element = [self elementNamed:button[0] content:SPKPictureButtonArea(@[ SPKPictureIcon(button[1], kSPKMessagesIconSide) ], 48.0) rows:@[ button[2] ]];
        [element addSignAtTrailing:1.0 top:1.0];
        [views addObject:element];
    }
    UIStackView *header = SPKPictureRow(views, 0.0);
    [header setCustomSpacing:10.0 afterView:views.firstObject];
    return header;
}

- (UIView *)messageField {
    UILabel *hint = SPKPictureLabel(@"Message", [UIFont systemFontOfSize:15.0], [SPKUtils SPKColor_InstagramSecondaryText]);
    UIStackView *field = SPKPictureInset(SPKPictureRow(@[
                                             hint, SPKPictureSpacer(), SPKPictureIcon(@"voice", kSPKMessagesIconSide), SPKPictureIcon(@"photo", kSPKMessagesIconSide), SPKPictureIcon(@"plus", kSPKMessagesIconSide)
                                         ],
                                                       13.0),
                                         46.0, 0.0, 15.0, 0.0);
    field.backgroundColor = [SPKUtils SPKColor_InstagramSecondaryBackground];
    field.layer.cornerRadius = 23.0;
    return field;
}

@end
