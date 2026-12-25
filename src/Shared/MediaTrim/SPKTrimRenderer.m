#import "SPKTrimRenderer.h"
#import "../MediaDownload/SPKMediaFFmpeg.h"

#import <ImageIO/ImageIO.h>
#import <UIKit/UIKit.h>

static NSError *SPKTrimRendererError(NSString *description) {
    return [NSError errorWithDomain:@"Sparkle.TrimRenderer"
                               code:1
                           userInfo:@{NSLocalizedDescriptionKey : description ?: @"Could not make the file"}];
}

// The size, the right way up.
static CGSize SPKTrimOrientedSize(AVAsset *asset) {
    AVAssetTrack *track = [asset tracksWithMediaType:AVMediaTypeVideo].firstObject;
    if (!track)
        return CGSizeZero;
    CGSize rendered = CGSizeApplyAffineTransform(track.naturalSize, track.preferredTransform);
    return CGSizeMake(fabs(rendered.width), fabs(rendered.height));
}

// The crop, for iOS: right way up, turned, flipped, then moved.
static AVVideoComposition *SPKTrimCropComposition(AVAsset *asset, SPKTrimCrop *crop) {
    AVAssetTrack *track = [asset tracksWithMediaType:AVMediaTypeVideo].firstObject;
    if (!track)
        return nil;
    CGSize oriented = SPKTrimOrientedSize(asset);
    if (oriented.width <= 0.0 || oriented.height <= 0.0)
        return nil;
    CGRect pixels = [crop pixelRectForOrientedSize:oriented];
    if (pixels.size.width <= 0.0 || pixels.size.height <= 0.0)
        return nil;

    // 1. The right way up.
    CGAffineTransform t = track.preferredTransform;

    // 2. Turned. Each turn moves the picture, so it is moved back.
    CGSize size = oriented;
    for (NSInteger i = 0; i < crop.rotationQuarters; i++) {
        t = CGAffineTransformConcat(t, CGAffineTransformMakeRotation((CGFloat)M_PI_2));
        t = CGAffineTransformConcat(t, CGAffineTransformMakeTranslation(size.height, 0.0));
        size = CGSizeMake(size.height, size.width);
    }

    // 3. Flipped.
    if (crop.mirrored) {
        t = CGAffineTransformConcat(t, CGAffineTransformMakeScale(-1.0, 1.0));
        t = CGAffineTransformConcat(t, CGAffineTransformMakeTranslation(size.width, 0.0));
    }

    // 4. The corner of the crop goes to the corner of the picture.
    t = CGAffineTransformConcat(t, CGAffineTransformMakeTranslation(-pixels.origin.x, -pixels.origin.y));

    AVMutableVideoCompositionLayerInstruction *layer =
        [AVMutableVideoCompositionLayerInstruction videoCompositionLayerInstructionWithAssetTrack:track];
    [layer setTransform:t atTime:kCMTimeZero];

    AVMutableVideoCompositionInstruction *instruction = [AVMutableVideoCompositionInstruction videoCompositionInstruction];
    instruction.timeRange = CMTimeRangeMake(kCMTimeZero, asset.duration);
    instruction.layerInstructions = @[ layer ];

    AVMutableVideoComposition *composition = [AVMutableVideoComposition videoComposition];
    composition.renderSize = pixels.size;
    CMTime frameDuration = track.minFrameDuration;
    if (!CMTIME_IS_VALID(frameDuration) || CMTIME_COMPARE_INLINE(frameDuration, ==, kCMTimeZero)) {
        frameDuration = CMTimeMake(1, 30);
    }
    composition.frameDuration = frameDuration;
    composition.instructions = @[ instruction ];
    return composition;
}

@interface SPKTrimRenderer ()
+ (void)generateFrameForAsset:(AVAsset *)asset
                    atSeconds:(NSTimeInterval)seconds
                     basename:(NSString *)basename
               allowTolerance:(BOOL)allowTolerance
                   completion:(SPKTrimRenderCompletionBlock)completion;
@end

