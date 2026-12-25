#import "SPKHookBisectSettingsProvider.h"

#if SPK_DEV

#import <UIKit/UIKit.h>

#import "../../App/SPKHookBisect.h"
#import "../../Utils.h"
#import "../SPKSettingsViewController.h"
#import "../SPKTopicSettingsSupport.h"

// Updates the rows after a button changed many of them.
static void SPKHookBisectReloadVisibleSettings(void) {
    UIViewController *presenter = UIApplication.sharedApplication.keyWindow.rootViewController;
    while (presenter.presentedViewController)
        presenter = presenter.presentedViewController;

    SPKSettingsViewController *settingsVC = nil;
    if ([presenter isKindOfClass:SPKSettingsViewController.class]) {
        settingsVC = (SPKSettingsViewController *)presenter;
    } else if ([presenter isKindOfClass:UINavigationController.class]) {
        UIViewController *top = ((UINavigationController *)presenter).topViewController;
        if ([top isKindOfClass:SPKSettingsViewController.class])
            settingsVC = (SPKSettingsViewController *)top;
    }
    [settingsVC.tableView reloadData];
}

static SPKSetting *SPKHookBisectInstallerRow(NSString *installerName) {
    BOOL essential = SPKHookBisectInstallerIsEssential(installerName);
    // On means installed; the saved value means skipped.
    SPKSetting *row = [SPKSetting switchCellWithTitle:SPKHookBisectDisplayName(installerName)
                                             subtitle:essential ? @"Always installed" : @""
                                                 icon:SPKSettingsIcon(@"toolbox")
                                          defaultsKey:@""];
    row.requiresRestart = YES;
    row.switchValueProvider = ^BOOL {
        return !SPKHookBisectInstallerIsSkipped(installerName);
    };
    row.switchChangeHandler = ^(BOOL isOn) {
        SPKHookBisectSetInstaller(installerName, !isOn);
    };
    if (essential) {
        row.enabledProvider = ^BOOL {
            return NO;
        };
    }
    return row;
}

@implementation SPKHookBisectSettingsProvider

+ (SPKSetting *)rootSetting {
    NSArray<NSDictionary *> *groups = SPKHookBisectRegisteredGroups();

    // A button, because only buttons and pages can show a number. A tap refreshes it.
    SPKSetting *status = [SPKSetting buttonCellWithTitle:@"Skipped installers"
                                                subtitle:nil
                                                    icon:SPKSettingsIcon(@"info")
                                                  action:^{
                                                      SPKHookBisectReloadVisibleSettings();
                                                  }];
    status.accessoryTextProvider = ^NSString * {
        return [NSString stringWithFormat:@"%lu of %lu",
                                          (unsigned long)SPKHookBisectSkippedCount(),
                                          (unsigned long)SPKHookBisectRegisteredInstallerCount()];
    };

    SPKSetting *skipHalf = [SPKSetting buttonCellWithTitle:@"Skip half of remaining"
                                                  subtitle:nil
                                                      icon:SPKSettingsIcon(@"left_right")
                                                    action:^{
                                                        NSUInteger skipped = SPKHookBisectSkipHalfOfRemaining();
                                                        SPKHookBisectReloadVisibleSettings();
                                                        if (skipped > 0)
                                                            [SPKUtils showRestartConfirmation];
                                                    }];

    SPKSetting *skipAll = [SPKSetting buttonCellWithTitle:@"Skip all"
                                                 subtitle:nil
                                                     icon:SPKSettingsIcon(@"circle_xmark")
                                                   action:^{
                                                       SPKHookBisectSetAll(YES);
                                                       SPKHookBisectReloadVisibleSettings();
                                                       [SPKUtils showRestartConfirmation];
                                                   }];

    SPKSetting *restoreAll = [SPKSetting buttonCellWithTitle:@"Restore all"
                                                    subtitle:nil
                                                        icon:SPKSettingsIcon(@"undo_circle")
                                                      action:^{
                                                          SPKHookBisectSetAll(NO);
                                                          SPKHookBisectReloadVisibleSettings();
                                                          [SPKUtils showRestartConfirmation];
                                                      }];

    // One restart at the end of a round, not one per switch.
    SPKSetting *relaunch = [SPKSetting buttonCellWithTitle:@"Relaunch Instagram"
                                                  subtitle:nil
                                                      icon:SPKSettingsIcon(@"arrow_cw")
                                                    action:^{
                                                        [SPKUtils showRestartConfirmation];
                                                    }];

    NSMutableArray *sections = [NSMutableArray array];
    [sections addObject:SPKTopicSection(@"Bisect",
                                        @[ status, skipHalf, skipAll, restoreAll, relaunch ],
                                        @"Turn an installer off to keep its hooks from being installed on the next launch. "
                                        @"This is not the same as turning the feature off: most installers run regardless of "
                                        @"their own preference, so a disabled feature can still have its hooks (and their "
                                        @"per-layout work) in place.\n\n"
                                        @"To find a regression: Skip Half of Remaining, relaunch, test. If the problem is gone "
                                        @"the cause is in the half that was skipped, so Restore All and skip the other half "
                                        @"instead. Repeat until one installer is left. Every change needs a relaunch.")];

    for (NSDictionary *group in groups) {
        NSArray<NSString *> *installers = group[@"installers"];
        NSMutableArray *rows = [NSMutableArray array];
        for (NSString *installerName in installers) {
            [rows addObject:SPKHookBisectInstallerRow(installerName)];
        }
        if (rows.count > 0)
            [sections addObject:SPKTopicSection(group[@"surface"], rows, nil)];
    }

    if (groups.count == 0) {
        [sections addObject:SPKTopicSection(@"",
                                            @[ [SPKSetting staticCellWithTitle:@"No installers recorded yet"
                                                                      subtitle:@"Reopen this page a moment after launch."
                                                                          icon:SPKSettingsIcon(@"info")] ],
                                            nil)];
    }

    return [SPKSetting navigationCellWithTitle:@"Hook bisect"
                                      subtitle:nil
                                          icon:SPKSettingsIcon(@"beaker")
                                   navSections:sections];
}

@end

#endif // SPK_DEV
