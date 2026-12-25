#import <UIKit/UIKit.h>

#import "SPKSetting.h"

NS_ASSUME_NONNULL_BEGIN

@class SPKSettingsPanelViewController;

@protocol SPKSettingsPanelDelegate <NSObject>
- (void)panel:(SPKSettingsPanelViewController *)panel setSwitchRow:(SPKSetting *)row on:(BOOL)on;
- (void)panel:(SPKSettingsPanelViewController *)panel pickCommand:(UICommand *)command ofRow:(SPKSetting *)row;
- (void)panel:(SPKSettingsPanelViewController *)panel setStepperRow:(SPKSetting *)row value:(double)value;
- (void)panel:(SPKSettingsPanelViewController *)panel setText:(NSString *)text ofRow:(SPKSetting *)row;
/// Called once the panel is closed, for a row that leads elsewhere.
- (void)panel:(SPKSettingsPanelViewController *)panel openRow:(SPKSetting *)row;
- (void)panelDidClose:(SPKSettingsPanelViewController *)panel;
@optional
/// Called after a switch has changed. A circle shows its state by itself, so it is left out.
- (void)panel:(SPKSettingsPanelViewController *)panel didToggleRow:(SPKSetting *)row on:(BOOL)on;
@end

/// The settings behind one row, in a sheet as tall as they are. Every change applies right
/// away. It closes with a swipe down or a tap outside.
@interface SPKSettingsPanelViewController : UIViewController

/// `sections` is read again after each change, in the same format as a page.
- (instancetype)initWithTitle:(NSString *)title sections:(NSArray<NSDictionary *> * (^)(void))sections;

@property (nonatomic, weak, nullable) id<SPKSettingsPanelDelegate> delegate;
/// The row that opened the panel. Its explanation comes first behind the ⓘ button.
@property (nonatomic, strong, nullable) SPKSetting *explainedRow;

- (void)presentFromViewController:(UIViewController *)presenter;
/// Reads the settings again.
- (void)refresh;

@end

NS_ASSUME_NONNULL_END
