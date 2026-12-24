#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Sends a chosen video as an Instant: its images replace those of the camera, and Instagram
/// records them itself. A photo is placed the same way.
@interface SPKInstantsVideoStreamer : NSObject

/// Gets a video ready. Its first image shows until the recording starts.
+ (void)startWithVideoURL:(NSURL *)videoURL;

/// Back to the real camera.
+ (void)stop;

+ (BOOL)isArmed;

/// Plays from the start, once.
+ (void)play;

/// Back to the first image.
+ (void)pause;

/// The image to show now, or NULL to keep the one of the camera.
+ (nullable CVPixelBufferRef)copyPixelBufferForCameraTime:(CMTime)cameraTime
                                                    width:(int32_t)width
                                                   height:(int32_t)height
                                                   format:(OSType)format CF_RETURNS_RETAINED;

@end

NS_ASSUME_NONNULL_END
