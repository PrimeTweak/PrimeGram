#import "SPKSettingsViewController.h"

NS_ASSUME_NONNULL_BEGIN

/// The tab bar on one page. The layout, the tabs, the launch tab, the swipe and the scrolling
/// apply together, with one restart. The rest applies right away.
@interface SPKTabEditorViewController : SPKSettingsViewController
@end

/// The name of the current layout.
FOUNDATION_EXPORT NSString *SPKTabEditorLayoutSummary(void);
/// What the page saves once applied.
FOUNDATION_EXPORT NSArray<NSString *> *SPKTabEditorKeys(void);
/// The settings of the page that apply right away, for the search.
FOUNDATION_EXPORT NSArray *SPKTabEditorSearchSections(void);

NS_ASSUME_NONNULL_END
