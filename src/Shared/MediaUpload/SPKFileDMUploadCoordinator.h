#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Sends a file in the open chat. Instagram has this, but shows it only to some accounts.
@interface SPKFileDMUploadCoordinator : NSObject

/// `senderTarget` is what sends the messages of the chat.
+ (BOOL)senderTargetSupportsFileUpload:(nullable id)senderTarget;

+ (void)presentFilePickerForSenderTarget:(id)senderTarget presenter:(UIViewController *)presenter;

@end

NS_ASSUME_NONNULL_END
