#import "SPKDataSettingsProvider.h"

#import "../../Shared/Avatars/SPKAvatarCache.h"
#import "../../Shared/SPKStoragePaths.h"
#import "../../Shared/UI/SPKDialog.h"
#import "../../Shared/UI/SPKNotificationCenter.h"
#import "../../Utils.h"
#import "../SPKSettingsTransferManager.h"
#import "../SPKSettingsViewController.h"
#import "../SPKTopicSettingsSupport.h"

#pragma mark - Backup

typedef NS_OPTIONS(NSUInteger, SPKBackupContent) {
    SPKBackupContentSettings = 1 << 0,
    SPKBackupContentGallery = 1 << 1,
    SPKBackupContentDeletedMessages = 1 << 2,
    SPKBackupContentProfileAnalyzer = 1 << 3,
    SPKBackupContentAll = 0xF,
};

// What one export or import includes. It is chosen each time, never saved.
@interface SPKBackupSelection : NSObject
@property (nonatomic) SPKBackupContent content;
@end

@implementation SPKBackupSelection

- (SPKSetting *)rowWithTitle:(NSString *)title icon:(NSString *)iconName content:(SPKBackupContent)content {
    SPKSetting *row = SPKSwitchSetting(title, iconName, @"");
    row.switchValueProvider = ^BOOL {
        return (self.content & content) != 0;
    };
    row.switchChangeHandler = ^(BOOL isOn) {
        self.content = isOn ? self.content | content : self.content & ~content;
    };
    return row;
}

- (NSArray<SPKSetting *> *)rows {
    return @[
        [self rowWithTitle:@"Settings" icon:@"settings" content:SPKBackupContentSettings],
        [self rowWithTitle:@"Gallery" icon:@"sparkle_gallery" content:SPKBackupContentGallery],
        [self rowWithTitle:@"Deleted messages" icon:@"channels" content:SPKBackupContentDeletedMessages],
        [self rowWithTitle:@"Profile analyzer" icon:@"profile_analyzer" content:SPKBackupContentProfileAnalyzer]
    ];
}

- (SPKSetting *)startRowWithTitle:(NSString *)title importing:(BOOL)importing {
    SPKSetting *start = [SPKSetting buttonCellWithTitle:title
                                               subtitle:nil
                                                   icon:SPKSettingsIcon(importing ? @"arrow_down" : @"arrow_up")
                                                 action:^{
                                                     [self startImporting:importing];
                                                 }];
    start.prominent = YES;
    start.enabledProvider = ^BOOL {
        return self.content != 0;
    };
    return start;
}

- (void)startImporting:(BOOL)importing {
    SPKSettingsTransferManager *manager = [SPKSettingsTransferManager sharedManager];
    UIViewController *presenter = SPKSettingsTopPresenter();
    BOOL settings = (self.content & SPKBackupContentSettings) != 0;
    BOOL gallery = (self.content & SPKBackupContentGallery) != 0;
    BOOL deletedMessages = (self.content & SPKBackupContentDeletedMessages) != 0;
    BOOL profileAnalyzer = (self.content & SPKBackupContentProfileAnalyzer) != 0;
    if (importing)
        [manager importFromController:presenter includeSettings:settings includeGallery:gallery includeDeletedMessages:deletedMessages includeProfileAnalyzer:profileAnalyzer];
    else
        [manager exportFromController:presenter includeSettings:settings includeGallery:gallery includeDeletedMessages:deletedMessages includeProfileAnalyzer:profileAnalyzer];
}

@end

static SPKSetting *SPKBackupSetting(NSString *title, NSString *iconName, NSString *startTitle, BOOL importing) {
    SPKBackupSelection *selection = [SPKBackupSelection new];
    selection.content = SPKBackupContentAll;
    SPKSetting *start = [selection startRowWithTitle:startTitle importing:importing];
    SPKSetting *backup = SPKGroupSetting(title, iconName, SPKGroupWordingContents, [selection rows]);
    backup.hasMasterSwitch = NO;
    backup.panelSectionsProvider = ^NSArray * {
        return @[ SPKTopicSection(@"", @[ start ], nil) ];
    };
    return backup;
}

