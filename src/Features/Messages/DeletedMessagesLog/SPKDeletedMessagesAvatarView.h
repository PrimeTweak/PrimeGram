#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// The round picture of an account, or an icon until it is loaded.
@interface SPKDeletedMessagesAvatarView : UIView

- (void)configureWithPK:(nullable NSString *)pk
              urlString:(nullable NSString *)urlString;

// The picture of a group, or an icon when it has none.
- (void)configureAsGroupWithThreadId:(nullable NSString *)threadId
                            photoURL:(nullable NSString *)photoURL;

- (void)prepareForReuse;

@end

NS_ASSUME_NONNULL_END
