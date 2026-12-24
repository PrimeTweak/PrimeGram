#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, SPKFollowButtonState) {
    SPKFollowButtonStateNotFollowing = 0,
    SPKFollowButtonStateFollowing,
    /// The request waits for an answer.
    SPKFollowButtonStateRequested,
    /// Follows the account, without being followed.
    SPKFollowButtonStateFollowBack,
};

/// Instagram's own Follow button, for the lists of the tweak. It only shows a state: the list
/// does the rest. Never set its title directly.
@interface SPKFollowButton : NSObject

/// The button, or a similar one when Instagram's is missing.
+ (UIControl *)button;

/// Shows a state.
+ (void)applyState:(SPKFollowButtonState)state toButton:(UIControl *)button;

/// Shows that a request is running.
+ (void)setLoading:(BOOL)loading forButton:(UIControl *)button;

/// YES for Instagram's own button.
+ (BOOL)isNativeButton:(UIControl *)button;

/// The state from an answer of Instagram.
+ (SPKFollowButtonState)stateForFriendshipStatus:(nullable NSDictionary *)status;

/// YES when a tap must unfollow, or take back a request.
+ (BOOL)tapUnfollowsFromState:(SPKFollowButtonState)state;

@end

NS_ASSUME_NONNULL_END
