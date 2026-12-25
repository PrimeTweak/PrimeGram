#import "SPKProfileAnalyzerViewController.h"

#import "../../../Settings/SPKSettingsHelpSheetViewController.h"
#import "../../../Settings/SPKTopicSettingsSupport.h"
#import "../../../Shared/Avatars/SPKAvatarView.h"
#import "../../../Shared/UI/SPKDialog.h"
#import "../../../Shared/UI/SPKMediaChrome.h"
#import "../../../Shared/UI/SPKNotificationCenter.h"
#import "../../../Shared/UI/SPKProgressPillButton.h"
#import "../../../Utils.h"
#import "SPKProfileAnalyzerAutoRefresh.h"
#import "SPKProfileAnalyzerListViewController.h"
#import "SPKProfileAnalyzerModels.h"
#import "SPKProfileAnalyzerService.h"
#import "SPKProfileAnalyzerStorage.h"

#pragma mark - Identity header

@interface SPKPAIdentityHeader : UIView
@property (nonatomic, strong) SPKAvatarView *avatarView;
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, strong) UILabel *usernameLabel;
@property (nonatomic, strong) UIStackView *statsRow;
@property (nonatomic, strong) SPKProgressPillButton *scanButton;
@end

@implementation SPKPAIdentityHeader

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self)
        return self;
    self.backgroundColor = [SPKUtils SPKColor_InstagramGroupedBackground];

    _avatarView = [[SPKAvatarView alloc] initWithFrame:CGRectZero];
    _avatarView.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:_avatarView];

    _nameLabel = [UILabel new];
    _nameLabel.translatesAutoresizingMaskIntoConstraints = NO;
    _nameLabel.font = [UIFont systemFontOfSize:20.0 weight:UIFontWeightBold];
    _nameLabel.textColor = [SPKUtils SPKColor_InstagramPrimaryText];
    _nameLabel.textAlignment = NSTextAlignmentCenter;
    [self addSubview:_nameLabel];

    _usernameLabel = [UILabel new];
    _usernameLabel.translatesAutoresizingMaskIntoConstraints = NO;
    _usernameLabel.font = [UIFont systemFontOfSize:14.0];
    _usernameLabel.textColor = [SPKUtils SPKColor_InstagramSecondaryText];
    _usernameLabel.textAlignment = NSTextAlignmentCenter;
    [self addSubview:_usernameLabel];

    _statsRow = [[UIStackView alloc] init];
    _statsRow.translatesAutoresizingMaskIntoConstraints = NO;
    _statsRow.axis = UILayoutConstraintAxisHorizontal;
    _statsRow.distribution = UIStackViewDistributionFillEqually;
    _statsRow.alignment = UIStackViewAlignmentCenter;
    [self addSubview:_statsRow];

    _scanButton = [[SPKProgressPillButton alloc] initWithFrame:CGRectZero];
    _scanButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:_scanButton];

    [NSLayoutConstraint activateConstraints:@[
        [_avatarView.topAnchor constraintEqualToAnchor:self.topAnchor
                                              constant:20.0],
        [_avatarView.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
        [_avatarView.widthAnchor constraintEqualToConstant:88.0],
        [_avatarView.heightAnchor constraintEqualToConstant:88.0],

        [_nameLabel.topAnchor constraintEqualToAnchor:_avatarView.bottomAnchor
                                             constant:10.0],
        [_nameLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor
                                                 constant:16.0],
        [_nameLabel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor
                                                  constant:-16.0],

        [_usernameLabel.topAnchor constraintEqualToAnchor:_nameLabel.bottomAnchor
                                                 constant:2.0],
        [_usernameLabel.leadingAnchor constraintEqualToAnchor:_nameLabel.leadingAnchor],
        [_usernameLabel.trailingAnchor constraintEqualToAnchor:_nameLabel.trailingAnchor],

        [_statsRow.topAnchor constraintEqualToAnchor:_usernameLabel.bottomAnchor
                                            constant:16.0],
        [_statsRow.leadingAnchor constraintEqualToAnchor:self.leadingAnchor
                                                constant:24.0],
        [_statsRow.trailingAnchor constraintEqualToAnchor:self.trailingAnchor
                                                 constant:-24.0],
        [_statsRow.heightAnchor constraintEqualToConstant:44.0],

        [_scanButton.topAnchor constraintEqualToAnchor:_statsRow.bottomAnchor
                                              constant:16.0],
        [_scanButton.leadingAnchor constraintEqualToAnchor:self.leadingAnchor
                                                  constant:16.0],
        [_scanButton.trailingAnchor constraintEqualToAnchor:self.trailingAnchor
                                                   constant:-16.0],
        [_scanButton.heightAnchor constraintEqualToConstant:48.0],
        [_scanButton.bottomAnchor constraintEqualToAnchor:self.bottomAnchor
                                                  constant:-20.0],
    ]];
    return self;
}

