#import "../../Shared/UI/SPKDialog.h"
#import "SPKToolsSettingsProvider.h"
#include <UIKit/UIKit.h>

#import "../../App/SPKFlexLoader.h"
#import "../../App/SPKStabilityGuard.h"
#import "../../AssetUtils.h"
#import "../../Shared/Gallery/SPKGalleryLockViewController.h"
#import "../../Shared/Settings/SPKSettingsLockManager.h"
#import "../../Utils.h"
#import "../SPKOnboardingViewController.h"
#import "../SPKWhatsNewViewController.h"
#import "../SPKSettingsViewController.h"
#import "../SPKTopicSettingsSupport.h"
#if SPK_DEV
#import "SPKHookBisectSettingsProvider.h"
#endif

static NSArray<SPKSetting *> *SPKSettingsLockRows(void) {
    SPKSetting *lockSwitch = [SPKSetting switchCellWithTitle:@"Passcode lock"
                                                        icon:SPKSettingsIcon(@"lock")
                                                 defaultsKey:@""];
    lockSwitch.helpText = @"Ask for a passcode before opening Sparkle settings.";
    lockSwitch.reloadsTableOnSwitchChange = YES;
    lockSwitch.switchValueProvider = ^BOOL {
        return [SPKSettingsLockManager sharedManager].isLockEnabled;
    };
    lockSwitch.switchChangeHandler = ^(BOOL enabled) {
        SPKSettingsLockManager *currentManager = [SPKSettingsLockManager sharedManager];
        UIViewController *presenter = SPKSettingsTopPresenter();
        if (enabled && !currentManager.isLockEnabled) {
            [SPKGalleryLockViewController presentMode:SPKGalleryLockModeSetPasscode
                                           forManager:currentManager
                                   fromViewController:presenter
                                           completion:^(__unused BOOL success) {
                                               SPKSettingsReloadPresenter(presenter);
                                           }];
            return;
        }
        if (!enabled && currentManager.isLockEnabled) {
            [SPKDialog presentFromController:presenter
                                                          title:@"Turn off the settings passcode"
                                                        message:@"Sparkle settings open without a passcode. Nothing is deleted."
                                                        actions:@[
                                                            [SPKDialogAction actionWithTitle:@"Cancel"
                                                                                        style:SPKDialogActionStyleCancel
                                                                                      handler:^{
                                                                                          SPKSettingsReloadPresenter(presenter);
                                                                                      }],
                                                            [SPKDialogAction actionWithTitle:@"Disable"
                                                                                        style:SPKDialogActionStyleDestructive
                                                                                      handler:^{
                                                                                          [currentManager removePasscode];
                                                                                          SPKSettingsReloadPresenter(presenter);
                                                                                      }],
]];
        }
    };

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
    changePasscode.helpText = @"Replace the passcode that opens Sparkle settings.";
    changePasscode.hiddenProvider = ^BOOL {
        return !([SPKSettingsLockManager sharedManager].isLockEnabled);
    };
    changePasscode.requirementText = @"Turn on Passcode lock";

    return @[ lockSwitch, changePasscode ];
}

static SPKSetting *SPKPerAccountSetting(void) {
    SPKSetting *setting = [SPKSetting switchCellWithTitle:@"Per-account settings"
                                                     icon:SPKSettingsIcon(@"user_circle")
                                              defaultsKey:kSPKPrefPerAccountSettings];
    // Changes which key namespace every feature reads, and most enabled-state is
    // captured at hook install, so a restart applies it cleanly.
    setting.requiresRestart = YES;
    // Mirrors the shared keys in SPKPrefIsGlobalKey (Utils.m), page by page; keep the two in step.
    setting.helpText = @"Each logged-in account gets its own Sparkle settings. A newly seen "
                       @"account starts from your current settings until you change something.\n\n"
                       @"Shared by all accounts:\n"
                       @"•  Feed: Default feed, Tap to play videos\n"
                       @"•  Reels: Start Reels muted, Disable reel swiping, Limit Reels per session\n"
                       @"•  Explore: Hide posts grid, Hide trending searches\n"
                       @"•  Messages: the saved places of Fake location\n"
                       @"•  Interface: Tab editor, When scrolling, App font, Pure black dark mode, Pure black glass, "
                       @"Disable Liquid Glass, Top bar edge, App icon, Hide Sparkle in screenshots\n"
                       @"•  Gallery: all of its settings\n"
                       @"•  Downloads: encoding settings\n"
                       @"•  Tools: Settings shortcut, Fix duplicate notifications, Turn off all features\n\n"
                       @"Which account's media the Gallery shows is set in Gallery, with Current account only.";
    setting.searchKeywords = @"how it works multi account shared";
    return setting;
}

