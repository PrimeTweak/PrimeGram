#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT void SPKStabilityGuardBeginLaunch(void);
FOUNDATION_EXPORT void SPKStabilityGuardMarkHooksFinished(void);
// This launch has been marked stable. Posted once per process, on the main queue.
FOUNDATION_EXPORT NSNotificationName const SPKStabilityGuardLaunchDidStabilizeNotification;
FOUNDATION_EXPORT BOOL SPKStabilityGuardIsLaunchStable(void);
FOUNDATION_EXPORT BOOL SPKStabilityGuardIsSafeStartupMode(void);
FOUNDATION_EXPORT void SPKStabilityGuardReset(void);

// Explains safe mode and offers to turn it off. Does nothing when safe mode is off. Main thread
// only, once the app is active.
FOUNDATION_EXPORT void SPKStabilityGuardPresentSafeModeAlertIfNeeded(void);

NS_ASSUME_NONNULL_END
