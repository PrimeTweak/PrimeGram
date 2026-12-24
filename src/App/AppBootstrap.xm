#import "../InstagramHeaders.h"
#import "../Shared/Navigation/SPKTabConfiguration.h"
#import "../Tweak.h"
#import "../Utils.h"
#import "SPKCore.h"
#import "SPKFlexLoader.h"
#import "SPKStabilityGuard.h"
#import "SPKVersionWarning.h"

static BOOL sSPKAppDidBecomeActive = NO;
static BOOL sSPKStagedHooksFinished = NO;
static BOOL sSPKStabilityCompletionScheduled = NO;
static BOOL sSPKSafeModeAlertScheduled = NO;

// Safe mode turns every feature off, which looks like a broken tweak. This alert says so once
// per launch until safe mode is turned off.
static void SPKPresentSafeModeAlertIfNeeded(void) {
    if (sSPKSafeModeAlertScheduled || !SPKStabilityGuardIsSafeStartupMode()) {
        return;
    }
    sSPKSafeModeAlertScheduled = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        SPKStabilityGuardPresentSafeModeAlertIfNeeded();
    });
}

static void SPKMarkLaunchStableIfReady(void) {
    if (!sSPKAppDidBecomeActive || !sSPKStagedHooksFinished || sSPKStabilityCompletionScheduled) {
        return;
    }
    sSPKStabilityCompletionScheduled = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        SPKStabilityGuardMarkHooksFinished();
    });
}

static void SPKScheduleHookPhase(NSTimeInterval delay, BOOL finalPhase, dispatch_block_t block) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        block();
        if (finalPhase) {
            sSPKStagedHooksFinished = YES;
            SPKMarkLaunchStableIfReady();
        }
    });
}

// Instagram builds its opening tab within a few hundred milliseconds, so that tab's hooks go
// first. Feed already leads; Explore and Saved have no hooks of their own.
static BOOL SPKLaunchSurfaceForTab(NSString *identifier, SPKSurface *surface) {
    if ([identifier isEqualToString:SPKTabIdentifierDirect])
        *surface = SPKSurfaceMessages;
    else if ([identifier isEqualToString:SPKTabIdentifierClips])
        *surface = SPKSurfaceReels;
    else if ([identifier isEqualToString:SPKTabIdentifierProfile])
        *surface = SPKSurfaceProfile;
    else
        return NO;
    return YES;
}

static void SPKScheduleStagedFeatureHooks(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSMutableArray<NSNumber *> *order = [@[
            @(SPKSurfaceGeneralUI), @(SPKSurfaceFeed), @(SPKSurfaceStories),
            @(SPKSurfaceReels), @(SPKSurfaceMessages), @(SPKSurfaceProfile)
        ] mutableCopy];

        SPKSurface launchSurface = SPKSurfaceFeed;
        if (SPKLaunchSurfaceForTab(SPKEffectiveLaunchTabIdentifierFromPreferences(), &launchSurface)) {
            [order removeObject:@(launchSurface)];
            SPKScheduleHookPhase(0.10, NO, ^{
                SPKCoreInstallSurfaceHooks(launchSurface);
            });
        }

        NSTimeInterval delay = 0.25;
        for (NSUInteger i = 0; i < order.count; i++) {
            SPKSurface surface = (SPKSurface)order[i].unsignedIntegerValue;
            SPKScheduleHookPhase(delay, i == order.count - 1, ^{
                SPKCoreInstallSurfaceHooks(surface);
            });
            delay += 0.10;
        }
    });
}

%hook IGInstagramAppDelegate
- (_Bool)application:(UIApplication *)application willFinishLaunchingWithOptions:(id)arg2 {
    SPKCoreRegisterBootstrapDefaults();
    SPKStabilityGuardBeginLaunch();
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    // Glass switches saved by older versions, which Instagram no longer reads.
    [defaults removeObjectForKey:@"instagram.override.project.lucent.navigation"];
    [defaults removeObjectForKey:@"liquid_glass_override_enabled"];
    [defaults removeObjectForKey:@"IGLiquidGlassOverrideEnabled"];
    SPKCoreInstallLaunchCriticalHooks();

    return %orig;
}

- (_Bool)application:(UIApplication *)application didFinishLaunchingWithOptions:(id)arg2 {
    BOOL result = %orig;
    SPKScheduleStagedFeatureHooks();

    double openDelay = [SPKUtils getBoolPref:@"tools_open_settings_on_launch"] ? 0.0 : 5.0;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(openDelay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (SPKCoreOnboardingPending() || SPKCoreWhatsNewPending() || [SPKUtils getBoolPref:@"tools_open_settings_on_launch"]) {
            SPKCoreShowSettingsIfNeeded([self window]);
            return;
        }
        SPKPresentVersionWarningIfNeeded();
    });
    if ([SPKUtils getBoolPref:@"tools_flex_app_launch"]) {
        SPKFlexShowExplorer(@"launch");
    }

    return result;
}

- (void)applicationDidBecomeActive:(id)arg1 {
    %orig;
    sSPKAppDidBecomeActive = YES;
    SPKMarkLaunchStableIfReady();
    SPKPresentSafeModeAlertIfNeeded();

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        [SPKUtils evaluateAutomaticCacheClearIfNeeded];
    });

    if ([SPKUtils getBoolPref:@"tools_flex_app_start"]) {
        SPKFlexShowExplorer(@"focus");
    }
}
%end
