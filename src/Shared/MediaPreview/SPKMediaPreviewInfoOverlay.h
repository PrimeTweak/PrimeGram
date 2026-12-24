#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// The author and the date, written over a photo. Touches go through it.
@interface SPKMediaPreviewInfoOverlay : UIView

/// Sets both texts. NO when there is nothing to show.
- (BOOL)configureWithTitle:(nullable NSString *)title
                  subtitle:(nullable NSString *)subtitle;

@end

NS_ASSUME_NONNULL_END