SPKSetting *SPKGalleryBackupSetting(void) {
    SPKBackupSelection *selection = [SPKBackupSelection new];
    selection.content = SPKBackupContentGallery;
    NSArray<SPKSetting *> *rows = [selection rows];
    SPKSetting *start = [selection startRowWithTitle:@"Export" importing:NO];

    SPKSetting *backup = [SPKSetting buttonCellWithTitle:@"Back up Gallery" subtitle:nil icon:SPKSettingsIcon(@"arrow_up") action:^{
    }];
    backup.helpText = @"Exports the Gallery to a file you can keep or restore on another install. Settings and other data can be added before exporting.";
    return SPKSettingApplyPanel(backup, nil, NO, ^NSArray * {
        return @[ SPKPanelCircles(@"Include", rows), SPKTopicSection(@"", @[ start ], nil) ];
    });
}

#pragma mark - Storage

static NSString *SPKStorageText(NSDictionary<NSString *, NSNumber *> *breakdown, NSString *key) {
    unsigned long long bytes = [breakdown[key] unsignedLongLongValue];
    // A dash instead of "Zero KB".
    return bytes == 0 ? @"—" : [NSByteCountFormatter stringFromByteCount:(long long)bytes countStyle:NSByteCountFormatterCountStyleFile];
}

static SPKSetting *SPKClearProfilePicturesSetting(void (^didClear)(void)) {
    SPKSetting *clear = [SPKSetting buttonCellWithTitle:@"Clear stored profile pictures"
                                               subtitle:nil
                                                   icon:SPKSettingsIcon(@"trash")
                                                 action:^{
                                                     [SPKDialog presentFromController:SPKSettingsTopPresenter()
                                                                                title:@"Clear stored profile pictures"
                                                                              message:@"Saved profile pictures are deleted. They download again when shown."
                                                                              actions:@[
                                                                                  [SPKDialogAction actionWithTitle:@"Cancel" style:SPKDialogActionStyleCancel handler:nil],
                                                                                  [SPKDialogAction actionWithTitle:@"Clear"
                                                                                                             style:SPKDialogActionStyleDestructive
                                                                                                           handler:^{
                                                                                                               [[SPKAvatarCache shared] purge];
                                                                                                               didClear();
                                                                                                           }],
                                                                              ]];
                                                 }];
    clear.tintColor = [SPKUtils SPKColor_InstagramDestructive];
    clear.iconTintColor = [SPKUtils SPKColor_InstagramDestructive];
    clear.helpText = @"Profile pictures are kept once for all of PrimeGram. Clearing them frees space; they download again when needed.";
    return clear;
}

// The total, as a bar. Its panel says what takes the space.
static SPKSetting *SPKStorageSetting(NSDictionary<NSString *, NSNumber *> *breakdown, void (^didClear)(void)) {
    unsigned long long others = 0;
    for (NSString *key in @[ @"downloads", @"deletedMessages", @"profileAnalyzer", @"fonts" ])
        others += [breakdown[key] unsignedLongLongValue];
    SPKSetting *bar = [SPKSetting storageBarCellWithFractions:@[ breakdown[@"gallery"] ?: @0, breakdown[@"avatars"] ?: @0, @(others) ]
                                                        value:SPKStorageText(breakdown, @"total")
                                                       legend:@"Gallery · Profile pictures · Everything else"];
    bar.title = @"Storage";
    bar.searchKeywords = @"storage usage space size";

    NSMutableArray<SPKSetting *> *parts = [NSMutableArray array];
    for (NSArray<NSString *> *part in @[
             @[ @"Gallery", @"gallery", @"sparkle_gallery" ], @[ @"Downloads", @"downloads", @"download" ], @[ @"Deleted messages", @"deletedMessages", @"channels" ],
             @[ @"Profile analyzer", @"profileAnalyzer", @"profile_analyzer" ], @[ @"Profile pictures", @"avatars", @"user_circle" ], @[ @"Fonts", @"fonts", @"text" ]
         ])
        [parts addObject:[SPKSetting valueCellWithTitle:part[0] subtitle:SPKStorageText(breakdown, part[1]) icon:SPKSettingsIcon(part[2])]];
    SPKSetting *clearPictures = SPKClearProfilePicturesSetting(didClear);
    return SPKSettingApplyPanel(bar, nil, NO, ^NSArray * {
        return @[ SPKTopicSection(@"", [parts arrayByAddingObject:clearPictures], nil) ];
    });
}