@implementation SPKToolsSettingsProvider

+ (SPKSetting *)rootSetting {
    BOOL flexInstalled = SPKFlexIsBundled();
    NSString *flexFooter = flexInstalled
                               ? @"The first time FLEX is opened in a session it can take a moment to initialize."
                               : @"FLEX is not installed. Rebuild with \"--flex\" flag or install \"libFLEX.dylib\" to enable these options.";
    SPKSetting *flexGesture = [SPKSetting switchCellWithTitle:@"Three-finger hold"
                                                        icon:SPKSettingsIcon(@"pinch")
                                                 defaultsKey:@"tools_flex_instagram"];
    flexGesture.helpText = @"Hold three fingers anywhere in Instagram to open the FLEX inspector.";
    SPKSetting *flexLaunch = [SPKSetting switchCellWithTitle:@"Open on app launch"
                                                        icon:SPKSettingsIcon(@"play")
                                                 defaultsKey:@"tools_flex_app_launch"];
    SPKSetting *flexFocus = [SPKSetting switchCellWithTitle:@"Open on app focus"
                                                        icon:SPKSettingsIcon(@"arrow_up_right")
                                                 defaultsKey:@"tools_flex_app_start"];
    SPKSetting *flexOpen = [SPKSetting buttonCellWithTitle:@"Open FLEX now"
                                                  subtitle:nil
                                                      icon:SPKSettingsIcon(@"toolbox")
                                                    action:^(void) {
                                                        SPKFlexShowExplorer(@"settings");
                                                    }];
    if (!flexInstalled) {
        flexGesture.userInfo = @{@"enabled" : @NO};
        flexLaunch.userInfo = @{@"enabled" : @NO};
        flexFocus.userInfo = @{@"enabled" : @NO};
        flexOpen.userInfo = @{@"enabled" : @NO};
    }
    // The TestFlight/Beta popup suppression is always active on release builds.
    // On dev builds, we keep a toggle to allow disabling it for testing.
    NSMutableArray *instagramCells = [NSMutableArray array];
#if SPK_DEV
    [instagramCells addObject:[SPKSetting switchCellWithTitle:@"[DEV] Hide TestFlight popup"
                                                  defaultsKey:@"tools_hide_testflight_popup"
                                              requiresRestart:YES]];
#endif
    SPKSetting *fixDuplicates = [SPKSetting switchCellWithTitle:@"Fix duplicate notifications"
                                                           icon:SPKSettingsIcon(@"notification")
                                                    defaultsKey:@"tools_fix_duplicate_notifications"];
    fixDuplicates.helpText = @"Drop the duplicate push notifications Instagram sends to sideloaded builds.";
    [instagramCells addObject:fixDuplicates];
    [instagramCells addObject:
        [SPKSetting navigationCellWithTitle:@"FLEX"
                                       subtitle:nil
                                           icon:SPKSettingsIcon(@"toolbox")
                                    navSections:@[
                SPKTopicSection(@"", @[ flexOpen, flexGesture, flexLaunch, flexFocus ], flexFooter)
                                    ]]];

#if SPK_DEV
    NSString *instagramFooter =
        @"1. Suppresses the Instagram Beta update popup.\n"
        @"2. Drops the duplicate in-app banner sideloaded Instagram posts while the notification extension is already delivering the same push. Only acts while the app is foregrounded.";
#else
    NSString *instagramFooter =
        @"1. Drops the duplicate in-app banner sideloaded Instagram posts while the notification extension is already delivering the same push. Only acts while the app is foregrounded.";
#endif

    SPKSetting *settingsShortcut = [SPKSetting switchCellWithTitle:@"Settings shortcut"
                                                              icon:SPKSettingsIcon(@"settings")
                                                       defaultsKey:@"tools_settings_shortcut"
                                                   requiresRestart:YES];
    settingsShortcut.helpText = @"Long-press the Home tab, or the first visible tab when Home is hidden, to open Sparkle settings.";
    settingsShortcut.searchKeywords = @"quick settings access long press hold tab open settings";

    SPKSetting *shortcutHaptics = [SPKSetting switchCellWithTitle:@"Shortcut haptics"
                                                             icon:SPKSettingsIcon(@"haptics")
                                                      defaultsKey:@"tools_shortcut_haptics"];
    shortcutHaptics.helpText = @"A light tap confirms the long-press shortcuts and the feed header button.";
    shortcutHaptics.searchKeywords = @"vibration feedback shortcut";

    NSMutableArray<SPKSetting *> *settingsRows = [SPKSettingsLockRows() mutableCopy];
    [settingsRows addObjectsFromArray:@[ SPKPerAccountSetting(), settingsShortcut, shortcutHaptics ]];

    SPKSetting *welcomeTour = [SPKSetting buttonCellWithTitle:@"Show welcome tour"
                                                     subtitle:nil
                                                         icon:SPKSettingsIcon(@"compass")
                                                       action:^(void) {
                                                           [SPKOnboardingViewController presentFromViewController:nil onFinish:nil];
                                                       }];
    welcomeTour.searchKeywords = @"onboarding intro welcome";

    SPKSetting *whatsNew = [SPKSetting buttonCellWithTitle:@"Show what's new"
                                                  subtitle:nil
                                                      icon:SPKSettingsIcon(@"notes")
                                                    action:^(void) {
                                                        [SPKWhatsNewViewController presentFromViewController:nil onFinish:nil];
                                                    }];

    // A way back into settings even when the shortcut or the tab bar fails.
    SPKSetting *openAtLaunch = [SPKSetting switchCellWithTitle:@"Open settings at launch"
                                                          icon:SPKSettingsIcon(@"play")
                                                   defaultsKey:@"tools_open_settings_on_launch"];
    openAtLaunch.helpText = @"Opens Sparkle settings each time Instagram starts.";
    openAtLaunch.searchKeywords = @"startup launch open automatically";

    SPKSetting *turnOffSafeMode = [SPKSetting buttonCellWithTitle:@"Turn off safe mode"
                                                         subtitle:nil
                                                             icon:SPKSettingsIcon(@"undo_circle")
                                                           action:^(void) {
                                                               SPKStabilityGuardReset();
                                                               [SPKUtils showRestartConfirmation];
                                                           }];
    turnOffSafeMode.helpText = @"Bring the features back after a crash put Sparkle to sleep.";
    turnOffSafeMode.searchKeywords = @"clear safe mode crash recovery";

    SPKSetting *turnOffAll = [SPKSetting switchCellWithTitle:@"Turn off all features"
                                                        icon:SPKSettingsIcon(@"circle_off")
                                                 defaultsKey:@"tools_disable_all"
                                             requiresRestart:YES];
    turnOffAll.helpText = @"Suspend every feature at once, keeping your settings.";

    NSMutableArray<SPKSetting *> *recoveryRows = [@[ openAtLaunch, turnOffSafeMode, turnOffAll ] mutableCopy];
#if SPK_DEV
    // Dev builds only: wipe the intro-sheet state so the onboarding and What's
    // New gating fire from scratch on the next launch.
    [recoveryRows addObject:[SPKSetting buttonCellWithTitle:@"[DEV] Reset intro state"
                                                   subtitle:nil
                                                       icon:SPKSettingsIcon(@"beaker")
                                                     action:^(void) {
                                                         NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
                                                         [defaults removeObjectForKey:@"app_first_run"];
                                                         [defaults removeObjectForKey:@"app_last_whatsnew_version"];
                                                         [SPKUtils showRestartConfirmation];
                                                     }]];
#endif

    // Everyday settings first; recovery, which is rarely needed, closes the page.
    NSMutableArray *sections = [NSMutableArray arrayWithArray:@[
        SPKTopicSection(@"Settings", settingsRows, nil),
        SPKTopicSection(@"Help", @[ welcomeTour, whatsNew ], nil),
        SPKTopicSection(@"Instagram", instagramCells, instagramFooter),
    ]];
#if SPK_DEV
    [sections addObject:SPKTopicSection(@"Diagnostics",
                                        @[ [SPKHookBisectSettingsProvider rootSetting] ],
                                        @"Skip individual hook installers at launch to isolate a crash or a slowdown to one feature.")];
#endif
    [sections addObject:SPKTopicSection(@"Recovery", recoveryRows,
                                        @"Turn off safe mode clears failed-launch counters and temporary hook suppression, for when features seem "
                                        @"switched off. Turn off all features suppresses every Sparkle hook but the shortcut to this screen, to isolate a crash.")];

    return SPKTopicNavigationSetting(@"Tools", @"toolbox", 24.0, sections);
}

@end
