#import "SPKToolsSettingsProvider.h"

#import "../../App/SPKFlexLoader.h"
#import "../../App/SPKStabilityGuard.h"
#import "../../Shared/Gallery/SPKGalleryLockViewController.h"
#import "../../Shared/Settings/SPKSettingsLockManager.h"
#import "../../Shared/UI/SPKDialog.h"
#import "../../Utils.h"
#import "../SPKPreferences.h"
#import "../SPKTopicSettingsSupport.h"
#if SPK_DEV
#import "SPKHookBisectSettingsProvider.h"
#endif

#pragma mark - Settings

static SPKSetting *SPKSettingsLockSetting(void) {
    SPKSetting *changePasscode = [SPKSetting buttonCellWithTitle:@"Change passcode"
                                                        subtitle:nil
                                                            icon:SPKSettingsIcon(@"key")
                                                          action:^{
                                                              [SPKGalleryLockViewController presentMode:SPKGalleryLockModeChangePasscode
                                                                                             forManager:[SPKSettingsLockManager sharedManager]
                                                                                     fromViewController:SPKSettingsTopPresenter()
                                                                                             completion:^(__unused BOOL success){
                                                                                             }];
                                                          }];
    changePasscode.helpText = @"The one that opens PrimeGram.";
    SPKSettingsApplyCondition(@[ changePasscode ], @"Turn on Passcode lock", ^BOOL {
        return [SPKSettingsLockManager sharedManager].isLockEnabled;
    });

    SPKSetting *lockSwitch = SPKSwitchSetting(@"Passcode lock", @"lock", @"");
    lockSwitch.helpText = @"Asks for a passcode before opening PrimeGram.";
    lockSwitch.switchValueProvider = ^BOOL {
        return [SPKSettingsLockManager sharedManager].isLockEnabled;
    };
    __weak SPKSetting *weakLockSwitch = lockSwitch;
    lockSwitch.switchChangeHandler = ^(BOOL enabled) {
        // Kept until the answer, since the page can make its rows again.
        SPKSetting *row = weakLockSwitch;
        SPKSettingsLockManager *currentManager = [SPKSettingsLockManager sharedManager];
        UIViewController *presenter = SPKSettingsTopPresenter();
        if (enabled && !currentManager.isLockEnabled) {
            [SPKGalleryLockViewController presentMode:SPKGalleryLockModeSetPasscode
                                           forManager:currentManager
                                   fromViewController:presenter
                                           completion:^(__unused BOOL success) {
                                               SPKSettingsRefreshOpenPages();
                                               SPKSettingsAnnounceSwitch(row, YES);
                                           }];
            return;
        }
        if (!enabled && currentManager.isLockEnabled) {
            [SPKDialog presentFromController:presenter
                                       title:@"Turn off the settings passcode"
                                     message:@"PrimeGram settings open without a passcode. Nothing is deleted."
                                     actions:@[
                                         [SPKDialogAction actionWithTitle:@"Cancel"
                                                                    style:SPKDialogActionStyleCancel
                                                                  handler:^{
                                                                      SPKSettingsRefreshOpenPages();
                                                                  }],
                                         [SPKDialogAction actionWithTitle:@"Disable"
                                                                    style:SPKDialogActionStyleDestructive
                                                                  handler:^{
                                                                      [currentManager removePasscode];
                                                                      SPKSettingsRefreshOpenPages();
                                                                      SPKSettingsAnnounceSwitch(row, NO);
                                                                  }],
                                     ]];
        }
    };
    SPKSettingApplyState(lockSwitch, @"Asks for a code to open", @"Opens without a code");
    return SPKSettingApplyPanel(lockSwitch, @[ changePasscode ], NO, ^NSArray * {
        return @[ SPKTopicSection(@"", @[ changePasscode ], nil) ];
    });
}

