#import <UIKit/UIKit.h>

#import "../../Settings/SPKSettingsViewController.h"

NS_ASSUME_NONNULL_BEGIN

/// What is saved on its own: stories, messages and Instants, where they go, and in what quality.
@interface SPKAutoSaveSettingsViewController : SPKSettingsViewController
@end

/// The row that opens this page. It names what is saved.
FOUNDATION_EXPORT SPKSetting *SPKAutoSaveRowSetting(void);

NS_ASSUME_NONNULL_END
