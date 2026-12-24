#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// The Instagram setting that hides the lists of followers and following. It is stored by
/// Instagram; this is the last choice made for this account.

FOUNDATION_EXPORT BOOL SPKFollowListsAreHidden(void);

/// `failure` runs when Instagram refuses. The setting has its previous value again by then.
FOUNDATION_EXPORT void SPKFollowListsSetHidden(BOOL hidden, void (^failure)(void));

NS_ASSUME_NONNULL_END