static SPKSetting *SPKPerAccountSetting(void) {
    SPKSetting *setting = SPKSwitchSetting(@"Per-account settings", @"user_circle", kSPKPrefPerAccountSettings);
    // Every feature reads its settings again, so a restart is needed.
    setting.requiresRestart = YES;
    // The shared settings of SPKPrefIsGlobalKey (Utils.m), by page. Keep both lists the same.
    setting.helpText = @"Each logged-in account gets its own PrimeGram settings. A newly seen "
                       @"account starts from your current settings until you change something.\n\n"
                       @"Shared by all accounts:\n"
                       @"•  Feed: Default feed, Tap to play videos\n"
                       @"•  Reels: Start muted, Reel swiping, Limit Reels per session\n"
                       @"•  Explore: Posts grid, Trending searches\n"
                       @"•  Messages: the saved places of Fake location\n"
                       @"•  Interface: Tab editor, When scrolling, App font, App icon, Pure black dark mode, Pure black glass, "
                       @"Liquid Glass, Top bar edge, Visible in screenshots\n"
                       @"•  Gallery: all of its settings\n"
                       @"•  Downloads: encoding settings\n"
                       @"•  Tools: PrimeGram, Settings shortcut, Fix duplicate notifications\n\n"
                       @"Which account's media the Gallery shows is set in Gallery, with Current account only.";
    setting.searchKeywords = @"how it works multi account shared";
    return SPKSettingApplyState(setting, @"Each account has its own", @"All accounts share the same");
}

static NSArray<SPKSetting *> *SPKToolsSettingsRows(void) {
    SPKSetting *haptics = SPKSwitchSetting(@"Shortcut haptics", @"haptics", @"tools_shortcut_haptics");
    haptics.icon = SPKSettingsHapticsIcon();
    haptics.helpText = @"A light tap when a shortcut opens.";
    SPKSettingApplyState(haptics, @"A light tap with each shortcut", nil);
    haptics.searchKeywords = @"vibration feedback shortcut";

    SPKSetting *shortcut = SPKSwitchSetting(@"Settings shortcut", @"hand", @"tools_settings_shortcut");
    shortcut.requiresRestart = YES;
    shortcut.helpText = @"Opens PrimeGram. Hold the Home tab, or the first tab when Home is hidden.";
    shortcut.searchKeywords = @"quick settings access long press hold tab open settings";
    SPKSettingApplyState(shortcut, @"Hold the Home tab", nil);
    // The haptics also serve the other shortcuts, so they stay available while this one is off.
    SPKSettingApplyPanel(shortcut, @[ haptics ], NO, ^NSArray * {
        return @[ SPKTopicSection(@"", @[ haptics ], nil) ];
    });

    // A way to the settings when the shortcut or the tab bar fails.
    SPKSetting *openAtLaunch = SPKSwitchSetting(@"Open settings at launch", @"settings", @"tools_open_settings_on_launch");
    openAtLaunch.helpText = @"Opens PrimeGram each time Instagram starts.";
    openAtLaunch.searchKeywords = @"startup launch open automatically";
    SPKSettingApplyState(openAtLaunch, @"Each time Instagram starts", nil);

    return @[ shortcut, openAtLaunch, SPKSettingsLockSetting(), SPKPerAccountSetting() ];
}

#pragma mark - Instagram

static SPKSetting *SPKFlexSetting(void) {
    SPKSetting *gesture = SPKSwitchSetting(@"Three-finger hold", @"hand", @"tools_flex_instagram");
    gesture.helpText = @"Anywhere in Instagram.";
    SPKSetting *flex = SPKGroupSetting(@"FLEX", @"toolbox", SPKGroupWordingOpenings, @[
        gesture,
        SPKSwitchSetting(@"App launch", @"play", @"tools_flex_app_launch"),
        SPKSwitchSetting(@"Coming back", @"arrow_up_right", @"tools_flex_app_start")
    ]);
    flex.hasMasterSwitch = NO;
    flex.helpText = @"Inspects the app, for tests.";
    flex.searchKeywords = @"inspector debug explorer";

    SPKSetting *openNow = [SPKSetting buttonCellWithTitle:@"Open FLEX now"
                                                 subtitle:nil
                                                     icon:SPKSettingsIcon(@"toolbox")
                                                   action:^(void) {
                                                       SPKFlexShowExplorer(@"settings");
                                                   }];
    openNow.prominent = YES;
    flex.panelSectionsProvider = ^NSArray * {
        return @[ SPKTopicSection(@"", @[ openNow ], nil) ];
    };
    if (!SPKFlexIsBundled()) {
        flex.subtitle = @"Not included in this build";
        flex.userInfo = @{@"enabled" : @NO};
        openNow.userInfo = @{@"enabled" : @NO};
    }
    return flex;
}

static void SPKTurnOffSafeMode(void) {
    SPKStabilityGuardReset();
    [SPKUtils showRestartConfirmation];
}

