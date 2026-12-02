#import <UIKit/UIKit.h>

#import "../../Settings/SPKSettingsViewController.h"

NS_ASSUME_NONNULL_BEGIN

/// Download-related settings: history, auto-save, quality, behavior and audio.
/// Opened by the Downloads settings row, and by the settings button of the history.
@interface SPKDownloadsSettingsViewController : SPKSettingsViewController

/// Sections used for settings search indexing.
+ (NSArray *)searchSections;

@end

NS_ASSUME_NONNULL_END
