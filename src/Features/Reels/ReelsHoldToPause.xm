#import "../../Shared/MobileConfig/SPKMobileConfigOverrides.h"
#import "../../Utils.h"

// Instagram opens a menu when a reel is held. Answering "no" to its own switch brings back the
// pause while holding, 2x on the sides and the timeline.

static NSString *const kSPKReelsHoldPausePrefKey = @"reels_hold_to_pause";

static uint32_t const kSPKReelsHoldConfig = 121815;
static uint32_t const kSPKReelsHoldMenuGateIndex = 0;
static uint32_t const kSPKReelsHoldPressDurationIndex = 2;

extern "C" void SPKInstallReelsHoldToPauseHooksIfNeeded(void) {
    // Read each time, so turning the option off works for the next reels.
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
            return;
        }
        SPKMobileConfigOverrideBool(params[0], kSPKReelsHoldPausePrefKey, NO);
        SPKMobileConfigOverrideDouble(params[1], kSPKReelsHoldPausePrefKey, 0);
    });
}
