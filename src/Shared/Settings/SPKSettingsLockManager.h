#import "../Gallery/SPKGalleryManager.h"

NS_ASSUME_NONNULL_BEGIN

/// The lock of the settings, with its own code.
@interface SPKSettingsLockManager : SPKGalleryManager

+ (instancetype)sharedManager;
- (void)lockSettings;

@end

NS_ASSUME_NONNULL_END
