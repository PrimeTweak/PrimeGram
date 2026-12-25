#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@class SPKTabBarPicture;

@protocol SPKTabBarPictureDelegate <NSObject>
- (void)tabBarPicture:(SPKTabBarPicture *)picture didPickLayout:(NSString *)layout;
- (void)tabBarPicture:(SPKTabBarPicture *)picture didTapTab:(NSString *)identifier;
- (void)tabBarPicture:(SPKTabBarPicture *)picture didMoveTabsTo:(NSArray<NSString *> *)identifiers;
- (void)tabBarPictureDidTapInfo:(SPKTabBarPicture *)picture;
@end

/// The tab bar of Instagram, under its feed, with a control for the three layouts. A tap hides a
/// tab or brings it back, and holding it moves it in the Custom layout.
@interface SPKTabBarPicture : UIView

@property (nonatomic, weak, nullable) id<SPKTabBarPictureDelegate> delegate;
@property (nonatomic, readonly) CGFloat preferredHeight;

/// `launchTab` has a dot under it.
- (void)showTabs:(NSArray<NSString *> *)identifiers hidden:(NSSet<NSString *> *)hidden launchTab:(nullable NSString *)launchTab layout:(NSString *)layout;
/// Shows "**name** outcome" under the bar for a moment.
- (void)showChangeOf:(NSString *)name outcome:(NSString *)outcome;
- (void)shakeTab:(NSString *)identifier;

@end

NS_ASSUME_NONNULL_END
