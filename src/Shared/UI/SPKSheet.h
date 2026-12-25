#import <UIKit/UIKit.h>

#import "../../Settings/SPKSettingsPanelViewController.h"
#import "../../Settings/SPKTopicSettingsSupport.h"

NS_ASSUME_NONNULL_BEGIN

#ifdef __cplusplus
extern "C" {
#endif

/// The sheet of the settings, over any screen. Its rows work through their own blocks, and
/// `sections` is read again after each change. `help` is the text behind the ⓘ button.
SPKSettingsPanelViewController *SPKPresentSheet(UIViewController *controller, NSString *title, NSString *_Nullable help, NSArray<NSDictionary *> * (^sections)(void));

/// A row that closes the sheet, then runs its action.
SPKSetting *SPKSheetAction(NSString *title, UIImage *_Nullable icon, void (^action)(void));

/// One answer among several, each with its title and its value. The sheet closes once picked.
SPKSetting *SPKSheetChoice(NSString *title, NSArray<NSArray<NSString *> *> *answers, NSString *picked, void (^change)(NSString *value));

/// A sheet that only holds actions.
void SPKPresentActionSheet(UIViewController *controller, NSString *title, NSArray<SPKSetting *> *actions);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