static SPKSetting *SPKSafeModeSetting(void) {
    SPKSetting *safeMode = [SPKSetting buttonCellWithTitle:@"Safe mode"
                                                  subtitle:nil
                                                      icon:SPKSettingsIcon(@"shield")
                                                    action:^(void) {
                                                        if (SPKStabilityGuardIsSafeStartupMode()) {
                                                            SPKTurnOffSafeMode();
                                                            return;
                                                        }
                                                        [SPKDialog presentFromController:SPKSettingsTopPresenter()
                                                                                   title:@"Safe mode is off"
                                                                                 message:@"It turns on by itself when Instagram crashes at launch several times in a row, and turns PrimeGram's features off. Resetting it forgets the crashes counted so far."
                                                                                 actions:@[
                                                                                     [SPKDialogAction actionWithTitle:@"OK" style:SPKDialogActionStyleCancel handler:nil],
                                                                                     [SPKDialogAction actionWithTitle:@"Reset"
                                                                                                                style:SPKDialogActionStyleDefault
                                                                                                              handler:^{
                                                                                                                  SPKTurnOffSafeMode();
                                                                                                              }],
                                                                                 ]];
                                                    }];
    safeMode.accessoryTextProvider = ^NSString * {
        return SPKStabilityGuardIsSafeStartupMode() ? @"On" : @"Off";
    };
    safeMode.helpText = @"Turns on by itself after several crashes at launch. Tap to bring the features back.";
    safeMode.searchKeywords = @"turn off clear safe mode crash recovery";
    return safeMode;
}

static NSArray<SPKSetting *> *SPKToolsInstagramRows(void) {
    SPKSetting *fixDuplicates = SPKSwitchSetting(@"Fix duplicate notifications", @"notification", @"tools_fix_duplicate_notifications");
    fixDuplicates.helpText = @"For sideloaded installs, where a message can notify twice.";
    SPKSettingApplyState(fixDuplicates, @"The second one is dropped", @"The same one can come twice");
    NSMutableArray<SPKSetting *> *rows = [@[ fixDuplicates, SPKFlexSetting(), SPKSafeModeSetting() ] mutableCopy];
#if SPK_DEV
    // Always on in a release. A test build can turn it off.
    SPKSetting *testFlightPopup = [SPKSetting switchCellWithTitle:@"[DEV] Hide TestFlight popup" icon:SPKSettingsIcon(@"eye_off") defaultsKey:@"tools_hide_testflight_popup" requiresRestart:YES];
    [rows insertObject:testFlightPopup atIndex:0];
#endif
    return rows;
}

#if SPK_DEV
// Test builds only.
static NSDictionary *SPKToolsTestSection(void) {
    SPKSetting *resetIntro = [SPKSetting buttonCellWithTitle:@"[DEV] Reset intro state"
                                                    subtitle:nil
                                                        icon:SPKSettingsIcon(@"beaker")
                                                      action:^(void) {
                                                          NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
                                                          [defaults removeObjectForKey:@"app_first_run"];
                                                          [defaults removeObjectForKey:@"app_last_whatsnew_version"];
                                                          [SPKUtils showRestartConfirmation];
                                                      }];
    return SPKTopicSection(@"Diagnostics", @[ [SPKHookBisectSettingsProvider rootSetting], resetIntro ], nil);
}
#endif

#pragma mark - Page

@implementation SPKToolsSettingsProvider

+ (SPKSetting *)rootSetting {
    SPKSetting *primeGram = SPKVisibleSwitchSetting(@"PrimeGram", @"circle_check", @"tools_disable_all", @"turn off all features disable suspend isolate crash");
    primeGram.icon = SPKSettingsSystemIcon(@"power", SPKSettingsCellIconPointSize, UIImageSymbolWeightRegular);
    primeGram.requiresRestart = YES;
    primeGram.helpText = @"Turns every feature off. Your settings are kept.";
    SPKSettingApplyState(primeGram, @"All features are on", @"All off, your settings are kept");

    NSMutableArray *sections = [@[
        SPKTopicSection(@"", @[ primeGram ], nil),
        SPKTopicSection(@"Settings", SPKToolsSettingsRows(), nil),
        SPKTopicSection(@"Instagram", SPKToolsInstagramRows(), nil),
    ] mutableCopy];
#if SPK_DEV
    [sections addObject:SPKToolsTestSection()];
#endif
    return SPKTopicNavigationSetting(@"Tools", @"toolbox", 24.0, sections);
}

@end