// In HEIC, much smaller, or in JPEG.
static NSURL *SPKTrimWriteCGImage(CGImageRef image, NSString *basename) {
    if (!image)
        return nil;
    NSString *tmp = NSTemporaryDirectory();

    NSURL *heicURL = [NSURL fileURLWithPath:[tmp stringByAppendingPathComponent:[basename stringByAppendingPathExtension:@"heic"]]];
    CGImageDestinationRef dest = CGImageDestinationCreateWithURL((__bridge CFURLRef)heicURL, (CFStringRef) @"public.heic", 1, NULL);
    if (dest) {
        NSDictionary *props = @{(__bridge id)kCGImageDestinationLossyCompressionQuality : @0.9};
        CGImageDestinationAddImage(dest, image, (__bridge CFDictionaryRef)props);
        BOOL ok = CGImageDestinationFinalize(dest);
        CFRelease(dest);
        if (ok)
            return heicURL;
    }

    NSURL *jpgURL = [NSURL fileURLWithPath:[tmp stringByAppendingPathComponent:[basename stringByAppendingPathExtension:@"jpg"]]];
    NSData *data = UIImageJPEGRepresentation([UIImage imageWithCGImage:image], 0.85);
    if (data && [data writeToURL:jpgURL atomically:YES])
        return jpgURL;
    return nil;
}

@implementation SPKTrimRenderer

#pragma mark - Trim

+ (void)renderTrimForSourceURL:(NSURL *)sourceURL
                         asset:(AVAsset *)asset
                  startSeconds:(NSTimeInterval)startSeconds
               durationSeconds:(NSTimeInterval)durationSeconds
                          crop:(SPKTrimCrop *)crop
                      basename:(NSString *)basename
                      progress:(SPKTrimRenderProgressBlock)progress
                    completion:(SPKTrimRenderCompletionBlock)completion
                     cancelOut:(void (^)(dispatch_block_t))cancelOut {
    if (crop.isIdentity)
        crop = nil;
    CGSize oriented = SPKTrimOrientedSize(asset ?: [AVURLAsset URLAssetWithURL:sourceURL options:nil]);
    NSString *cropFilter = [crop ffmpegFilterForOrientedSize:oriented];
    CGRect cropPixels = crop ? [crop pixelRectForOrientedSize:oriented] : CGRectZero;

    if ([SPKMediaFFmpeg isAvailable]) {
        [SPKMediaFFmpeg trimVideoFileURL:sourceURL
            startSeconds:startSeconds
            durationSeconds:durationSeconds
            cropFilter:cropFilter
            croppedSize:cropPixels.size
            preferredBasename:basename
            progress:^(double p, NSString *stage) {
                if (progress)
                    progress(p);
            }
            completion:^(NSURL *outputURL, NSError *error) {
                // Back to the main thread.
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (completion)
                        completion(outputURL, error);
                });
            }
            cancelOut:cancelOut];
        return;
    }
    [self exportTrimWithAVFoundationForSourceURL:sourceURL
                                           asset:asset
                                    startSeconds:startSeconds
                                 durationSeconds:durationSeconds
                                            crop:crop
                                        basename:basename
                                      completion:completion];
}

// With iOS, when FFmpeg is not there.
+ (void)exportTrimWithAVFoundationForSourceURL:(NSURL *)sourceURL
                                         asset:(AVAsset *)asset
                                  startSeconds:(NSTimeInterval)startSeconds
                               durationSeconds:(NSTimeInterval)durationSeconds
                                          crop:(SPKTrimCrop *)crop
                                      basename:(NSString *)basename
                                    completion:(SPKTrimRenderCompletionBlock)completion {
    AVAsset *workingAsset = asset ?: [AVURLAsset URLAssetWithURL:sourceURL options:nil];
    AVAssetExportSession *export = [[AVAssetExportSession alloc] initWithAsset:workingAsset
                                                                    presetName:AVAssetExportPresetHighestQuality];
    if (!export) {
        if (completion)
            completion(nil, SPKTrimRendererError(@"Trimming is not available for this video."));
        return;
    }

    NSURL *output = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:[basename stringByAppendingPathExtension:@"mp4"]]];
    [[NSFileManager defaultManager] removeItemAtURL:output error:nil];

    CMTime start = CMTimeMakeWithSeconds(startSeconds, 600);
    CMTime duration = CMTimeMakeWithSeconds(durationSeconds, 600);
    export.outputURL = output;
    export.outputFileType = AVFileTypeMPEG4;
    export.shouldOptimizeForNetworkUse = YES;
    export.timeRange = CMTimeRangeMake(start, duration);
    if (crop && !crop.isIdentity) {
        AVVideoComposition *composition = SPKTrimCropComposition(workingAsset, crop);
        if (composition)
            export.videoComposition = composition;
    }

    [export exportAsynchronouslyWithCompletionHandler:^{
        dispatch_async(dispatch_get_main_queue(), ^{
            if (export.status == AVAssetExportSessionStatusCompleted) {
                if (completion)
                    completion(output, nil);
            } else {
                NSString *desc = export.error.localizedDescription ?: @"The trim could not be completed.";
                if (completion)
                    completion(nil, SPKTrimRendererError(desc));
            }
        });
    }];
}

