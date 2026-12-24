#import "../../Settings/SPKSettingsViewController.h"
#import "SPKFakeLocation.h"

NS_ASSUME_NONNULL_BEGIN

/// The page of the fake location, opened from the friends map: switch, place, map button and
/// saved places.
@interface SPKFakeLocationSettingsViewController : SPKSettingsViewController
/// The settings open the saved places alone, since the rest is in a panel there.
- (instancetype)initWithSavedPlacesOnly:(BOOL)savedPlacesOnly;
@end

/// The switch of the fake location, with its options in a panel.
FOUNDATION_EXPORT SPKSetting *SPKFakeLocationSetting(void);

/// Asks for a name, then saves the place.
FOUNDATION_EXPORT void SPKFakeLocationPromptToSavePlace(UIViewController *_Nullable presenter, SPKFakeLocationPlace *place);

NS_ASSUME_NONNULL_END
