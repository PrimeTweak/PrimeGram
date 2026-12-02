#import "../../Shared/MobileConfig/SPKMobileConfigOverrides.h"
#import "../../Utils.h"

// Hold to pause reels. Config ig_reels_long_press_overflow_menu (121815) turns the hold into a
// playback menu (param 0, bool) with its press duration (param 2, double); answering false and 0,
// as outside the rollout, brings back the classic hold (pause, 2x on the sides, scrubbing).

static NSString *const kSPKReelsHoldPausePrefKey = @"reels_hold_to_pause";

static uint32_t const kSPKReelsHoldConfig = 121815;
static uint32_t const kSPKReelsHoldMenuGateIndex = 0;
static uint32_t const kSPKReelsHoldPressDurationIndex = 2;

extern "C" void SPKInstallReelsHoldToPauseHooksIfNeeded(void) {
    // Instagram's getters are wrapped only once the preference is on; they re-check it on
    // every read, so turning it off applies to reels opened afterwards.
    if (![SPKUtils getBoolPref:kSPKReelsHoldPausePrefKey])
        return;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        SPKMobileConfigParamSpec const specs[] = {
            {kSPKReelsHoldMenuGateIndex, SPKMobileConfigParamTypeBool},
            {kSPKReelsHoldPressDurationIndex, SPKMobileConfigParamTypeDouble},
        };
        unsigned long long params[2] = {};
        if (!SPKMobileConfigResolveParams(kSPKReelsHoldConfig, specs, 2, params)) {
            SPKLog(@"ReelsHold", @"Config %u not resolved; keeping Instagram's hold", kSPKReelsHoldConfig);
            return;
        }
        SPKMobileConfigOverrideBool(params[0], kSPKReelsHoldPausePrefKey, NO);
        SPKMobileConfigOverrideDouble(params[1], kSPKReelsHoldPausePrefKey, 0);
    });
}
