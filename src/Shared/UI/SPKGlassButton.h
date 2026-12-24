#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// A large button, in glass since iOS 26 and in one color before.
@interface SPKGlassButton : UIButton

- (void)setText:(NSString *)text;
- (void)setTextAnimated:(NSString *)text;

@end

NS_ASSUME_NONNULL_END