- (UIView *)statColumnValue:(NSString *)value caption:(NSString *)caption {
    UIStackView *col = [[UIStackView alloc] init];
    col.axis = UILayoutConstraintAxisVertical;
    col.alignment = UIStackViewAlignmentCenter;
    col.distribution = UIStackViewDistributionFill;
    col.spacing = 1.0;

    UILabel *v = [UILabel new];
    v.font = [UIFont systemFontOfSize:18.0 weight:UIFontWeightBold];
    v.textColor = [SPKUtils SPKColor_InstagramPrimaryText];
    v.textAlignment = NSTextAlignmentCenter;
    v.text = value;
    [col addArrangedSubview:v];

    UILabel *c = [UILabel new];
    c.font = [UIFont systemFontOfSize:12.0];
    c.textColor = [SPKUtils SPKColor_InstagramSecondaryText];
    c.textAlignment = NSTextAlignmentCenter;
    c.text = caption;
    [col addArrangedSubview:c];

    return col;
}

- (void)setStatsPosts:(NSString *)posts followers:(NSString *)followers following:(NSString *)following {
    for (UIView *v in self.statsRow.arrangedSubviews) {
        [self.statsRow removeArrangedSubview:v];
        [v removeFromSuperview];
    }
    [self.statsRow addArrangedSubview:[self statColumnValue:posts caption:@"Posts"]];
    [self.statsRow addArrangedSubview:[self statColumnValue:followers caption:@"Followers"]];
    [self.statsRow addArrangedSubview:[self statColumnValue:following caption:@"Following"]];
}

@end

#pragma mark - Main VC

@interface SPKProfileAnalyzerViewController ()
@property (nonatomic, strong) UIView *headerContainer;
@property (nonatomic, strong) SPKPAIdentityHeader *header;
@property (nonatomic, strong) SPKProfileAnalyzerReport *report;
@property (nonatomic, strong) NSArray<SPKProfileAnalyzerVisit *> *visits;
@property (nonatomic, copy) NSArray<SPKProfileAnalyzerChangeEvent *> *changeEvents; // latest first
@property (nonatomic, strong, nullable) NSDate *lastScanDate; // the date of the last scan
@property (nonatomic, copy) NSString *selfPK;
@property (nonatomic, copy, nullable) NSString *scanDateText; // "Last scanned…", nil if never
@property (nonatomic, strong, nullable) NSTimer *buttonCycleTimer;
@property (nonatomic, assign) BOOL buttonShowingDate;
@end

@implementation SPKProfileAnalyzerViewController

+ (void)presentFromTop {
    UIViewController *root = UIApplication.sharedApplication.keyWindow.rootViewController;
    while (root.presentedViewController)
        root = root.presentedViewController;
    // Brings the page back if it is already open.
    if ([SPKUtils revealViewControllerMatching:^BOOL(UIViewController *viewController) {
            return [viewController isKindOfClass:[SPKProfileAnalyzerViewController class]];
        }])
        return;
    SPKProfileAnalyzerViewController *analyzer = [SPKProfileAnalyzerViewController new];
    UINavigationController *nav = [[SPKChromeNavigationController alloc] initWithRootViewController:analyzer];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    [root presentViewController:nav animated:YES completion:nil];
}

- (instancetype)init {
    return [super initWithTitle:@"Profile analyzer" sections:@[]];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    // Too few rows for a search.
    self.navigationItem.searchController = nil;
    self.selfPK = [SPKUtils currentUserPK];
    [self buildTableHeader];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(dataChanged:) name:SPKProfileAnalyzerDataDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(progressChanged:) name:SPKProfileAnalyzerProgressDidChangeNotification object:nil];

    [self loadCachedData];
    [self paintHeaderIdentity];
}

- (void)dealloc {
    [self stopButtonCycle];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    // The scan continues when the page closes.
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self loadCachedData];
    [self paintHeaderIdentity];
    [self syncRunningState];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self stopButtonCycle]; // stops while off screen
}

