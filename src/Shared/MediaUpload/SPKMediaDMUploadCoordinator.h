#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Sends a photo of the Gallery in the open chat.
@interface SPKMediaDMUploadCoordinator : NSObject

+ (BOOL)senderTargetSupportsMediaUpload:(id)senderTarget;

+ (void)presentGalleryUploadPickerForSenderTarget:(id)senderTarget
                                        presenter:(UIViewController *)presenter
                                       sourceView:(nullable UIView *)sourceView;

@end

NS_ASSUME_NONNULL_END
