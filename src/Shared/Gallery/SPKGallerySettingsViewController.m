#import "../../Shared/UI/SPKDialog.h"
#import "SPKGalleryViewController.h"
#import "SPKGallerySettingsViewController.h"
#import "../../AssetUtils.h"
#import "../../Settings/SPKTopicSettingsSupport.h"
#import "../../Settings/Topics/SPKDataSettingsProvider.h"
#import "../../Utils.h"
#import "../Account/SPKAccountManager.h"
#import "../AutoSave/SPKAutoSave.h"
#import "../AutoSave/SPKAutoSaveFilter.h"
#import "../AutoSave/SPKAutoSaveSettingsViewController.h"
#import "../Instants/SPKInstantsAutoSave.h"
#import "../Messages/SPKDirectAutoSave.h"
#import "../Stories/SPKStoryAutoSave.h"
#import "../UI/SPKIGAlertPresenter.h"
#import "SPKGalleryCoreDataStack.h"
#import "SPKGalleryDeleteViewController.h"
#import "SPKGalleryFile.h"
#import "SPKGalleryGridDensity.h"
#import "SPKGalleryHiddenSources.h"
#import "SPKGalleryImportViewController.h"
#import "SPKGalleryLockViewController.h"
#import "SPKGalleryManager.h"

@interface SPKGalleryHiddenSourcesViewController : SPKSettingsViewController
@end

@implementation SPKGalleryHiddenSourcesViewController

- (instancetype)init {
    return [super initWithTitle:@"Hidden sources" sections:@[]];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self rebuildSections];
}

- (void)rebuildSections {
    NSMutableArray<SPKSetting *> *rows = [NSMutableArray array];
    NSArray<NSNumber *> *sources = @[
        @(SPKGallerySourceFeed),
        @(SPKGallerySourceStories),
        @(SPKGallerySourceReels),
        @(SPKGallerySourceProfile),
        @(SPKGallerySourceDMs),
        @(SPKGallerySourceThumbnail),
        @(SPKGallerySourceInstants),
        @(SPKGallerySourceAudioPage),
        @(SPKGallerySourceComments),
        @(SPKGallerySourceOther),
    ];
    for (NSNumber *sourceValue in sources) {
        SPKGallerySource source = (SPKGallerySource)sourceValue.integerValue;
        SPKSetting *row = [SPKSetting switchCellWithTitle:[SPKGalleryFile labelForSource:source]
                                                     icon:SPKSettingsIcon([SPKGalleryFile symbolNameForSource:source])
                                              defaultsKey:@""];
        row.switchValueProvider = ^BOOL {
            return SPKGallerySourceIsHidden(source);
        };
        row.switchChangeHandler = ^(BOOL hidden) {
            SPKGallerySetSourceHidden(source, hidden);
        };
        [rows addObject:row];
    }
    [self replaceSections:@[ SPKTopicSection(@"Sources", rows, @"Hidden sources stay stored in Gallery and remain available to maintenance, export, and duplicate detection.") ]];
}

@end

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

// What is saved automatically, for this account.
static NSString *SPKGalleryAutoSaveSummary(void) {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    if (SPKAutoSaveFilterEnabled(SPKStoryAutoSaveFilterConfig()))
        [names addObject:@"Stories"];
    if (SPKAutoSaveFilterEnabled(SPKDirectAutoSaveFilterConfig()))
        [names addObject:@"Messages"];
    if (SPKAutoSaveFilterEnabled(SPKInstantsAutoSaveFilterConfig()))
        [names addObject:@"Instants"];
    if (names.count == 0)
        return @"Off";
    // Only when the Gallery receives it.
    if (SPKAutoSaveDestination() == SPKDownloadDestinationPhotos)
        return @"To Photos";
    return [names componentsJoinedByString:@", "];
}

static SPKSetting *SPKGalleryAutoSaveRow(void) {
    // Opens the auto-save page.
    SPKSetting *row = [SPKSetting navigationCellWithTitle:@"Auto-save"
                                                 subtitle:@""
                                                     icon:SPKSettingsIcon(@"download")
                                           viewController:[SPKAutoSaveSettingsViewController new]];
    row.accessoryTextProvider = ^NSString * {
        return SPKGalleryAutoSaveSummary();
    };
    row.helpText = @"Shows what saves to the Gallery on its own as you browse. Each one is set up in Downloads › Auto-save.";
    return row;
}