#pragma mark - Trim + merge (DASH)

+ (void)renderTrimMergeForVideoURL:(NSURL *)videoURL
                          audioURL:(NSURL *)audioURL
                      startSeconds:(NSTimeInterval)startSeconds
                   durationSeconds:(NSTimeInterval)durationSeconds
                              crop:(SPKTrimCrop *)crop
                             width:(NSInteger)width
                            height:(NSInteger)height
                          basename:(NSString *)basename
                          progress:(SPKTrimRenderProgressBlock)progress
                        completion:(SPKTrimRenderCompletionBlock)completion
                         cancelOut:(void (^)(dispatch_block_t))cancelOut {
    if (![SPKMediaFFmpeg isAvailable]) {
        if (completion)
            completion(nil, SPKTrimRendererError(@"FFmpeg is required to merge this quality."));
        return;
    }
    NSString *cropFilter = nil;
    if (crop && !crop.isIdentity) {
        CGSize oriented = (width > 0 && height > 0)
                              ? CGSizeMake(width, height)
                              : SPKTrimOrientedSize([AVURLAsset URLAssetWithURL:videoURL options:nil]);
        cropFilter = [crop ffmpegFilterForOrientedSize:oriented];
        CGRect pixels = [crop pixelRectForOrientedSize:oriented];
        width = (NSInteger)lround(pixels.size.width);
        height = (NSInteger)lround(pixels.size.height);
    }
    [SPKMediaFFmpeg trimMergeVideoURL:videoURL
        audioURL:audioURL
        startSeconds:startSeconds
        durationSeconds:durationSeconds
        cropFilter:cropFilter
        preferredBasename:basename
        width:width
        height:height
        progress:^(double p, NSString *stage) {
            if (progress)
                progress(p);
        }
        completion:^(NSURL *outputURL, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion)
                    completion(outputURL, error);
            });
        }
        cancelOut:cancelOut];
}

#pragma mark - Audio

+ (void)renderTrimAudioForSourceURL:(NSURL *)sourceURL
                              asset:(AVAsset *)asset
                       startSeconds:(NSTimeInterval)startSeconds
                    durationSeconds:(NSTimeInterval)durationSeconds
                           basename:(NSString *)basename
                         completion:(SPKTrimRenderCompletionBlock)completion {
    AVAsset *workingAsset = asset ?: [AVURLAsset URLAssetWithURL:sourceURL options:nil];
    AVAssetExportSession *export = [[AVAssetExportSession alloc] initWithAsset:workingAsset
                                                                    presetName:AVAssetExportPresetAppleM4A];
    if (!export) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion)
                completion(nil, SPKTrimRendererError(@"Trimming is not available for this audio."));
        });
        return;
    }

    NSURL *output = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:[basename stringByAppendingPathExtension:@"m4a"]]];
    [[NSFileManager defaultManager] removeItemAtURL:output error:nil];

    CMTime start = CMTimeMakeWithSeconds(startSeconds, 600);
    CMTime duration = CMTimeMakeWithSeconds(durationSeconds, 600);
    export.outputURL = output;
    export.outputFileType = AVFileTypeAppleM4A;
    export.timeRange = CMTimeRangeMake(start, duration);

    [export exportAsynchronouslyWithCompletionHandler:^{
        dispatch_async(dispatch_get_main_queue(), ^{
            if (export.status == AVAssetExportSessionStatusCompleted) {
                if (completion)
                    completion(output, nil);
            } else {
                NSString *desc = export.error.localizedDescription ?: @"The audio trim could not be completed.";
                if (completion)
                    completion(nil, SPKTrimRendererError(desc));
            }
        });
    }];
}

#pragma mark - Frame