static SPKSetting *SPKClearCacheSetting(void) {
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
    clearCache.accessoryTextProvider = ^NSString * {
        return [SPKUtils cachedFormattedCacheSize];
    };
    return clearCache;
}

#pragma mark - Page

static NSArray *SPKDataSections(NSDictionary<NSString *, NSNumber *> *breakdown, void (^didClear)(void)) {
    SPKSetting *autoClearCache = [SPKSetting menuCellWithTitle:@"Auto clear cache" icon:SPKSettingsIcon(@"clock") menu:SPKCacheAutoClearMenu()];
    autoClearCache.helpText = @"Checked each time you open Instagram.";
    autoClearCache.searchKeywords = @"foreground launch active schedule";

    SPKSetting *exportBackup = SPKBackupSetting(@"Export backup", @"arrow_up", @"Export", NO);
    exportBackup.helpText = @"Saves everything you pick to one file.";
    exportBackup.searchKeywords = @"export settings save file";
    SPKSetting *importBackup = SPKBackupSetting(@"Import backup", @"arrow_down", @"Choose a file", YES);
    importBackup.helpText = @"Settings replace your current ones. The Gallery, deleted messages and Profile analyzer data are added to yours: nothing is deleted. A restart is asked only when a setting changes.";
    importBackup.searchKeywords = @"import settings restore file";

    SPKSetting *resetAllSettings = [SPKSetting buttonCellWithTitle:@"Reset all settings"
                                                          subtitle:nil
                                                              icon:SPKSettingsIcon(@"arrow_ccw")
                                                            action:^(void) {
                                                                [[SPKSettingsTransferManager sharedManager] resetAllSettingsFromController:SPKSettingsTopPresenter()];
                                                            }];
    resetAllSettings.searchKeywords = @"default restore every preference";
    resetAllSettings.tintColor = [SPKUtils SPKColor_InstagramDestructive];
    resetAllSettings.iconTintColor = [SPKUtils SPKColor_InstagramDestructive];

    return @[
        SPKTopicSection(@"", @[ SPKStorageSetting(breakdown, didClear), SPKClearCacheSetting(), autoClearCache ], nil),
        SPKTopicSection(@"Backup", @[ exportBackup, importBackup ], nil),
        SPKTopicSection(@"", @[ resetAllSettings ], nil),
    ];
}

@interface SPKDataSettingsViewController : SPKSettingsViewController
@end

@implementation SPKDataSettingsViewController

- (instancetype)init {
    return [super initWithTitle:@"Storage & backup" sections:SPKDataSections(nil, ^{
        })];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self measureStorage];
}

// Reads the size of every file, so it happens in the background.
- (void)measureStorage {
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSDictionary<NSString *, NSNumber *> *breakdown = [SPKStoragePaths storageBreakdown];
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf replaceSections:SPKDataSections(breakdown, ^{
                          [weakSelf measureStorage];
                      })];
        });
    });
}

@end

@implementation SPKDataSettingsProvider

+ (SPKSetting *)rootSetting {
    SPKSetting *setting = [SPKSetting navigationCellWithTitle:@"Storage & backup" subtitle:nil icon:SPKSettingsSystemIcon(@"internaldrive", SPKSettingsCellIconPointSize, UIImageSymbolWeightRegular) viewController:[SPKDataSettingsViewController new]];
    setting.searchSectionsProvider = ^NSArray * {
        return SPKDataSections(nil, ^{
        });
    };
    return SPKSettingApplyIconTint(setting, [SPKUtils SPKColor_InstagramPrimaryText]);
}

@end
