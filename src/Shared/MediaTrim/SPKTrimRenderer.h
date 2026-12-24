#import <AVFoundation/AVFoundation.h>
#import <Foundation/Foundation.h>

#import "SPKTrimCrop.h"

NS_ASSUME_NONNULL_BEGIN

typedef void (^SPKTrimRenderProgressBlock)(double progress);
typedef void (^SPKTrimRenderCompletionBlock)(NSURL *_Nullable outputURL, NSError *_Nullable error);

/// Makes the file chosen in the editor.
@interface SPKTrimRenderer : NSObject

/// Cuts a video, and crops it. With FFmpeg when it is there, else with iOS.
+ (void)renderTrimForSourceURL:(NSURL *)sourceURL
                         asset:(nullable AVAsset *)asset
                  startSeconds:(NSTimeInterval)startSeconds
               durationSeconds:(NSTimeInterval)durationSeconds
                          crop:(nullable SPKTrimCrop *)crop
                      basename:(NSString *)basename
                      progress:(nullable SPKTrimRenderProgressBlock)progress
                    completion:(SPKTrimRenderCompletionBlock)completion
                     cancelOut:(nullable void (^)(dispatch_block_t cancel))cancelOut;

/// Cuts and joins a separate picture and sound. Answers on the main thread.
+ (void)renderTrimMergeForVideoURL:(NSURL *)videoURL
                          audioURL:(NSURL *)audioURL
                      startSeconds:(NSTimeInterval)startSeconds
                   durationSeconds:(NSTimeInterval)durationSeconds
                              crop:(nullable SPKTrimCrop *)crop
                             width:(NSInteger)width
                            height:(NSInteger)height
                          basename:(NSString *)basename
                          progress:(nullable SPKTrimRenderProgressBlock)progress
                        completion:(SPKTrimRenderCompletionBlock)completion
                         cancelOut:(nullable void (^)(dispatch_block_t cancel))cancelOut;

/// Saves one image.
+ (void)renderFrameForAsset:(AVAsset *)asset
                  atSeconds:(NSTimeInterval)seconds
                   basename:(NSString *)basename
                 completion:(SPKTrimRenderCompletionBlock)completion;

/// Same, with FFmpeg when the phone cannot read the video.
+ (void)renderFrameForVideoURL:(NSURL *)videoURL
                     atSeconds:(NSTimeInterval)seconds
                      basename:(NSString *)basename
                    completion:(SPKTrimRenderCompletionBlock)completion;

/// Cuts a sound, in the format of voice messages. Answers on the main thread.
+ (void)renderTrimAudioForSourceURL:(NSURL *)sourceURL
                              asset:(nullable AVAsset *)asset
                       startSeconds:(NSTimeInterval)startSeconds
                    durationSeconds:(NSTimeInterval)durationSeconds
                           basename:(NSString *)basename
                         completion:(SPKTrimRenderCompletionBlock)completion;

@end

NS_ASSUME_NONNULL_END
