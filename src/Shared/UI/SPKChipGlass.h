#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// YES since iOS 26.
BOOL SPKChipGlassAvailable(void);

/// Turns a button into glass, colored when chosen. Called again after a change. NO before iOS
/// 26: the caller draws it.
BOOL SPKChipApplyGlass(UIButton *chip, BOOL selected, CGFloat cornerRadius, UIColor *_Nullable selectedTint);

/// Glass behind a button that is never chosen. NO before iOS 26.
BOOL SPKChipApplyStaticGlass(UIButton *button, CGFloat cornerRadius);

NS_ASSUME_NONNULL_END