static SPKSetting *SPKGalleryBackUpRow(void) {
    SPKSetting *row = [SPKSetting navigationCellWithTitle:@"Back up Gallery"
                                                 subtitle:@""
                                                     icon:SPKSettingsIcon(@"cloud")
                                           viewController:SPKDataGalleryExportViewController()];
    row.helpText = @"Exports the Gallery to a file you can keep or restore on another install. Settings and other data can be added before exporting.";
    return row;
}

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

- (NSArray *)buildSections {
    NSMutableArray *sections = [NSMutableArray array];

    SPKSetting *favoritesRow = [SPKSetting switchCellWithTitle:@"Show favorites at top" icon:SPKSettingsIcon(@"heart") defaultsKey:kFavoritesAtTopKey];
    favoritesRow.action = ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:@"SPKGalleryFavoritesSortPreferenceChanged" object:nil];
    };
    // The saved value is the opposite of the switch.
    SPKSetting *pinFolderRow = [SPKSetting switchCellWithTitle:@"Pin folder bar" icon:SPKSettingsIcon(@"pin") defaultsKey:@""];
    pinFolderRow.helpText = @"Keep the subfolder bar pinned to the top while scrolling.";
    pinFolderRow.switchValueProvider = ^BOOL {
        return ![[NSUserDefaults standardUserDefaults] boolForKey:kSPKGalleryFolderBarPinDisabledKey];
    };
    pinFolderRow.switchChangeHandler = ^(BOOL isOn) {
        [[NSUserDefaults standardUserDefaults] setBool:!isOn forKey:kSPKGalleryFolderBarPinDisabledKey];
        [[NSNotificationCenter defaultCenter] postNotificationName:kSPKGalleryGridControlsChangedNotification object:nil];
    };
    SPKSetting *flatBrowsingRow = [SPKSetting switchCellWithTitle:@"Show files from subfolders" icon:SPKSettingsIcon(@"folder") defaultsKey:kSPKGalleryFlatBrowsingKey];
    flatBrowsingRow.helpText = @"Show files from every folder, not only the one you're in.";
    flatBrowsingRow.action = ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:kSPKGalleryBrowsingScopeChangedNotification object:nil];
    };
    SPKSetting *openGalleryRow = [SPKSetting buttonCellWithTitle:@"Open Gallery"
                                                        subtitle:nil
                                                            icon:SPKSettingsIcon(@"sparkle_gallery")
                                                          action:^{
                                                              [SPKGalleryViewController presentGallery];
                                                          }];
    // A closed padlock when locked.
    openGalleryRow.iconProvider = ^UIImage * {
        return SPKSettingsIcon([SPKGalleryManager sharedManager].isLockEnabled ? @"lock" : @"sparkle_gallery");
    };
    // These rows open the Gallery.
    SPKSetting *shortcutRow = SPKSettingApplySelectedMenuIcon([SPKSetting menuCellWithTitle:@"Gallery shortcut"
                                                                                       icon:SPKSettingsIcon(@"circle_off")
                                                                                       menu:SPKGalleryShortcutTargetMenu()],
                                                               SPKSettingsIcon(@"circle_off"));
    shortcutRow.helpText = @"Hold this tab to open the Gallery. If Settings shortcut, in Tools, already uses it, the Gallery takes the next tab.";
    shortcutRow.searchKeywords = @"quick gallery access long press tab";
    [sections addObject:SPKTopicSection(@"", @[ openGalleryRow, shortcutRow, SPKGalleryAutoSaveRow() ], nil)];

    SPKSetting *replaceOriginalRow = [SPKSetting switchCellWithTitle:@"Ask to replace original"
                                                                icon:SPKSettingsIcon(@"left_right")
                                                         defaultsKey:@"trim_gallery_prompt_replace"];
    replaceOriginalRow.helpText = @"When you edit an item, ask whether to replace the original. Off always keeps it.";

    SPKSetting *accountFilterRow = [SPKSetting switchCellWithTitle:@"Current account only" icon:SPKSettingsIcon(@"user_circle") defaultsKey:@"gallery_filter_current_account"];
    accountFilterRow.helpText = @"Show only media saved while logged into the current account.";
    accountFilterRow.searchKeywords = @"this account only";
    __weak typeof(self) weakAccountSelf = self;
    accountFilterRow.action = ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:SPKGalleryHiddenSourcesDidChangeNotification object:nil];
        if ([SPKUtils getBoolPref:@"gallery_filter_current_account"]) {
            [weakAccountSelf promptClaimUnassignedFiles];
        }
    };
    SPKSetting *hiddenSourcesRow = [SPKSetting navigationCellWithTitle:@"Hidden sources"
                                                              subtitle:@""
                                                                  icon:SPKSettingsIcon(@"eye_off")
                                                        viewController:[SPKGalleryHiddenSourcesViewController new]];
    hiddenSourcesRow.helpText = @"Keep sources out of the grid without deleting anything.";

    // The saved value is the opposite of the switch.
    SPKSetting *pinchRow = [SPKSetting switchCellWithTitle:@"Pinch to resize grid" icon:SPKSettingsIcon(@"pinch") defaultsKey:@""];
    pinchRow.helpText = @"Pinch the grid to change density (2, 3 or 5 columns).";
    pinchRow.searchKeywords = @"pinch to zoom columns density";
    pinchRow.switchValueProvider = ^BOOL {
        return ![[NSUserDefaults standardUserDefaults] boolForKey:kSPKGalleryGridPinchDisabledKey];
    };
    pinchRow.switchChangeHandler = ^(BOOL isOn) {
        [[NSUserDefaults standardUserDefaults] setBool:!isOn forKey:kSPKGalleryGridPinchDisabledKey];
        [[NSNotificationCenter defaultCenter] postNotificationName:kSPKGalleryGridControlsChangedNotification object:nil];
    };

    SPKSetting *sourceUsernameRow = [SPKSetting switchCellWithTitle:@"Show source and username" icon:SPKSettingsIcon(@"username") defaultsKey:@""];
    sourceUsernameRow.helpText = @"Overlay the source icon and username on each grid item; the username shows at lower densities.";
    sourceUsernameRow.switchValueProvider = ^BOOL {
        return ![[NSUserDefaults standardUserDefaults] boolForKey:kSPKGalleryGridShowSourceUsernameDisabledKey];
    };
    sourceUsernameRow.switchChangeHandler = ^(BOOL isOn) {
        [[NSUserDefaults standardUserDefaults] setBool:!isOn forKey:kSPKGalleryGridShowSourceUsernameDisabledKey];
        [[NSNotificationCenter defaultCenter] postNotificationName:kSPKGalleryGridControlsChangedNotification object:nil];
    };



    SPKSetting *mediaInfoRow = [SPKSetting switchCellWithTitle:@"Show media info"
                                                          icon:SPKSettingsIcon(@"info")
                                                   defaultsKey:@"gallery_preview_show_metadata"];

    // What the Gallery shows and how it moves.
    [sections addObject:SPKTopicSection(@"Browsing",
                                        // What it shows first.
                                        @[favoritesRow, flatBrowsingRow, sourceUsernameRow,
                                          mediaInfoRow, pinFolderRow, pinchRow],
                                        nil)];

    NSMutableArray *lockRows = [NSMutableArray array];

    __weak typeof(self) weakSelf = self;
    SPKSetting *lockSwitch = [SPKSetting switchCellWithTitle:@"Passcode lock" icon:SPKSettingsIcon(@"lock") defaultsKey:@""];
    lockSwitch.searchKeywords = @"gallery passcode lock face id";
    lockSwitch.switchValueProvider = ^BOOL {
        return [SPKGalleryManager sharedManager].isLockEnabled;
    };
    lockSwitch.switchChangeHandler = ^(BOOL isOn) {
        [weakSelf handleLockToggleEnabled:isOn];
    };
    lockSwitch.reloadsTableOnSwitchChange = YES;
    [lockRows addObject:lockSwitch];

    SPKSetting *changePasscode = [SPKSetting buttonCellWithTitle:@"Change passcode"
                                                        subtitle:nil
                                                            icon:SPKSettingsIcon(@"key")
                                                          action:^{
                                                              [SPKGalleryLockViewController presentMode:SPKGalleryLockModeChangePasscode
                                                                                     fromViewController:[weakSelf spk_presenter]
                                                                                             completion:^(BOOL success){
                                                                                             }];
                                                          }];
    changePasscode.hiddenProvider = ^BOOL {
        return ![SPKGalleryManager sharedManager].isLockEnabled;
    };
    changePasscode.requirementText = @"Turn on Passcode lock";
    [lockRows addObject:changePasscode];

    // Who can see it. The switches first.
    NSMutableArray *privacyRows = [@[accountFilterRow] mutableCopy];
    [privacyRows addObjectsFromArray:lockRows];
    [privacyRows addObject:hiddenSourcesRow];
    [sections addObject:SPKTopicSection(@"Privacy", privacyRows,
                                        nil)];

    SPKSetting *importRow = [SPKSetting buttonCellWithTitle:@"Import media"
                                                   subtitle:nil
                                                       icon:SPKSettingsIcon(@"media")
                                                     action:^{
                                                         SPKGalleryImportViewController *vc = [[SPKGalleryImportViewController alloc] initWithDestinationFolderPath:weakSelf.importDestinationFolderPath];
                                                         [[weakSelf spk_navigation] pushViewController:vc animated:YES];
                                                     }];
    importRow.helpText = @"Import from the Files app with editable metadata — including a Regram export or MediaVault.zip.";


    SPKSetting *deleteRow = [SPKSetting buttonCellWithTitle:@"Delete files"
                                                   subtitle:nil
                                                       icon:SPKSettingsIcon(@"trash")
                                                     action:^{
                                                         SPKGalleryDeleteViewController *vc = [[SPKGalleryDeleteViewController alloc] initWithMode:SPKGalleryDeletePageModeRoot];
                                                         vc.onDidDelete = ^{
                                                             [weakSelf reloadStats];
                                                             [weakSelf rebuildSections];
                                                             [[NSNotificationCenter defaultCenter] postNotificationName:@"SPKGalleryFavoritesSortPreferenceChanged" object:nil];
                                                         };
                                                         [[weakSelf spk_navigation] pushViewController:vc animated:YES];
                                                     }];
    deleteRow.tintColor = [SPKUtils SPKColor_InstagramDestructive];
    deleteRow.iconTintColor = [SPKUtils SPKColor_InstagramDestructive];

    // What happens to the files. Deleting is last.
    [sections addObject:SPKTopicSection(@"Files",
                                        @[replaceOriginalRow, importRow, SPKGalleryBackUpRow(), deleteRow],
                                        nil)];

    [sections addObject:SPKTopicSection(@"", @[
                  // The space used, on one line at the end.
                  [SPKSetting storageBarCellWithFractions:@[ @(self.stats.imageCount),
                                                            @(self.stats.videoCount),
                                                            @(self.stats.audioCount) ]
                                                    value:[NSString stringWithFormat:@"%@ · %ld file%@",
                                                           [self formattedSize:self.stats.totalSize],
                                                           (long)self.stats.totalFiles,
                                                           self.stats.totalFiles == 1 ? @"" : @"s"]
                                                   legend:[NSString stringWithFormat:@"%ld image%@ · %ld video%@ · %ld audio",
                                                           (long)self.stats.imageCount, self.stats.imageCount == 1 ? @"" : @"s",
                                                           (long)self.stats.videoCount, self.stats.videoCount == 1 ? @"" : @"s",
                                                           (long)self.stats.audioCount]]
              ],
                                        nil)];

    return sections;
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

- (void)handleLockToggleEnabled:(BOOL)enabled {
    SPKGalleryManager *mgr = [SPKGalleryManager sharedManager];
    if (enabled && !mgr.isLockEnabled) {
        __weak typeof(self) weakSelf = self;
        [SPKGalleryLockViewController presentMode:SPKGalleryLockModeSetPasscode
                               fromViewController:[self spk_presenter]
                                       completion:^(BOOL success) {
                                           [weakSelf rebuildSections];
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
                                                                              }],
                                                ]];
}

@end
