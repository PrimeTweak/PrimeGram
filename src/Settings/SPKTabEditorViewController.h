#import "SPKSettingsViewController.h"

NS_ASSUME_NONNULL_BEGIN

/// The tab bar on one page: layout, tabs, order, launch tab and swipe. Changes apply together,
/// with one restart.
@interface SPKTabEditorViewController : SPKSettingsViewController
@end

/// The name of the current layout.
FOUNDATION_EXPORT NSString *SPKTabEditorLayoutSummary(void);

NS_ASSUME_NONNULL_END
