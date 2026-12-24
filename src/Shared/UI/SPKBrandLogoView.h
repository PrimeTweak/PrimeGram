#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// The logo of the tweak, drawn and animated.
@interface SPKBrandLogoView : UIView

@property (nonatomic, strong, readonly) UIView *mainStarContainer;
@property (nonatomic, strong, readonly) UIView *flankingStarsContainer;

/// Starts the animation.
- (void)startAnimating;

/// Stops it.
- (void)stopAnimating;

/// Follows the page of the welcome screen.
- (void)setScrollProgress:(CGFloat)progress;

@end

NS_ASSUME_NONNULL_END
