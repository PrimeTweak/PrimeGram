// Finds which part of the tweak causes a problem. Settings > Tools > Hook Bisect turns
// installers off by halves, one relaunch at a time, because most hooks stay installed when
// their option is off.

// Built only when SPK_DEV is defined. In a release build, SPK_INSTALL just calls the installer.

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

#if SPK_DEV

/// Records an installer and says whether to skip it. Skipped installers are recorded too, so
/// the page can list them.
FOUNDATION_EXPORT BOOL SPKHookBisectShouldSkipInstaller(const char *installerName);

/// Names the screen the next installers belong to, so the page can group them.
FOUNDATION_EXPORT void SPKHookBisectSetCurrentSurface(NSString *surface);

/// Groups of { surface, installers } in install order. An installer used by several screens is
/// listed under the first one; skipping it applies everywhere.
FOUNDATION_EXPORT NSArray<NSDictionary *> *SPKHookBisectRegisteredGroups(void);

/// Installers that are never skipped, so the settings always stay reachable.
FOUNDATION_EXPORT BOOL SPKHookBisectInstallerIsEssential(NSString *installerName);

/// The installer's name without its prefix and suffix, for display.
FOUNDATION_EXPORT NSString *SPKHookBisectDisplayName(NSString *installerName);

FOUNDATION_EXPORT BOOL SPKHookBisectInstallerIsSkipped(NSString *installerName);
FOUNDATION_EXPORT void SPKHookBisectSetInstaller(NSString *installerName, BOOL skipped);

/// Number of registered installers currently marked skipped.
FOUNDATION_EXPORT NSUInteger SPKHookBisectSkippedCount(void);

/// Number of registered installers that can be skipped (essential ones excluded).
FOUNDATION_EXPORT NSUInteger SPKHookBisectRegisteredInstallerCount(void);

/// Marks every registered non-essential installer skipped / unskipped.
FOUNDATION_EXPORT void SPKHookBisectSetAll(BOOL skipped);

/// Skips the first half of the installers still running. Returns how many were skipped, 0 when
/// one is left.
FOUNDATION_EXPORT NSUInteger SPKHookBisectSkipHalfOfRemaining(void);

#else // SPK_DEV

// Release build: nothing is skipped or recorded.
#define SPKHookBisectShouldSkipInstaller(installerName) (NO)
#define SPKHookBisectSetCurrentSurface(surface) ((void)0)

#endif // SPK_DEV

NS_ASSUME_NONNULL_END
