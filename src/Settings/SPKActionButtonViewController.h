#import "../Shared/ActionButton/ActionButtonCore.h"
#import "SPKSettingsViewController.h"

NS_ASSUME_NONNULL_BEGIN

/// The page of the action button of one screen: what a tap runs, then the menu that holding it
/// opens.
@interface SPKActionButtonViewController : SPKSettingsViewController

- (instancetype)initWithSource:(SPKActionButtonSource)source;

/// What the search finds in the page.
+ (NSArray *)searchSectionsForSource:(SPKActionButtonSource)source;

@end

NS_ASSUME_NONNULL_END
