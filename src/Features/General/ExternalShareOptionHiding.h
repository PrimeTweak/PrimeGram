#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

#ifdef __cplusplus
extern "C" {
#endif

/// The name Instagram uses for a share sheet choice, such as "meta_ai". It is the same in every
/// language. nil when unknown.
NSString *_Nullable SPKExternalShareOptionLoggingName(NSNumber *option);

/// Hides the matching buttons and moves the next ones into their place. Call after the row was
/// laid out. Returns how many were hidden.
NSUInteger SPKExternalShareOptionsViewCollapseMatching(UIView *view, BOOL (^matches)(NSString *loggingName));

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
