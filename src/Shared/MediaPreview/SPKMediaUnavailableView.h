#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Says that a file cannot be shown, with an icon and a reason.
@interface SPKMediaUnavailableView : UIView

- (void)setTitle:(NSString *)title message:(nullable NSString *)message;

@end

NS_ASSUME_NONNULL_END
