#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Makes a button brighter over an HDR story, like Instagram's.
FOUNDATION_EXPORT void SPKStoryApplyDynamicRangeToButton(UIButton *button);

/// Same for a color.
FOUNDATION_EXPORT UIColor *SPKStoryDynamicRangeAccentTint(UIButton *button, UIColor *color);

NS_ASSUME_NONNULL_END
