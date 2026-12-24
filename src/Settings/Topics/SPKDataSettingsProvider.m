#import "SPKDataSettingsProvider.h"
#import <UIKit/UIKit.h>

#import "../../AssetUtils.h"
#import "../../Utils.h"
#import "../SPKSettingsTransferManager.h"
#import "../SPKStorageUsageViewController.h"
#import "../SPKTopicSettingsSupport.h"

#pragma mark - Export / Import selection

@interface SPKSettingsTransferSelectionViewController : SPKSettingsViewController
@property (nonatomic, assign) BOOL importMode;
@property (nonatomic, assign) BOOL includeSettings;
@property (nonatomic, assign) BOOL includeGallery;
@property (nonatomic, assign) BOOL includeDeletedMessages;
@property (nonatomic, assign) BOOL includeProfileAnalyzer;
- (instancetype)initWithImportMode:(BOOL)importMode;
@end

@implementation SPKSettingsTransferSelectionViewController

- (instancetype)initWithImportMode:(BOOL)importMode {
    if ((self = [super initWithTitle:(importMode ? @"Import backup" : @"Export backup") sections:@[]])) {
        _importMode = importMode;
        _includeSettings = YES;
        _includeGallery = YES;
        _includeDeletedMessages = YES;
        _includeProfileAnalyzer = YES;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self setupTransferActionItem];
    [self rebuildSections];
    [self updateActionEnabled];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self setupTransferActionItem];
    [self updateActionEnabled];
}

- (void)setupTransferActionItem {
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[SPKAssetUtils instagramIconNamed:(self.importMode ? @"arrow_down" : @"arrow_up")]
                                                                              style:UIBarButtonItemStylePlain
                                                                             target:self
                                                                             action:@selector(runTransfer)];
    self.navigationItem.rightBarButtonItem.tintColor = [SPKUtils SPKColor_InstagramPrimaryText];
}

- (void)rebuildSections {
    SPKSetting *settingsRow = [SPKSetting buttonCellWithTitle:@"Settings"
                                                     subtitle:nil
                                                         icon:SPKSettingsIcon(@"settings")
                                                       action:^{
                                                           self.includeSettings = !self.includeSettings;
                                                           [self rebuildSections];
                                                           [self updateActionEnabled];
                                                       }];
    settingsRow.userInfo = @{@"checkmarked" : @(self.includeSettings)};

    SPKSetting *galleryRow = [SPKSetting buttonCellWithTitle:@"Gallery"
                                                    subtitle:nil
                                                        icon:SPKSettingsIcon(@"sparkle_gallery")
                                                      action:^{
                                                          self.includeGallery = !self.includeGallery;
                                                          [self rebuildSections];
                                                          [self updateActionEnabled];
                                                      }];
    galleryRow.userInfo = @{@"checkmarked" : @(self.includeGallery)};

    SPKSetting *deletedMessagesRow = [SPKSetting buttonCellWithTitle:@"Deleted messages"
                                                            subtitle:nil
                                                                icon:SPKSettingsIcon(@"channels")
                                                              action:^{
                                                                  self.includeDeletedMessages = !self.includeDeletedMessages;
                                                                  [self rebuildSections];
                                                                  [self updateActionEnabled];
                                                              }];
    deletedMessagesRow.userInfo = @{@"checkmarked" : @(self.includeDeletedMessages)};

    SPKSetting *profileAnalyzerRow = [SPKSetting buttonCellWithTitle:@"Profile analyzer"
                                                            subtitle:nil
                                                                icon:SPKSettingsIcon(@"profile_analyzer")
                                                              action:^{
                                                                  self.includeProfileAnalyzer = !self.includeProfileAnalyzer;
                                                                  [self rebuildSections];
                                                                  [self updateActionEnabled];
                                                              }];
    profileAnalyzerRow.userInfo = @{@"checkmarked" : @(self.includeProfileAnalyzer)};

    NSString *footer = self.importMode
                           ? @"Preferences are restored, replacing your current values for the imported scope. "
                             @"Gallery, deleted messages, and Profile analyzer data are merged in — existing items are never deleted. "
                             @"A restart prompt appears only when preferences change."
                           : nil;
    NSArray *sections = @[ SPKTopicSection(@"", @[ settingsRow, galleryRow, deletedMessagesRow, profileAnalyzerRow ], footer) ];
    [self replaceSections:sections];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [super tableView:tableView cellForRowAtIndexPath:indexPath];
    SPKSetting *row = self.sections[indexPath.section][@"rows"][indexPath.row];
    if (row.userInfo[@"checkmarked"]) {
        BOOL checked = [row.userInfo[@"checkmarked"] boolValue];
        if (checked) {
            UIImageView *checkmarkView = [[UIImageView alloc] initWithImage:[SPKAssetUtils instagramIconNamed:@"circle_check_filled"]];
            checkmarkView.tintColor = [SPKUtils SPKColor_InstagramBlue];
            cell.accessoryView = checkmarkView;
        } else {
            cell.accessoryView = nil;
            cell.accessoryType = UITableViewCellAccessoryNone;
        }
    }
    return cell;
}

- (void)updateActionEnabled {
    self.navigationItem.rightBarButtonItem.enabled = self.includeSettings || self.includeGallery || self.includeDeletedMessages || self.includeProfileAnalyzer;
}

