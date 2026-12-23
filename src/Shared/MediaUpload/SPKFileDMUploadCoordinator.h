#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Sends a file from the Files app into the current chat, through the file
/// sender Instagram ships but only shows to some accounts.
@interface SPKFileDMUploadCoordinator : NSObject

/// `senderTarget` is the composer's button delegate, as for photos and audio.
+ (BOOL)senderTargetSupportsFileUpload:(nullable id)senderTarget;

+ (void)presentFilePickerForSenderTarget:(id)senderTarget presenter:(UIViewController *)presenter;

@end

NS_ASSUME_NONNULL_END