+ (void)renderFrameForAsset:(AVAsset *)asset
                  atSeconds:(NSTimeInterval)seconds
                   basename:(NSString *)basename
                 completion:(SPKTrimRenderCompletionBlock)completion {
    // Reads the duration first, or the image could be asked after the end.
    [asset loadValuesAsynchronouslyForKeys:@[ @"tracks", @"duration" ]
                         completionHandler:^{
                             NSTimeInterval clamped = seconds;
                             NSError *durationError = nil;
                             if ([asset statusOfValueForKey:@"duration" error:&durationError] == AVKeyValueStatusLoaded) {
                                 NSTimeInterval duration = CMTimeGetSeconds(asset.duration);
                                 if (duration > 0 && clamped > duration - 0.05) {
                                     clamped = MAX(0.0, duration - 0.05);
                                 }
                             }
                             if (clamped < 0)
                                 clamped = 0;
                             [self generateFrameForAsset:asset
                                               atSeconds:clamped
                                                basename:basename
                                          allowTolerance:NO
                                              completion:completion];
                         }];
}

+ (void)renderFrameForVideoURL:(NSURL *)videoURL
                     atSeconds:(NSTimeInterval)seconds
                      basename:(NSString *)basename
                    completion:(SPKTrimRenderCompletionBlock)completion {
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:videoURL options:nil];
    [self renderFrameForAsset:asset
                    atSeconds:seconds
                     basename:basename
                   completion:^(NSURL *output, NSError *error) {
                       if (output || !videoURL.isFileURL || ![SPKMediaFFmpeg isAvailable]) {
                           if (completion)
                               completion(output, error);
                           return;
                       }
                       [SPKMediaFFmpeg extractFrameFromVideoFileURL:videoURL
                                                          atSeconds:seconds
                                                  preferredBasename:basename
                                                         completion:^(NSURL *pngURL, NSError *ffmpegError) {
                                                             // In the same format as the others.
                                                             NSURL *frameURL = nil;
                                                             CGImageSourceRef source = pngURL ? CGImageSourceCreateWithURL((__bridge CFURLRef)pngURL, NULL) : NULL;
                                                             if (source) {
                                                                 CGImageRef image = CGImageSourceCreateImageAtIndex(source, 0, NULL);
                                                                 frameURL = SPKTrimWriteCGImage(image, basename);
                                                                 if (image)
                                                                     CGImageRelease(image);
                                                                 CFRelease(source);
                                                             }
                                                             if (pngURL)
                                                                 [[NSFileManager defaultManager] removeItemAtURL:pngURL error:nil];
                                                             dispatch_async(dispatch_get_main_queue(), ^{
                                                                 if (completion)
                                                                     completion(frameURL, frameURL ? nil : (ffmpegError ?: error));
                                                             });
                                                         }];
                   }];
}

// Exactly here, then a little around if that fails.
+ (void)generateFrameForAsset:(AVAsset *)asset
                    atSeconds:(NSTimeInterval)seconds
                     basename:(NSString *)basename
               allowTolerance:(BOOL)allowTolerance
                   completion:(SPKTrimRenderCompletionBlock)completion {
    AVAssetImageGenerator *generator = [[AVAssetImageGenerator alloc] initWithAsset:asset];
    generator.appliesPreferredTrackTransform = YES;
    CMTime tolerance = allowTolerance ? CMTimeMakeWithSeconds(0.5, 600) : kCMTimeZero;
    generator.requestedTimeToleranceBefore = tolerance;
    generator.requestedTimeToleranceAfter = tolerance;

    CMTime cm = CMTimeMakeWithSeconds(seconds, 600);
    [generator generateCGImagesAsynchronouslyForTimes:@[ [NSValue valueWithCMTime:cm] ]
                                    completionHandler:^(CMTime requestedTime, CGImageRef _Nullable image,
                                                        CMTime actualTime, AVAssetImageGeneratorResult result,
                                                        NSError *_Nullable error) {
                                        NSURL *output = (result == AVAssetImageGeneratorSucceeded) ? SPKTrimWriteCGImage(image, basename) : nil;
                                        if (!output && result != AVAssetImageGeneratorCancelled && !allowTolerance) {
                                            // A little around.
                                            [self generateFrameForAsset:asset
                                                              atSeconds:seconds
                                                               basename:basename
                                                         allowTolerance:YES
                                                             completion:completion];
                                            return;
                                        }
                                        dispatch_async(dispatch_get_main_queue(), ^{
                                            if (output) {
                                                if (completion)
                                                    completion(output, nil);
                                            } else {
                                                if (completion)
                                                    completion(nil, SPKTrimRendererError(@"Could not extract the selected frame."));
                                            }
                                        });
                                    }];
}

@end
