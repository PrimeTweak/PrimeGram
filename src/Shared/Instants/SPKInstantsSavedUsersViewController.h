#import "../UI/SPKUserListViewController.h"
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// The people whose Instants are in the Gallery. A tap shows theirs.
@interface SPKInstantsSavedUsersViewController : SPKUserListViewController

/// Opens the list.
+ (void)presentFromViewController:(nullable UIViewController *)presenter;

@end

NS_ASSUME_NONNULL_END
