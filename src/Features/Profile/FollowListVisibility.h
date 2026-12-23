#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Instagram's own account setting that closes your followers and following lists to others.
/// It lives on Instagram's side; what is kept here is what was last asked for this account.

FOUNDATION_EXPORT BOOL SPKFollowListsAreHidden(void);

/// `failure` runs on the main thread when Instagram refuses; the previous state is back by then.
FOUNDATION_EXPORT void SPKFollowListsSetHidden(BOOL hidden, void (^failure)(void));

NS_ASSUME_NONNULL_END
