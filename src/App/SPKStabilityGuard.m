// Turns safe mode on after several launches in a row that never became stable, so a crash at
// launch cannot lock Instagram. Leaving the app during a launch does not count.
#import "../Shared/UI/SPKDialog.h"
#import "SPKStabilityGuard.h"

#import <UIKit/UIKit.h>

#import "../Shared/UI/SPKIGAlertPresenter.h"
#import "../Utils.h"

static NSString *const kSPKStabilityLaunchStartedAtKey = @"app_launch_started_at";
static NSString *const kSPKStabilityLaunchCompletedAtKey = @"app_launch_completed_at";
static NSString *const kSPKStabilityFailedLaunchCountKey = @"app_failed_launch_count";
static NSString *const kSPKStabilityLaunchLeftByUserKey = @"app_launch_left_by_user";
static NSString *const kSPKSafeStartupModeKey = @"app_safe_startup";
static NSString *const kSPKSafeStartupReasonKey = @"app_safe_startup_reason";

static NSTimeInterval const kSPKStabilityRecentLaunchWindow = 300.0;
static NSInteger const kSPKStabilityFailureThreshold = 2;

static NSTimeInterval SPKNow(void) {
    return [NSDate date].timeIntervalSince1970;
}

void SPKStabilityGuardBeginLaunch(void) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSTimeInterval now = SPKNow();
    NSTimeInterval previousStart = [defaults doubleForKey:kSPKStabilityLaunchStartedAtKey];
    NSInteger failedLaunches = [defaults integerForKey:kSPKStabilityFailedLaunchCountKey];
    BOOL previousLaunchLeftByUser = [defaults boolForKey:kSPKStabilityLaunchLeftByUserKey];
    [defaults removeObjectForKey:kSPKStabilityLaunchLeftByUserKey];

    if (previousStart > 0.0 && !previousLaunchLeftByUser) {
        BOOL recentIncompleteLaunch = (now - previousStart) <= kSPKStabilityRecentLaunchWindow;
        failedLaunches = recentIncompleteLaunch ? failedLaunches + 1 : 0;
        [defaults setInteger:failedLaunches forKey:kSPKStabilityFailedLaunchCountKey];

        if (recentIncompleteLaunch && failedLaunches >= kSPKStabilityFailureThreshold) {
            [defaults setBool:YES forKey:kSPKSafeStartupModeKey];
            [defaults setObject:@"Repeated incomplete launches" forKey:kSPKSafeStartupReasonKey];
            SPKLog(@"Stability", @"Safe mode turned on after %ld incomplete launches", (long)failedLaunches);
        }
    }

    [defaults setDouble:now forKey:kSPKStabilityLaunchStartedAtKey];

    if ([defaults boolForKey:kSPKSafeStartupModeKey]) {
        NSString *reason = [defaults stringForKey:kSPKSafeStartupReasonKey] ?: @"unknown";
        SPKLog(@"Stability", @"Safe mode is on: %@", reason);
    }
    [defaults synchronize];

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationWillResignActiveNotification
                                                          object:nil
                                                           queue:nil
                                                      usingBlock:^(__unused NSNotification *note) {
                                                          NSUserDefaults *launchDefaults = [NSUserDefaults standardUserDefaults];
                                                          if ([launchDefaults doubleForKey:kSPKStabilityLaunchStartedAtKey] <= 0.0 ||
                                                              [launchDefaults boolForKey:kSPKStabilityLaunchLeftByUserKey]) {
                                                              return;
                                                          }
                                                          // The app can be closed from the app switcher at
                                                          // any moment, so the value is saved now.
                                                          [launchDefaults setBool:YES forKey:kSPKStabilityLaunchLeftByUserKey];
                                                          [launchDefaults synchronize];
                                                      }];
    });
}

NSNotificationName const SPKStabilityGuardLaunchDidStabilizeNotification = @"SPKStabilityGuardLaunchDidStabilizeNotification";
static BOOL sSPKLaunchStable = NO;

BOOL SPKStabilityGuardIsLaunchStable(void) {
    return sSPKLaunchStable;
}

void SPKStabilityGuardMarkHooksFinished(void) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults removeObjectForKey:kSPKStabilityLaunchStartedAtKey];
    [defaults removeObjectForKey:kSPKStabilityLaunchLeftByUserKey];
    [defaults setInteger:0 forKey:kSPKStabilityFailedLaunchCountKey];
    [defaults setDouble:SPKNow() forKey:kSPKStabilityLaunchCompletedAtKey];
    [defaults synchronize];
    sSPKLaunchStable = YES;
    [[NSNotificationCenter defaultCenter] postNotificationName:SPKStabilityGuardLaunchDidStabilizeNotification object:nil];
}

BOOL SPKStabilityGuardIsSafeStartupMode(void) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:kSPKSafeStartupModeKey];
}

void SPKStabilityGuardPresentSafeModeAlertIfNeeded(void) {
    if (!SPKStabilityGuardIsSafeStartupMode()) {
        return;
    }

    [SPKDialog presentFromController:nil
                                                 title:@"PrimeGram safe mode"
                                               message:@"Instagram closed before finishing launch several times in a row, so PrimeGram turned its features off to get you back into the app.\n\n"
                                                        "Every PrimeGram feature is disabled right now. Only PrimeGram Settings is reachable. Turn Safe Mode off to enable them again."
                                               actions:@[
                                                   [SPKDialogAction actionWithTitle:@"Turn off safe mode"
                                                                               style:SPKDialogActionStyleDefault
                                                                             handler:^{
                                                                                 SPKStabilityGuardReset();
                                                                                 [SPKUtils showRestartConfirmation];
                                                                             }],
                                                   [SPKDialogAction actionWithTitle:@"Open PrimeGram settings"
                                                                               style:SPKDialogActionStyleDefault
                                                                             handler:^{
                                                                                 [SPKUtils showSettingsForTopicTitle:@"Tools"];
                                                                             }],
                                                   [SPKDialogAction actionWithTitle:@"Not now"
                                                                               style:SPKDialogActionStyleCancel
                                                                             handler:nil],
                                               ]];
}

void SPKStabilityGuardReset(void) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults removeObjectForKey:kSPKStabilityLaunchStartedAtKey];
    [defaults removeObjectForKey:kSPKStabilityFailedLaunchCountKey];
    [defaults removeObjectForKey:kSPKStabilityLaunchLeftByUserKey];
    [defaults removeObjectForKey:kSPKSafeStartupModeKey];
    [defaults removeObjectForKey:kSPKSafeStartupReasonKey];
    [defaults removeObjectForKey:kSPKStabilityLaunchCompletedAtKey];
    [defaults synchronize];
}
