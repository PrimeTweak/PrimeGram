#import <UIKit/UIKit.h>

#import "../../Settings/SPKSettingsViewController.h"

NS_ASSUME_NONNULL_BEGIN

/// The settings of downloads, opened from the settings or from the history.
@interface SPKDownloadsSettingsViewController : SPKSettingsViewController

/// Used by the search of the settings.
+ (NSArray *)searchSections;

@end

NS_ASSUME_NONNULL_END
