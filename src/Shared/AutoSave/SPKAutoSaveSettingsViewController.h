#import <UIKit/UIKit.h>

#import "../../Settings/SPKSettingsViewController.h"

NS_ASSUME_NONNULL_BEGIN

/// Downloads > Auto-save: the common settings, then a row for stories, messages and Instants.
@interface SPKAutoSaveSettingsViewController : SPKSettingsViewController
+ (NSArray *)searchSections;
@end

NS_ASSUME_NONNULL_END
