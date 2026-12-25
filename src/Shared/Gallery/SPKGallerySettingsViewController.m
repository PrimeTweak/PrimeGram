#import "../../Shared/UI/SPKDialog.h"
#import "SPKGalleryViewController.h"
#import "SPKGallerySettingsViewController.h"
#import "../../AssetUtils.h"
#import "../../Settings/SPKTopicSettingsSupport.h"
#import "../../Settings/Topics/SPKDataSettingsProvider.h"
#import "../../Utils.h"
#import "../Account/SPKAccountManager.h"
#import "../AutoSave/SPKAutoSaveSettingsViewController.h"
#import "SPKGalleryCoreDataStack.h"
#import "SPKGalleryDeleteViewController.h"
#import "SPKGalleryFile.h"
#import "SPKGalleryGridDensity.h"
#import "SPKGalleryHiddenSources.h"
#import "SPKGalleryImportViewController.h"
#import "SPKGalleryLockViewController.h"
#import "SPKGalleryManager.h"

static NSString *const kFavoritesAtTopKey = @"gallery_show_favorites_top";

@interface SPKGalleryStorageStats : NSObject
@property (nonatomic, assign) NSInteger totalFiles;
@property (nonatomic, assign) NSInteger imageCount;
@property (nonatomic, assign) NSInteger videoCount;
@property (nonatomic, assign) NSInteger audioCount;
@property (nonatomic, assign) long long totalSize;
@end

@implementation SPKGalleryStorageStats
@end

@interface SPKGallerySettingsViewController ()
@property (nonatomic, strong) SPKGalleryStorageStats *stats;
@end

@implementation SPKGallerySettingsViewController

+ (NSArray *)searchSections {
    // Used by the search. Kept, so the rows still work from the results.
    static SPKGallerySettingsViewController *searchOwner;
    searchOwner = [self new];
    [searchOwner reloadStats];
    return [searchOwner buildSections];
}

- (instancetype)init {
    return [super initWithTitle:@"Gallery" sections:@[]];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self reloadStats];
    [self rebuildSections];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadStats];
    [self rebuildSections];
}

// Counts the files and their size without loading them.
- (void)reloadStats {
    SPKGalleryStorageStats *stats = [SPKGalleryStorageStats new];
    self.stats = stats;
    NSManagedObjectContext *ctx = [SPKGalleryCoreDataStack shared].viewContext;
    if (!ctx)
        return;

    NSExpressionDescription *count = [NSExpressionDescription new];
    count.name = @"count";
    count.expression = [NSExpression expressionForFunction:@"count:" arguments:@[ [NSExpression expressionForKeyPath:@"mediaType"] ]];
    count.expressionResultType = NSInteger64AttributeType;
    NSExpressionDescription *size = [NSExpressionDescription new];
    size.name = @"size";
    size.expression = [NSExpression expressionForFunction:@"sum:" arguments:@[ [NSExpression expressionForKeyPath:@"fileSize"] ]];
    size.expressionResultType = NSInteger64AttributeType;

    NSFetchRequest *req = [[NSFetchRequest alloc] initWithEntityName:@"SPKGalleryFile"];
    req.resultType = NSDictionaryResultType;
    req.propertiesToGroupBy = @[ @"mediaType" ];
    req.propertiesToFetch = @[ @"mediaType", count, size ];
    for (NSDictionary *row in [ctx executeFetchRequest:req error:nil] ?: @[]) {
        NSInteger rowCount = [row[@"count"] integerValue];
        stats.totalFiles += rowCount;
        stats.totalSize += [row[@"size"] longLongValue];
        switch ((SPKGalleryMediaType)[row[@"mediaType"] integerValue]) {
        case SPKGalleryMediaTypeAudio:
            stats.audioCount += rowCount;
            break;
        case SPKGalleryMediaTypeVideo:
            stats.videoCount += rowCount;
            break;
        default:
            stats.imageCount += rowCount;
            break;
        }
    }
}

- (NSString *)formattedSize:(long long)bytes {
    return [NSByteCountFormatter stringFromByteCount:bytes countStyle:NSByteCountFormatterCountStyleFile];
}

// From the search, opens from anywhere.
- (UIViewController *)spk_presenter {
    return self.viewIfLoaded.window ? self : topMostController();
}

- (UINavigationController *)spk_navigation {
    UIViewController *presenter = [self spk_presenter];
    return [presenter isKindOfClass:[UINavigationController class]] ? (UINavigationController *)presenter : presenter.navigationController;
}

- (void)rebuildSections {
    if (!self.isViewLoaded)
        return;
    [self replaceSections:[self buildSections]];
}

