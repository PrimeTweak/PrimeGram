#import "../../Settings/SPKSettingsViewController.h"
#import "SPKFakeLocation.h"

NS_ASSUME_NONNULL_BEGIN

/// The page of the fake location: switch, place, map button and saved places.
@interface SPKFakeLocationSettingsViewController : SPKSettingsViewController
@end

/// Used by the search of the settings.
FOUNDATION_EXPORT NSArray *SPKFakeLocationSettingsSections(void);
/// "Off", or the name of the place.
FOUNDATION_EXPORT NSString *SPKFakeLocationSettingsSummary(void);

/// Asks for a name, then saves the place.
FOUNDATION_EXPORT void SPKFakeLocationPromptToSavePlace(UIViewController *_Nullable presenter, SPKFakeLocationPlace *place);

NS_ASSUME_NONNULL_END
