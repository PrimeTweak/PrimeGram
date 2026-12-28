#import <Foundation/Foundation.h>

// Instagram turns features on or off from its servers. This gives another answer while an
// option is on.

// The number of a feature changes at each version, but not its place in Instagram's own table.

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(uint16_t, SPKMobileConfigParamType) {
    SPKMobileConfigParamTypeBool = 1,
    SPKMobileConfigParamTypeInteger = 2,
    SPKMobileConfigParamTypeDouble = 4,
};

typedef struct {
    uint32_t index;
    SPKMobileConfigParamType type;
} SPKMobileConfigParamSpec;

#ifdef __cplusplus
extern "C" {
#endif

// Finds the numbers of some features. NO when one is missing, so nothing is changed.
BOOL SPKMobileConfigResolveParams(uint32_t config, const SPKMobileConfigParamSpec *specs, size_t count,
                                  unsigned long long *outParams);

// Gives this answer while `prefKey` is on. Read each time.
void SPKMobileConfigOverrideBool(unsigned long long param, NSString *prefKey, BOOL value);
void SPKMobileConfigOverrideInteger(unsigned long long param, NSString *prefKey, long long value);
void SPKMobileConfigOverrideDouble(unsigned long long param, NSString *prefKey, double value);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