#pragma mark - Header

- (void)buildTableHeader {
    self.headerContainer = [UIView new];
    self.header = [[SPKPAIdentityHeader alloc] init];
    self.header.translatesAutoresizingMaskIntoConstraints = NO;
    [self.headerContainer addSubview:self.header];
    [self.header.scanButton addTarget:self action:@selector(scanTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.header.scanButton setText:@"Run analysis"];

    [NSLayoutConstraint activateConstraints:@[
        [self.header.topAnchor constraintEqualToAnchor:self.headerContainer.topAnchor],
        [self.header.leadingAnchor constraintEqualToAnchor:self.headerContainer.leadingAnchor],
        [self.header.trailingAnchor constraintEqualToAnchor:self.headerContainer.trailingAnchor],
        [self.header.bottomAnchor constraintEqualToAnchor:self.headerContainer.bottomAnchor],
    ]];
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    CGFloat w = self.tableView.bounds.size.width;
    if (w < 1)
        return;
    self.headerContainer.frame = CGRectMake(0, 0, w, 1);
    [self.headerContainer setNeedsLayout];
    [self.headerContainer layoutIfNeeded];
    CGFloat h = [self.headerContainer systemLayoutSizeFittingSize:CGSizeMake(w, UILayoutFittingCompressedSize.height)
                                    withHorizontalFittingPriority:UILayoutPriorityRequired
                                          verticalFittingPriority:UILayoutPriorityFittingSizeLevel]
                    .height;
    CGRect target = CGRectMake(0, 0, w, h);
    if (!CGRectEqualToRect(self.headerContainer.frame, target) || self.tableView.tableHeaderView != self.headerContainer) {
        self.headerContainer.frame = target;
        self.tableView.tableHeaderView = self.headerContainer;
    }
}

static NSString *SPKPACompact(NSInteger n) {
    if (n >= 1000000)
        return [NSString stringWithFormat:@"%.1fM", n / 1000000.0];
    if (n >= 10000)
        return [NSString stringWithFormat:@"%.0fK", n / 1000.0];
    if (n >= 1000)
        return [NSString stringWithFormat:@"%.1fK", n / 1000.0];
    return [NSString stringWithFormat:@"%ld", (long)n];
}

- (void)paintHeaderIdentity {
    NSDictionary *cached = [SPKProfileAnalyzerStorage headerInfoForUserPK:self.selfPK];
    SPKProfileAnalyzerSnapshot *cur = self.report.current;
    // The account is known without any scan.
    NSDictionary *live = [SPKUtils currentUserIdentity];

    NSString *username = cached[@"username"] ?: cur.selfUsername ?: live[@"username"];
    NSString *fullName = cached[@"full_name"] ?: cur.selfFullName ?: live[@"full_name"];
    BOOL haveData = (cached != nil) || (cur != nil);
    NSInteger followers = cached[@"follower_count"] ? [cached[@"follower_count"] integerValue] : cur.followerCount;
    NSInteger following = cached[@"following_count"] ? [cached[@"following_count"] integerValue] : cur.followingCount;
    NSInteger posts = cached[@"media_count"] ? [cached[@"media_count"] integerValue] : cur.mediaCount;
    NSString *picURL = cached[@"profile_pic_url"] ?: cur.selfProfilePicURL ?: live[@"profile_pic_url"];

    self.header.nameLabel.text = fullName.length ? fullName : (username.length ? username : @"Profile analyzer");
    self.header.usernameLabel.text = username.length ? [NSString stringWithFormat:@"@%@", username] : @"";
    [self.header setStatsPosts:haveData ? SPKPACompact(posts) : @"—"
                     followers:haveData ? SPKPACompact(followers) : @"—"
                     following:haveData ? SPKPACompact(following) : @"—"];

    if (cur.scanDate) {
        NSDateFormatter *df = [NSDateFormatter new];
        df.dateStyle = NSDateFormatterMediumStyle;
        df.timeStyle = NSDateFormatterShortStyle;
        df.doesRelativeDateFormatting = YES;
        self.scanDateText = [NSString stringWithFormat:@"Last scanned: %@", [df stringFromDate:cur.scanDate]];
    } else {
        self.scanDateText = nil;
    }

    if (picURL.length && self.selfPK.length) {
        [self.header.avatarView configureWithPK:self.selfPK urlString:picURL];
    }

    [self refreshIdleButton];
    [self.view setNeedsLayout];
}

// The text of the button. It sometimes shows the date of the last scan instead.
- (NSString *)idleButtonCTA {
    return self.report.current ? @"Scan again" : @"Scan now";
}

- (void)refreshIdleButton {
    if (self.header.scanButton.isBusy)
        return; // the scan writes this text
    [self stopButtonCycle];
    self.buttonShowingDate = NO;
    [self.header.scanButton setTextAnimated:[self idleButtonCTA]];
    if (self.scanDateText.length) {
        self.buttonCycleTimer = [NSTimer scheduledTimerWithTimeInterval:3.0
                                                                 target:self
                                                               selector:@selector(cycleButtonTick)
                                                               userInfo:nil
                                                                repeats:YES];
    }
}

- (void)cycleButtonTick {
    if (self.header.scanButton.isBusy || !self.scanDateText.length) {
        [self stopButtonCycle];
        return;
    }
    self.buttonShowingDate = !self.buttonShowingDate;
    [self.header.scanButton setTextAnimated:(self.buttonShowingDate ? self.scanDateText : [self idleButtonCTA])];
}

- (void)stopButtonCycle {
    [self.buttonCycleTimer invalidate];
    self.buttonCycleTimer = nil;
}

#pragma mark - Data

- (void)dataChanged:(NSNotification *)note {
    NSString *pk = note.userInfo[@"user_pk"];
    if (pk.length && self.selfPK.length && ![pk isEqualToString:self.selfPK])
        return;
    [self loadCachedData];
    [self paintHeaderIdentity];
}

- (void)loadCachedData {
    if (!self.selfPK.length)
        self.selfPK = [SPKUtils currentUserPK];
    SPKProfileAnalyzerSnapshot *cur = [SPKProfileAnalyzerStorage currentSnapshotForUserPK:self.selfPK];
    SPKProfileAnalyzerSnapshot *prev = [SPKProfileAnalyzerStorage previousSnapshotForUserPK:self.selfPK];
    self.report = [SPKProfileAnalyzerReport reportFromCurrent:cur previous:prev];
    // "Latest" is what the last scan found, whether it was seen or not.
    self.lastScanDate = cur.scanDate;
    self.visits = [SPKProfileAnalyzerStorage visitedProfilesForUserPK:self.selfPK];
    self.changeEvents = [SPKProfileAnalyzerStorage changeEventsForUserPK:self.selfPK];
    [self replaceSections:[self analyzerSections]];
}

#pragma mark - Rows

- (SPKSetting *)rowWithTitle:(NSString *)title icon:(NSString *)iconName value:(NSString *)value action:(void (^)(void))action {
    SPKSetting *row = [SPKSetting buttonCellWithTitle:title subtitle:nil icon:SPKSettingsIcon(iconName) action:action];
    row.accessoryTextProvider = ^NSString * {
        return value;
    };
    return row;
}

// The people of the last scan.
- (NSArray<SPKSetting *> *)scanRows {
    __weak typeof(self) weakSelf = self;
    SPKSetting * (^row)(NSString *, NSString *, NSArray<SPKProfileAnalyzerUser *> *, SPKPAListKind) = ^SPKSetting *(NSString *title, NSString *iconName, NSArray<SPKProfileAnalyzerUser *> *users, SPKPAListKind kind) {
        return [self rowWithTitle:title icon:iconName value:[NSString stringWithFormat:@"%lu", (unsigned long)users.count] action:^{
            [weakSelf.navigationController pushViewController:[[SPKProfileAnalyzerListViewController alloc] initWithTitle:title users:users kind:kind] animated:YES];
        }];
    };
    return @[
        row(@"Mutual followers", @"user_check", self.report.mutualFollowers, SPKPAListKindUnfollow),
        row(@"Not following you back", @"user_unfollow", self.report.notFollowingYouBack, SPKPAListKindUnfollow),
        row(@"You don't follow back", @"user_follow", self.report.youDontFollowBack, SPKPAListKindFollow)
    ];
}

// Counted from the list of changes, which a new scan never erases. What was not opened yet is
// new.
- (NSArray<SPKSetting *> *)changeRows {
    __weak typeof(self) weakSelf = self;
    SPKSetting * (^row)(NSString *, NSString *, SPKPAChangeType) = ^SPKSetting *(NSString *title, NSString *iconName, SPKPAChangeType type) {
        NSUInteger total = 0, unseen = 0;
        for (SPKProfileAnalyzerChangeEvent *event in self.changeEvents) {
            if (event.type != type)
                continue;
            total++;
            if (!event.seen)
                unseen++;
        }
        NSString *value = unseen > 0 ? [NSString stringWithFormat:@"%lu new", (unsigned long)unseen] : [NSString stringWithFormat:@"%lu", (unsigned long)total];
        return [self rowWithTitle:title icon:iconName value:value action:^{
            [weakSelf openChangeCategory:type title:title];
        }];
    };
    return @[
        row(@"New followers", @"face_happy", SPKPAChangeTypeNewFollower),
        row(@"Lost followers", @"face_sad", SPKPAChangeTypeLostFollower),
        row(@"You started following", @"user_follow", SPKPAChangeTypeStartedFollowing),
        row(@"You unfollowed", @"user_unfollow", SPKPAChangeTypeUnfollowed),
        row(@"Profile updates", @"edit", SPKPAChangeTypeProfileUpdate)
    ];
}

- (NSArray<SPKSetting *> *)trackingRows {
    NSMutableArray<UICommand *> *intervals = [NSMutableArray array];
    for (NSNumber *hours in [SPKProfileAnalyzerAutoRefresh intervalChoices])
        [intervals addObject:SPKChoiceCommand([SPKProfileAnalyzerAutoRefresh titleForIntervalHours:hours.integerValue], nil, @"", hours.stringValue, NO)];
    SPKSetting *autoRefresh = [SPKSetting menuCellWithTitle:@"Auto refresh" icon:SPKSettingsIcon(@"arrow_cw") menu:[UIMenu menuWithChildren:intervals]];
    autoRefresh.helpText = @"Scans again when you open Instagram and the last scan is older than the interval. It needs one manual scan first and pauses in Low Power Mode.";
    autoRefresh.menuValueProvider = ^NSString * {
        return @([SPKProfileAnalyzerAutoRefresh intervalHours]).stringValue;
    };
    autoRefresh.menuChangeHandler = ^(NSString *value) {
        [SPKProfileAnalyzerAutoRefresh setIntervalHours:value.integerValue];
    };

    SPKSetting *trackVisits = SPKSwitchSetting(@"Track visited profiles", @"eye", @"profile_analyzer_track_visits");
    trackVisits.helpText = @"Remembers the profiles you open, so a scan can tell you who is new. The list stays on this device.";
    SPKSettingApplyState(trackVisits, @"Remembers the profiles you open", nil);
    __weak typeof(self) weakSelf = self;
    SPKSetting *visited = [self rowWithTitle:@"Visited profiles" icon:@"history" value:[NSString stringWithFormat:@"%lu", (unsigned long)self.visits.count] action:^{
        [weakSelf openVisitedList];
    }];
    SPKSettingsApplyCondition(@[ visited ], @"Turn on Track visited profiles", ^BOOL {
        return [SPKUtils getBoolPref:@"profile_analyzer_track_visits"];
    });
    return @[ autoRefresh, trackVisits, visited ];
}

// Without a scan, the header is enough.
- (NSArray<NSDictionary *> *)analyzerSections {
    NSString *help = @"A scan saves your followers and following on this device and compares them with the scan before. The changes add up: a new scan never erases them, and the ones you have not opened yet are new.\n\n"
                     @"It runs in the background and tells you when it is done. Instagram limits the requests, so an account with more than 13,000 followers and following cannot be scanned. Nothing is ever uploaded.";
    NSMutableArray<NSDictionary *> *sections = [NSMutableArray array];
    if (self.report.current) {
        [sections addObject:SPKTopicSection(@"This scan", [self scanRows], help)];
        if (self.changeEvents.count > 0)
            [sections addObject:SPKTopicSection(@"Changes", [self changeRows], nil)];
    }
    [sections addObject:SPKTopicSection(@"Tracking", [self trackingRows], sections.count > 0 ? nil : help)];

    __weak typeof(self) weakSelf = self;
    SPKSetting *reset = [SPKSetting buttonCellWithTitle:@"Reset data" subtitle:nil icon:SPKSettingsIcon(@"trash") action:^{
        [weakSelf confirmReset];
    }];
    reset.tintColor = [SPKUtils SPKColor_InstagramDestructive];
    reset.iconTintColor = reset.tintColor;
    reset.userInfo = @{ @"hidesDisclosure" : @YES };
    [sections addObject:SPKTopicSection(@"", @[ reset ], nil)];
    return sections;
}

#pragma mark - Scan

- (void)scanTapped {
    SPKProfileAnalyzerService *svc = [SPKProfileAnalyzerService sharedService];
    if (svc.isRunning)
        return;
    if (!self.selfPK.length)
        self.selfPK = [SPKUtils currentUserPK];

    [self setScanning:YES];

    SPKNotificationPillView *pill = nil;
    if (SPKNotificationIsEnabled(kSPKNotificationProfileAnalyzerComplete)) {
        pill = SPKNotifyProgress(kSPKNotificationProfileAnalyzerComplete, @"Analyzing profile...", ^{
            [[SPKProfileAnalyzerService sharedService] cancel];
        });
        [pill setProgress:0.02f animated:NO];
        // A tap on the banner opens this page.
        pill.onTapWhenProgress = ^{
            [SPKProfileAnalyzerViewController presentFromTop];
        };
    }

    __weak typeof(self) weakSelf = self;
    [svc
        runForSelfWithHeaderInfo:^(NSDictionary *userInfo) {
            [weakSelf paintHeaderIdentity];
        }
        progress:^(NSString *status, double fraction) {
            [pill updateProgressTitle:@"Analyzing profile..." subtitle:status];
            [pill setProgress:(float)fraction animated:YES];
        }
        completion:^(SPKProfileAnalyzerSnapshot *snapshot, NSError *error) {
            [weakSelf setScanning:NO];
            if (error) {
                if (error.code == SPKProfileAnalyzerErrorCancelled) {
                    [pill dismiss];
                } else {
                    [pill showErrorWithTitle:@"Could not finish the scan" subtitle:error.localizedDescription icon:nil];
                    SPKNotificationTriggerHaptic(kSPKNotificationProfileAnalyzerComplete, SPKNotificationToneError);
                }
                return;
            }
            [pill setProgress:1.0f animated:YES];
            [pill showSuccessWithTitle:@"Analysis complete" subtitle:@"Tap to view results" icon:nil];
            pill.onTapWhenCompleted = ^{
                [SPKProfileAnalyzerViewController presentFromTop];
            };
            SPKNotificationTriggerHaptic(kSPKNotificationProfileAnalyzerComplete, SPKNotificationToneSuccess);
            [weakSelf loadCachedData];
            [weakSelf paintHeaderIdentity];
        }];
}

- (void)setScanning:(BOOL)scanning {
    self.header.scanButton.busy = scanning;
    if (scanning) {
        [self stopButtonCycle]; // the scan writes this text
        [self.header.scanButton setTextAnimated:@"Analyzing..."];
        [self.header.scanButton setProgress:MAX(0.02, [SPKProfileAnalyzerService sharedService].currentFraction) animated:NO];
    } else {
        [self refreshIdleButton];
    }
}

- (void)syncRunningState {
    SPKProfileAnalyzerService *svc = [SPKProfileAnalyzerService sharedService];
    if (svc.isRunning) {
        [self setScanning:YES];
        [self.header.scanButton setProgress:svc.currentFraction animated:NO];
        if (svc.currentStatus.length)
            [self.header.scanButton setText:svc.currentStatus];
    } else {
        [self setScanning:NO];
    }
}

- (void)progressChanged:(NSNotification *)note {
    if (![note.userInfo[@"running"] boolValue]) {
        [self setScanning:NO];
        return;
    }
    if (!self.header.scanButton.isBusy)
        [self setScanning:YES];
    [self.header.scanButton setProgress:[note.userInfo[@"fraction"] doubleValue] animated:YES];
    NSString *status = note.userInfo[@"status"];
    if (status.length)
        [self.header.scanButton setText:status];
}

#pragma mark - Pages

- (void)confirmReset {
    [SPKDialog presentFromController:self
                                                  title:@"Reset the profile analyzer"
                                                message:@"Everything the profile analyzer saved is erased."
                                                actions:@[
                                                    [SPKDialogAction actionWithTitle:@"Cancel"
                                                                                style:SPKDialogActionStyleCancel
                                                                              handler:nil],
                                                    [SPKDialogAction actionWithTitle:@"Reset"
                                                                                style:SPKDialogActionStyleDestructive
                                                                              handler:^{
                                                                                  [SPKProfileAnalyzerStorage resetAll];
                                                                                  [self loadCachedData];
                                                                                  [self paintHeaderIdentity];
                                                                              }],
                                                ]];
}

- (void)openVisitedList {
    SPKProfileAnalyzerListViewController *vc =
        [[SPKProfileAnalyzerListViewController alloc] initVisitedListWithTitle:@"Visited profiles"
                                                                        visits:self.visits];
    NSString *owner = self.selfPK;
    vc.onRemoveVisit = ^(SPKProfileAnalyzerVisit *visit) {
        [SPKProfileAnalyzerStorage removeVisitForUserPK:owner visitedPK:visit.user.pk];
    };
    __weak typeof(self) weakSelf = self;
    vc.onClearHistory = ^{
        [SPKProfileAnalyzerStorage clearVisitsForUserPK:owner];
        [weakSelf loadCachedData];
    };
    [self.navigationController pushViewController:vc animated:YES];
}

// The button of each kind of change.
- (SPKPAListKind)listKindForChangeType:(SPKPAChangeType)type {
    switch (type) {
    case SPKPAChangeTypeNewFollower:
        return SPKPAListKindFollow; // may not be followed
    case SPKPAChangeTypeStartedFollowing:
        return SPKPAListKindUnfollow; // followed
    case SPKPAChangeTypeUnfollowed:
        return SPKPAListKindFollow; // not followed
    case SPKPAChangeTypeLostFollower:
        return SPKPAListKindFollow; // checked for each
    case SPKPAChangeTypeProfileUpdate:
        return SPKPAListKindProfileUpdate;
    }
}

// YES when the change comes from the last scan, seen or not.
- (BOOL)eventIsFromLatestScan:(SPKProfileAnalyzerChangeEvent *)event {
    if (!self.lastScanDate || !event.date)
        return NO;
    return [event.date compare:self.lastScanDate] != NSOrderedAscending;
}

// Opens a category in two groups, then marks it as seen.
- (void)openChangeCategory:(SPKPAChangeType)type title:(NSString *)title {
    SPKProfileAnalyzerListViewController *vc;
    // Remembers which change each row comes from, to delete the right one. An account can
    // appear several times.
    NSMapTable<id, SPKProfileAnalyzerChangeEvent *> *eventForItem =
        [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsObjectPointerPersonality | NSPointerFunctionsStrongMemory
                             valueOptions:NSPointerFunctionsObjectPersonality | NSPointerFunctionsStrongMemory];

    if (type == SPKPAChangeTypeProfileUpdate) {
        NSMutableArray *latest = [NSMutableArray array], *previous = [NSMutableArray array];
        for (SPKProfileAnalyzerChangeEvent *e in self.changeEvents) {
            if (e.type != type)
                continue;
            SPKProfileAnalyzerProfileChange *ch = e.asProfileChange;
            if (ch) {
                [eventForItem setObject:e forKey:ch];
                [([self eventIsFromLatestScan:e] ? latest : previous) addObject:ch];
            }
        }
        vc = [[SPKProfileAnalyzerListViewController alloc] initWithTitle:title
                                                    latestProfileUpdates:latest
                                                  previousProfileUpdates:previous];
    } else {
        NSMutableArray *latest = [NSMutableArray array], *previous = [NSMutableArray array];
        for (SPKProfileAnalyzerChangeEvent *e in self.changeEvents) {
            if (e.type != type)
                continue;
            [eventForItem setObject:e forKey:e.user];
            [([self eventIsFromLatestScan:e] ? latest : previous) addObject:e.user];
        }
        vc = [[SPKProfileAnalyzerListViewController alloc] initWithTitle:title
                                                             latestUsers:latest
                                                           previousUsers:previous
                                                                    kind:[self listKindForChangeType:type]];
    }

    __weak typeof(self) weakSelf = self;
    vc.onRemoveEntry = ^(id item) {
        SPKProfileAnalyzerChangeEvent *event = [eventForItem objectForKey:item];
        typeof(self) strongSelf = weakSelf;
        if (!event || !strongSelf)
            return;
        [SPKProfileAnalyzerStorage removeChangeEventsWithIDs:@[ event.eventID ] forUserPK:strongSelf.selfPK];
        [strongSelf loadCachedData];
    };

    [self.navigationController pushViewController:vc animated:YES];
    [SPKProfileAnalyzerStorage markChangeEventsSeenForType:type forUserPK:self.selfPK];
}

@end
