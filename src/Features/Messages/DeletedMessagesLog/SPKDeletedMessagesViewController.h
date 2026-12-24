#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SPKDeletedMessagesViewController : UIViewController

// Opens the list.
+ (void)presentFromViewController:(nullable UIViewController *)presenter;

// Opens the list, then the messages of one chat, or only the list when there are none.
// `senderName` is used as a label.
+ (void)presentForThreadId:(nullable NSString *)threadId
                  senderPK:(nullable NSString *)senderPK
                senderName:(nullable NSString *)senderName
        fromViewController:(nullable UIViewController *)presenter;

@end

NS_ASSUME_NONNULL_END
