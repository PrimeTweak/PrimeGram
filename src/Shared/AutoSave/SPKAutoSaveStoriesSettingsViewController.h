#import <UIKit/UIKit.h>

#import "SPKAutoSaveSurfaceSettingsViewController.h"

NS_ASSUME_NONNULL_BEGIN

/// Downloads > Auto-save > Stories
@interface SPKAutoSaveStoriesSettingsViewController : SPKAutoSaveSurfaceSettingsViewController
@end

/// Downloads > Auto-save > Messages, for photos and videos that open once or twice
@interface SPKAutoSaveMessagesSettingsViewController : SPKAutoSaveSurfaceSettingsViewController
@end

/// Downloads > Auto-save > Instants
@interface SPKAutoSaveInstantsSettingsViewController : SPKAutoSaveSurfaceSettingsViewController
@end

NS_ASSUME_NONNULL_END