// A switch over a saved value that means the opposite. The Gallery follows right away.
static SPKSetting *SPKGalleryControlSwitch(NSString *title, NSString *iconName, NSString *disabledKey) {
    SPKSetting *row = SPKSwitchSetting(title, iconName, @"");
    row.switchValueProvider = ^BOOL {
        return ![[NSUserDefaults standardUserDefaults] boolForKey:disabledKey];
    };
    row.switchChangeHandler = ^(BOOL isOn) {
        [[NSUserDefaults standardUserDefaults] setBool:!isOn forKey:disabledKey];
        [[NSNotificationCenter defaultCenter] postNotificationName:kSPKGalleryGridControlsChangedNotification object:nil];
    };
    return row;
}

- (NSArray<SPKSetting *> *)openingRows {
    SPKSetting *openGallery = [SPKSetting buttonCellWithTitle:@"Open Gallery"
                                                     subtitle:nil
                                                         icon:SPKSettingsIcon(@"sparkle_gallery")
                                                       action:^{
                                                           [SPKGalleryViewController presentGallery];
                                                       }];
    // A closed padlock when locked.
    openGallery.iconProvider = ^UIImage * {
        return SPKSettingsIcon([SPKGalleryManager sharedManager].isLockEnabled ? @"lock" : @"sparkle_gallery");
    };
    __weak typeof(self) weakSelf = self;
    openGallery.accessoryTextProvider = ^NSString * {
        NSInteger count = weakSelf.stats.totalFiles;
        return [NSString stringWithFormat:@"%ld file%@", (long)count, count == 1 ? @"" : @"s"];
    };

    SPKSetting *shortcut = [SPKSetting menuCellWithTitle:@"Gallery shortcut" icon:SPKSettingsIcon(@"hand") menu:SPKGalleryShortcutTargetMenu()];
    shortcut.helpText = @"Hold that tab. If Settings shortcut uses it, the Gallery takes the next one.";
    shortcut.searchKeywords = @"quick gallery access long press tab";
    return @[ openGallery, shortcut, SPKAutoSaveRowSetting() ];
}

// What the Gallery shows and how it moves.
- (NSArray<SPKSetting *> *)browsingRows {
    SPKSetting *favorites = SPKSwitchSetting(@"Show favorites at top", @"heart", kFavoritesAtTopKey);
    SPKSettingApplyState(favorites, @"Before everything else", @"In order, with the others");
    favorites.action = ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:@"SPKGalleryFavoritesSortPreferenceChanged" object:nil];
    };

    SPKSetting *flatBrowsing = SPKSwitchSetting(@"Show files from subfolders", @"folder", kSPKGalleryFlatBrowsingKey);
    flatBrowsing.helpText = @"Files from every folder, not only the one you are in.";
    SPKSettingApplyState(flatBrowsing, @"Every folder at once", @"Only the folder you are in");
    flatBrowsing.action = ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:kSPKGalleryBrowsingScopeChangedNotification object:nil];
    };

    SPKSetting *pinFolders = SPKGalleryControlSwitch(@"Pin folder bar", @"pin", kSPKGalleryFolderBarPinDisabledKey);
    pinFolders.helpText = @"Stays at the top as you scroll.";
    pinFolders.searchKeywords = @"subfolder bar";
    SPKSettingApplyState(pinFolders, @"Stays at the top as you scroll", @"Scrolls with the files");

    SPKSetting *pinch = SPKGalleryControlSwitch(@"Pinch to resize grid", @"pinch", kSPKGalleryGridPinchDisabledKey);
    pinch.searchKeywords = @"pinch to zoom columns density";
    SPKSettingApplyState(pinch, @"2, 3 or 4 columns", @"The columns stay the same");

    SPKSetting *onGrid = SPKGalleryControlSwitch(@"On the grid", @"username", kSPKGalleryGridShowSourceUsernameDisabledKey);
    onGrid.helpText = @"Where it comes from. The username shows when there are fewer columns.";
    onGrid.searchKeywords = @"show source and username";
    SPKSetting *fullScreen = SPKSwitchSetting(@"In full screen", @"info", @"gallery_preview_show_metadata");
    fullScreen.helpText = @"Who posted it, and when.";
    fullScreen.searchKeywords = @"show media info author date";
    SPKSetting *labels = SPKGroupSetting(@"Labels", @"tag", SPKGroupWordingThings, @[ onGrid, fullScreen ]);

    return @[ favorites, flatBrowsing, pinFolders, pinch, labels ];
}

