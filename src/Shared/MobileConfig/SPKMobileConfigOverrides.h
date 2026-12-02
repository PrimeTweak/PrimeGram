#import <Foundation/Foundation.h>

// Answers chosen MobileConfig parameters with a fixed value while a preference is on, so a
// server-gated Instagram feature can be forced on or off.

// Parameter IDs change with every build, but (config, index) pairs are stable; Instagram
// ships a table mapping each pair to the build's ID, looked up at launch.

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(uint16_t, SPKMobileConfigParamType) {
    SPKMobileConfigParamTypeBool = 1,
    SPKMobileConfigParamTypeInt = 2,
    SPKMobileConfigParamTypeString = 3,
    SPKMobileConfigParamTypeDouble = 4,
};

typedef struct {
    uint32_t index;
    SPKMobileConfigParamType type;
} SPKMobileConfigParamSpec;

#ifdef __cplusplus
extern "C" {
#endif

// Resolves every listed parameter of `config` into `outParams`, in order. Returns NO (all
// outputs 0) unless each has one consistent row of the expected type in one shared group,
// so a feature stays stock on a build that lacks or changed the config.
BOOL SPKMobileConfigResolveParams(uint32_t config, const SPKMobileConfigParamSpec *specs, size_t count,
                                  unsigned long long *outParams);

// Registers an override. The value is returned for the parameter on every read
// while `prefKey` is on, read at call time so the toggle needs no restart for
// gates Instagram re-reads. The first registration wraps the getters.
void SPKMobileConfigOverrideBool(unsigned long long param, NSString *prefKey, BOOL value);
void SPKMobileConfigOverrideDouble(unsigned long long param, NSString *prefKey, double value);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
