#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, SPKPlaybackSurface) {
    SPKPlaybackSurfaceStories = 0,
    SPKPlaybackSurfaceReels,
};

/// How long a chosen speed stays.
typedef NS_ENUM(NSInteger, SPKPlaybackSpeedScope) {
    SPKPlaybackSpeedScopeVideo = 0,
    SPKPlaybackSpeedScopeSession,
    SPKPlaybackSpeedScopeAlways,
};

/// Sent when the speed changes, for reels or for stories.
FOUNDATION_EXPORT NSNotificationName const SPKPlaybackSpeedDidChangeNotification;

FOUNDATION_EXPORT double const SPKPlaybackSpeedMinimum;
FOUNDATION_EXPORT double const SPKPlaybackSpeedMaximum;
FOUNDATION_EXPORT double const SPKPlaybackSpeedStep;

#ifdef __cplusplus
extern "C" {
#endif

/// YES when the option is on.
BOOL SPKPlaybackControlsEnabled(SPKPlaybackSurface surface);

NSString *SPKPlaybackSpeedScopePreferenceKey(SPKPlaybackSurface surface);
SPKPlaybackSpeedScope SPKPlaybackSpeedCurrentScope(SPKPlaybackSurface surface);
void SPKPlaybackSpeedSetScope(SPKPlaybackSurface surface, SPKPlaybackSpeedScope scope, id _Nullable currentItem);

/// The speed of a video. 1.0 when the option is off.
double SPKPlaybackSpeedEffective(SPKPlaybackSurface surface, id _Nullable item);

/// Saves a chosen speed.
void SPKPlaybackSpeedSetForItem(SPKPlaybackSurface surface, double speed, id _Nullable item);

/// The viewer has closed: back to 1x, unless the speed is kept.
void SPKPlaybackSpeedEndSession(SPKPlaybackSurface surface);

double SPKPlaybackSpeedClamp(double speed);
BOOL SPKPlaybackSpeedIsNormal(double speed);

/// "1.5×"
NSString *SPKPlaybackSpeedLabel(double speed);
NSArray<NSNumber *> *SPKPlaybackSpeedPresets(void);
NSString *SPKPlaybackSpeedScopeTitle(SPKPlaybackSpeedScope scope);
/// "video", "session" or "always"
NSString *SPKPlaybackSpeedScopeValue(SPKPlaybackSpeedScope scope);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
