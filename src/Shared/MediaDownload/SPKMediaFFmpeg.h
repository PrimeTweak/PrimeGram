#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^SPKMediaFFmpegProgressBlock)(double progress, NSString *stage);
typedef void (^SPKMediaFFmpegCompletionBlock)(NSURL *_Nullable outputURL, NSError *_Nullable error);
typedef void (^SPKMediaFFmpegCancelBlockPublisher)(dispatch_block_t cancelBlock);

@interface SPKMediaFFmpeg : NSObject

+ (BOOL)isAvailable;
+ (void)cancelAll;
+ (UIViewController *)logsViewController;

+ (void)mergeVideoFileURL:(NSURL *)videoFileURL
             audioFileURL:(nullable NSURL *)audioFileURL
        preferredBasename:(NSString *)preferredBasename
        estimatedDuration:(NSTimeInterval)estimatedDuration
                    width:(NSInteger)width
                   height:(NSInteger)height
            sourceBitrate:(NSInteger)sourceBitrate
                 progress:(nullable SPKMediaFFmpegProgressBlock)progress
               completion:(SPKMediaFFmpegCompletionBlock)completion
                cancelOut:(nullable SPKMediaFFmpegCancelBlockPublisher)cancelOut;

+ (void)extractAudioFileURL:(NSURL *)audioFileURL
          preferredBasename:(NSString *)preferredBasename
                   progress:(nullable SPKMediaFFmpegProgressBlock)progress
                 completion:(SPKMediaFFmpegCompletionBlock)completion
                  cancelOut:(nullable SPKMediaFFmpegCancelBlockPublisher)cancelOut;

/// Cuts a video to the image, and crops it with `cropFilter`. `croppedSize` is its new size, or
/// zero.
+ (void)trimVideoFileURL:(NSURL *)videoFileURL
            startSeconds:(NSTimeInterval)startSeconds
         durationSeconds:(NSTimeInterval)durationSeconds
              cropFilter:(nullable NSString *)cropFilter
             croppedSize:(CGSize)croppedSize
       preferredBasename:(NSString *)preferredBasename
                progress:(nullable SPKMediaFFmpegProgressBlock)progress
              completion:(SPKMediaFFmpegCompletionBlock)completion
               cancelOut:(nullable SPKMediaFFmpegCancelBlockPublisher)cancelOut;

/// Cuts a video whose sound is separate, and joins both. Only the chosen part is downloaded.
+ (void)trimMergeVideoURL:(NSURL *)videoURL
                 audioURL:(NSURL *)audioURL
             startSeconds:(NSTimeInterval)startSeconds
          durationSeconds:(NSTimeInterval)durationSeconds
               cropFilter:(nullable NSString *)cropFilter
        preferredBasename:(NSString *)preferredBasename
                    width:(NSInteger)width
                   height:(NSInteger)height
                 progress:(nullable SPKMediaFFmpegProgressBlock)progress
               completion:(SPKMediaFFmpegCompletionBlock)completion
                cancelOut:(nullable SPKMediaFFmpegCancelBlockPublisher)cancelOut;

/// Saves one image of a video, even in a format the phone cannot read.
+ (void)extractFrameFromVideoFileURL:(NSURL *)videoFileURL
                           atSeconds:(NSTimeInterval)seconds
                   preferredBasename:(NSString *)preferredBasename
                          completion:(SPKMediaFFmpegCompletionBlock)completion;

@end

NS_ASSUME_NONNULL_END
