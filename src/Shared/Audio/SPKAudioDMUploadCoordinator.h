#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SPKAudioDMUploadCoordinator : NSObject

+ (BOOL)senderTargetSupportsAudioUpload:(nullable id)senderTarget;
/// Where the sound comes from.
typedef NS_ENUM(NSInteger, SPKAudioDMUploadSource) {
    SPKAudioDMUploadSourcePhotos,
    SPKAudioDMUploadSourceGallery,
    SPKAudioDMUploadSourceFiles,
};

+ (void)presentUploadPickerForSenderTarget:(id)senderTarget
                                 presenter:(UIViewController *)presenter
                                sourceView:(nullable UIView *)sourceView;

/// Opens one source directly, when it is already chosen.
+ (void)presentUploadPickerForSource:(SPKAudioDMUploadSource)source
                        senderTarget:(id)senderTarget
                           presenter:(UIViewController *)presenter
                          sourceView:(nullable UIView *)sourceView;

@end

NS_ASSUME_NONNULL_END
