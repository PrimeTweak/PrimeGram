#import "../InstagramHeaders.h"
#import "../Shared/Navigation/SPKTabConfiguration.h"
#import "../Tweak.h"
#import "../Utils.h"
#import "SPKCore.h"
#import "SPKFlexLoader.h"
#import "SPKPerfMeter.h"
#import "SPKStabilityGuard.h"
#import "SPKStartupProfiler.h"
#import "SPKVersionWarning.h"

static BOOL sSPKAppDidBecomeActive = NO;
static BOOL sSPKStagedHooksFinished = NO;
static BOOL sSPKStabilityCompletionScheduled = NO;
static BOOL sSPKSafeModeAlertScheduled = NO;

// Safe mode suppresses every feature hook, which is indistinguishable from
// Sparkle being broken unless we say so. Explain it once per launch, and keep
// explaining on later launches until the user turns it off — a missed alert
// otherwise leaves them stuck with a silently inert tweak.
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

static void SPKScheduleHookPhase(NSTimeInterval delay, NSString *name, dispatch_block_t block, BOOL finalPhase) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        SPKStartupMark([NSString stringWithFormat:@"%@ hooks begin", name]);
        if (block)
            block();
        SPKStartupMark([NSString stringWithFormat:@"%@ hooks installed", name]);
        if (finalPhase) {
            sSPKStagedHooksFinished = YES;
            SPKMarkLaunchStableIfReady();
        }
    });
}

// The surface Instagram opens on is built within a few hundred milliseconds of launch, so its
// hooks go first or they miss its first render. Feed already leads; Explore and Saved have no
// surface of their own.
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

static NSString *SPKHookPhaseName(SPKSurface surface) {
    switch (surface) {
    case SPKSurfaceGeneralUI: return @"general UI";
    case SPKSurfaceFeed: return @"feed";
    case SPKSurfaceStories: return @"stories";
    case SPKSurfaceReels: return @"reels";
    case SPKSurfaceMessages: return @"messages";
    case SPKSurfaceProfile: return @"profile";
    }
    return @"unknown";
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
            SPKScheduleHookPhase(0.10, SPKHookPhaseName(launchSurface), ^{
                SPKCoreInstallSurfaceHooks(launchSurface);
            },
                                 NO);
        }

        NSTimeInterval delay = 0.25;
        for (NSUInteger i = 0; i < order.count; i++) {
            SPKSurface surface = (SPKSurface)order[i].unsignedIntegerValue;
            SPKScheduleHookPhase(delay, SPKHookPhaseName(surface), ^{
                SPKCoreInstallSurfaceHooks(surface);
            },
                                 i == order.count - 1);
            delay += 0.10;
        }
    });
}

%hook IGInstagramAppDelegate
- (_Bool)application:(UIApplication *)application willFinishLaunchingWithOptions:(id)arg2 {
    SPKStartupMark(@"willFinishLaunching begin");
    SPKCoreRegisterBootstrapDefaults();
    SPKStabilityGuardBeginLaunch();
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    // Instagram's own override, answered for it: NO while the tweak is asked to
    // take the glass away, untouched otherwise.
    if ([SPKUtils spk_isLiquidGlassDisabled])
        [defaults setBool:NO forKey:@"instagram.override.project.lucent.navigation"];
    else
        [defaults removeObjectForKey:@"instagram.override.project.lucent.navigation"];
    [defaults removeObjectForKey:@"liquid_glass_override_enabled"];
    [defaults removeObjectForKey:@"IGLiquidGlassOverrideEnabled"];
    SPKCoreInstallLaunchCriticalHooks();
    SPKStartupMark(@"launch critical hooks installed");

    return %orig;
}

- (_Bool)application:(UIApplication *)application didFinishLaunchingWithOptions:(id)arg2 {
    SPKStartupMark(@"didFinishLaunching begin");
    BOOL result = %orig;
    SPKStartupMark(@"didFinishLaunching orig returned");
    SPKScheduleStagedFeatureHooks();
    SPKPerfMeterStartIfEnabled();

    double openDelay = [SPKUtils getBoolPref:@"tools_open_settings_on_launch"] ? 0.0 : 5.0;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(openDelay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (SPKCoreOnboardingPending() || SPKCoreWhatsNewPending() || [SPKUtils getBoolPref:@"tools_open_settings_on_launch"]) {
            SPKLog(@"Bootstrap", @"Intro sheet pending or launch-open enabled; presenting settings");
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
    // The HUD needs a window scene, which is not guaranteed at didFinishLaunching.
    SPKPerfMeterStartIfEnabled();
    SPKPresentSafeModeAlertIfNeeded();

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        [SPKUtils evaluateAutomaticCacheClearIfNeeded];
    });

    if ([SPKUtils getBoolPref:@"tools_flex_app_start"]) {
        SPKFlexShowExplorer(@"focus");
    }
}
%end
