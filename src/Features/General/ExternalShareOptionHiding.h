#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

#ifdef __cplusplus
extern "C" {
#endif

/// The lowercased analytics name Instagram logs for a share sheet destination (e.g.
/// "meta_ai"), stable across languages, unlike the label. Nil without the helper.
NSString *_Nullable SPKExternalShareOptionLoggingName(NSNumber *option);

/// Hides every matching button of an `IGExternalShareOptionsView` and slides the next ones
/// left. Call after the view's own layout pass (which resets frames); returns the count hidden.
NSUInteger SPKExternalShareOptionsViewCollapseMatching(UIView *view, BOOL (^matches)(NSString *loggingName));

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
