#import <UIKit/UIKit.h>

#import "SPKSetting.h"

NS_ASSUME_NONNULL_BEGIN

/// The end of a settings row: one round icon, ••• for its other options, then its switch. Each
/// round turns pale while its own switch is off, and none of them ever changes place.
@interface SPKSettingsRowControl : UIView

- (instancetype)initWithRow:(SPKSetting *)row toggle:(nullable UISwitch *)toggle;
/// The same, with the ⓘ of the row in front of its switch.
- (instancetype)initWithRow:(SPKSetting *)row toggle:(nullable UISwitch *)toggle helpButton:(nullable UIButton *)helpButton;
@property (nonatomic, strong, readonly, nullable) UISwitch *toggle;
/// Reads the settings again. The switch keeps its own animation.
- (void)refreshAnimated:(BOOL)animated;

@end

NS_ASSUME_NONNULL_END