- (SPKSetting *)sourcesSetting {
    NSMutableArray<SPKSetting *> *rows = [NSMutableArray array];
    for (NSNumber *value in [SPKGalleryFile allSources]) {
        SPKGallerySource source = (SPKGallerySource)value.integerValue;
        SPKSetting *row = SPKSwitchSetting([SPKGalleryFile labelForSource:source], [SPKGalleryFile symbolNameForSource:source], @"");
        row.invertsSwitchValue = YES;
        row.switchValueProvider = ^BOOL {
            return !SPKGallerySourceIsHidden(source);
        };
        row.switchChangeHandler = ^(BOOL shown) {
            SPKGallerySetSourceHidden(source, !shown);
        };
        [rows addObject:row];
    }
    SPKSetting *sources = SPKGroupSetting(@"Sources", @"grid", SPKGroupWordingThings, rows);
    sources.helpText = @"Hides what comes from a place. Nothing is deleted.";
    sources.searchKeywords = @"hidden sources hide";
    return sources;
}

// Who can see it.
- (NSArray<SPKSetting *> *)privacyRows {
    __weak typeof(self) weakSelf = self;
    SPKSetting *accountFilter = SPKSwitchSetting(@"Current account only", @"user_circle", @"gallery_filter_current_account");
    accountFilter.helpText = @"Only what was saved with this account.";
    accountFilter.searchKeywords = @"this account only";
    SPKSettingApplyState(accountFilter, @"Only what this account saved", @"The files of every account");
    accountFilter.action = ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:SPKGalleryHiddenSourcesDidChangeNotification object:nil];
        if ([SPKUtils getBoolPref:@"gallery_filter_current_account"])
            [weakSelf promptClaimUnassignedFiles];
    };

    SPKSetting *changePasscode = [SPKSetting buttonCellWithTitle:@"Change passcode"
                                                        subtitle:nil
                                                            icon:SPKSettingsIcon(@"key")
                                                          action:^{
                                                              [SPKGalleryLockViewController presentMode:SPKGalleryLockModeChangePasscode
                                                                                     fromViewController:[weakSelf spk_presenter]
                                                                                             completion:^(BOOL success){
                                                                                             }];
                                                          }];
    SPKSettingsApplyCondition(@[ changePasscode ], @"Turn on Passcode lock", ^BOOL {
        return [SPKGalleryManager sharedManager].isLockEnabled;
    });

    SPKSetting *lockSwitch = SPKSwitchSetting(@"Passcode lock", @"lock", @"");
    lockSwitch.searchKeywords = @"gallery passcode lock face id";
    lockSwitch.switchValueProvider = ^BOOL {
        return [SPKGalleryManager sharedManager].isLockEnabled;
    };
    __weak SPKSetting *weakLockSwitch = lockSwitch;
    lockSwitch.switchChangeHandler = ^(BOOL isOn) {
        [weakSelf setLockRow:weakLockSwitch enabled:isOn];
    };
    SPKSettingApplyState(lockSwitch, @"Asks for a code to open", @"Opens without a code");
    SPKSettingApplyPanel(lockSwitch, @[ changePasscode ], NO, ^NSArray * {
        return @[ SPKTopicSection(@"", @[ changePasscode ], nil) ];
    });

    return @[ accountFilter, lockSwitch, [self sourcesSetting] ];
}

// What happens to the files. Deleting is last.
- (NSArray<SPKSetting *> *)fileRows {
    SPKSetting *replaceOriginal = SPKSwitchSetting(@"Ask to replace original", @"left_right", @"trim_gallery_prompt_replace");
    replaceOriginal.helpText = @"When you edit a file. Off always keeps the original.";
    SPKSettingApplyState(replaceOriginal, @"When you edit a file", @"The original is always kept");

    __weak typeof(self) weakSelf = self;
    SPKSetting *import = [SPKSetting buttonCellWithTitle:@"Import media"
                                                subtitle:nil
                                                    icon:SPKSettingsIcon(@"photo_grid_add")
                                                  action:^{
                                                      SPKGalleryImportViewController *vc = [[SPKGalleryImportViewController alloc] initWithDestinationFolderPath:weakSelf.importDestinationFolderPath];
                                                      [[weakSelf spk_navigation] pushViewController:vc animated:YES];
                                                  }];
    import.helpText = @"From the Files app. Regram exports and MediaVault.zip work too.";

    SPKSetting *delete = [SPKSetting buttonCellWithTitle:@"Delete files"
                                                subtitle:nil
                                                    icon:SPKSettingsIcon(@"trash")
                                                  action:^{
                                                      SPKGalleryDeleteViewController *vc = [SPKGalleryDeleteViewController new];
                                                      vc.onDidDelete = ^{
                                                          [weakSelf reloadStats];
                                                          [weakSelf rebuildSections];
                                                          [[NSNotificationCenter defaultCenter] postNotificationName:@"SPKGalleryFavoritesSortPreferenceChanged" object:nil];
                                                      };
                                                      [[weakSelf spk_navigation] pushViewController:vc animated:YES];
                                                  }];
    delete.tintColor = [SPKUtils SPKColor_InstagramDestructive];
    delete.iconTintColor = [SPKUtils SPKColor_InstagramDestructive];

    return @[ replaceOriginal, import, SPKGalleryBackupSetting(), delete ];
}