- (void)runTransfer {
    if (!(self.includeSettings || self.includeGallery || self.includeDeletedMessages || self.includeProfileAnalyzer))
        return;
    UIViewController *presenter = self.navigationController ?: self;
    if (self.importMode) {
        [[SPKSettingsTransferManager sharedManager] importFromController:presenter includeSettings:self.includeSettings includeGallery:self.includeGallery includeDeletedMessages:self.includeDeletedMessages includeProfileAnalyzer:self.includeProfileAnalyzer];
    } else {
        [[SPKSettingsTransferManager sharedManager] exportFromController:presenter includeSettings:self.includeSettings includeGallery:self.includeGallery includeDeletedMessages:self.includeDeletedMessages includeProfileAnalyzer:self.includeProfileAnalyzer];
    }
}

@end

UIViewController *SPKDataGalleryExportViewController(void) {
    SPKSettingsTransferSelectionViewController *vc = [[SPKSettingsTransferSelectionViewController alloc] initWithImportMode:NO];
    vc.title = @"Back up Gallery";
    vc.includeSettings = NO;
    vc.includeDeletedMessages = NO;
    vc.includeProfileAnalyzer = NO;
    return vc;
}

#pragma mark - Provider

@implementation SPKDataSettingsProvider

+ (SPKSetting *)rootSetting {
    SPKSetting *resetAllSettings = [SPKSetting buttonCellWithTitle:@"Reset all settings"
                                                          subtitle:nil
                                                              icon:SPKSettingsIcon(@"arrow_ccw")
                                                            action:^(void) {
                                                                UIWindowScene *scene = (UIWindowScene *)UIApplication.sharedApplication.connectedScenes.anyObject;
                                                                UIViewController *presenter = scene.windows.firstObject.rootViewController;
                                                                while (presenter.presentedViewController)
                                                                    presenter = presenter.presentedViewController;
                                                                [[SPKSettingsTransferManager sharedManager] resetAllSettingsFromController:presenter];
                                                            }];
    resetAllSettings.tintColor = [SPKUtils SPKColor_InstagramDestructive];
    resetAllSettings.iconTintColor = [SPKUtils SPKColor_InstagramDestructive];

    SPKSetting *exportBackup = [SPKSetting navigationCellWithTitle:@"Export backup"
                                                          subtitle:nil
                                                              icon:SPKSettingsIcon(@"arrow_up")
                                                    viewController:[[SPKSettingsTransferSelectionViewController alloc] initWithImportMode:NO]];
    exportBackup.searchKeywords = @"export settings save file";
    SPKSetting *importBackup = [SPKSetting navigationCellWithTitle:@"Import backup"
                                                          subtitle:nil
                                                              icon:SPKSettingsIcon(@"arrow_down")
                                                    viewController:[[SPKSettingsTransferSelectionViewController alloc] initWithImportMode:YES]];
    importBackup.searchKeywords = @"import settings restore file";

    SPKSetting *storageUsage = [SPKSetting navigationCellWithTitle:@"Storage usage"
                                                          subtitle:nil
                                                              icon:SPKSettingsIcon(@"info")
                                                    viewController:[SPKStorageUsageViewController new]];

    SPKSetting *autoClearCache = [SPKSetting menuCellWithTitle:@"Auto clear cache"
                                                          icon:SPKSettingsIcon(@"clock")
                                                          menu:SPKCacheAutoClearMenu()];
    autoClearCache.helpText = @"Runs each time you open Instagram — not on a timer.";
    autoClearCache.searchKeywords = @"foreground launch active schedule";

    SPKSetting *clearCache = [SPKSetting buttonCellWithTitle:@"Clear cache"
                                                    subtitle:nil
                                                        icon:SPKSettingsIcon(@"trash")
                                                      action:^(void) {
                                                          __block SPKNotificationPillView *pill = nil;
                                                          BOOL started = [SPKUtils cleanCacheInBackgroundWithCompletion:^(unsigned long long freedBytes) {
                                                              NSString *subtitle = freedBytes > 0
                                                                                       ? [NSString stringWithFormat:@"Freed %@", [NSByteCountFormatter stringFromByteCount:(long long)freedBytes countStyle:NSByteCountFormatterCountStyleFile]]
                                                                                       : @"Cache was already empty";
                                                              [pill showSuccessWithTitle:@"Cache cleared" subtitle:subtitle icon:nil];
                                                          }];
                                                          if (!started)
                                                              return;
                                                          // Clearing cannot be stopped halfway, so its
                                                          // banner has no cancel button.
                                                          pill = SPKNotifyProgress(kSPKNotificationSettingsClearCache, @"Clearing cache...", nil);
                                                          pill.cancellable = NO;
                                                          [pill setProgressIndeterminate:YES];
                                                      }];
    clearCache.tintColor = [SPKUtils SPKColor_InstagramDestructive];
    clearCache.iconTintColor = [SPKUtils SPKColor_InstagramDestructive];
    clearCache.accessoryTextProvider = ^NSString * {
        return [SPKUtils cachedFormattedCacheSize];
    };

    NSArray *sections = @[
        SPKTopicSection(@"Storage", @[ storageUsage, autoClearCache, clearCache ], nil),
        SPKTopicSection(@"Backup", @[
            SPKSettingApplyIconTint(exportBackup, [SPKUtils SPKColor_InstagramPrimaryText]),
            SPKSettingApplyIconTint(importBackup, [SPKUtils SPKColor_InstagramPrimaryText]),
        ],
                        @"Export backup saves settings, Gallery media, deleted messages and profile analyzer data to a file; "
                        @"Import backup brings them back."),
        SPKTopicSection(@"", @[ resetAllSettings ], @"Restore every preference to its default value."),
    ];

    return SPKTopicNavigationSetting(@"Storage & backup", @"cloud", 24.0, sections);
}

@end