- (SPKSetting *)storageBar {
    SPKGalleryStorageStats *stats = self.stats;
    return [SPKSetting storageBarCellWithFractions:@[ @(stats.imageCount), @(stats.videoCount), @(stats.audioCount) ]
                                             value:[self formattedSize:stats.totalSize]
                                            legend:[NSString stringWithFormat:@"%ld photo%@ · %ld video%@ · %ld audio",
                                                                              (long)stats.imageCount, stats.imageCount == 1 ? @"" : @"s",
                                                                              (long)stats.videoCount, stats.videoCount == 1 ? @"" : @"s",
                                                                              (long)stats.audioCount]];
}

- (NSArray *)buildSections {
    return @[
        SPKTopicSection(@"", [self openingRows], nil),
        SPKTopicSection(@"Browsing", [self browsingRows], nil),
        SPKTopicSection(@"Privacy", [self privacyRows], nil),
        SPKTopicSection(@"Files", [self fileRows], nil),
        SPKTopicSection(@"", @[ [self storageBar] ], nil)
    ];
}

- (void)promptClaimUnassignedFiles {
    NSString *pk = [SPKAccountManager currentAccountPK];
    if (pk.length == 0)
        return;
    NSUInteger count = [SPKGalleryFile unassignedFileCount];
    if (count == 0)
        return;

    NSString *username = [SPKAccountManager currentAccountUsername];
    NSString *who = username.length > 0 ? [@"@" stringByAppendingString:username] : @"this account";
    NSString *message = [NSString stringWithFormat:@"%lu existing file%@ %@ no account and won't show under Current account only. Assign %@ to %@?",
                                                   (unsigned long)count,
                                                   count == 1 ? @"" : @"s",
                                                   count == 1 ? @"has" : @"have",
                                                   count == 1 ? @"it" : @"them",
                                                   who];

    [SPKDialog presentFromController:[self spk_presenter]
                                                  title:@"Claim existing files"
                                                message:message
                                                actions:@[
                                                    [SPKDialogAction actionWithTitle:@"Not now"
                                                                                style:SPKDialogActionStyleCancel
                                                                              handler:nil],
                                                    [SPKDialogAction actionWithTitle:@"Assign"
                                                                                style:SPKDialogActionStyleDefault
                                                                              handler:^{
                                                                                  [SPKGalleryFile claimUnassignedFilesForAccountPK:pk username:username];
                                                                                  [[NSNotificationCenter defaultCenter] postNotificationName:SPKGalleryHiddenSourcesDidChangeNotification object:nil];
                                                                              }]
                                                ]];
}

- (void)setLockRow:(SPKSetting *)row enabled:(BOOL)enabled {
    SPKGalleryManager *mgr = [SPKGalleryManager sharedManager];
    if (enabled && !mgr.isLockEnabled) {
        __weak typeof(self) weakSelf = self;
        [SPKGalleryLockViewController presentMode:SPKGalleryLockModeSetPasscode
                               fromViewController:[self spk_presenter]
                                       completion:^(BOOL success) {
                                           [weakSelf rebuildSections];
                                           SPKSettingsAnnounceSwitch(row, YES);
                                       }];
        return;
    }

    if (enabled && mgr.isLockEnabled) {
        [self rebuildSections];
        return;
    }

    if (!enabled && !mgr.isLockEnabled) {
        [self rebuildSections];
        return;
    }

    [SPKDialog presentFromController:[self spk_presenter]
                                                  title:@"Turn off the gallery passcode"
                                                message:@"The Gallery opens without a passcode. No file is deleted."
                                                actions:@[
                                                    [SPKDialogAction actionWithTitle:@"Cancel"
                                                                                style:SPKDialogActionStyleCancel
                                                                              handler:^{
                                                                                  [self rebuildSections];
                                                                              }],
                                                    [SPKDialogAction actionWithTitle:@"Disable"
                                                                                style:SPKDialogActionStyleDestructive
                                                                              handler:^{
                                                                                  [mgr removePasscode];
                                                                                  [self rebuildSections];
                                                                                  SPKSettingsAnnounceSwitch(row, NO);
                                                                              }],
                                                ]];
}

@end
