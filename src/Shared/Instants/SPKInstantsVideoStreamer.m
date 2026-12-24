#import "SPKInstantsVideoStreamer.h"

#import "../../Utils.h"

#import <UIKit/UIKit.h>

@implementation SPKInstantsVideoStreamer

// Protected, since the camera and the screen use it at the same time.
static NSLock *sLock = nil;
static NSURL *sVideoURL = nil;
static AVAssetReader *sReader = nil;
static AVAssetReaderOutput *sOutput = nil;

// The image to show now, and the next one.
static CMSampleBufferRef sHeld = NULL;
static CMSampleBufferRef sNext = NULL;

// When the video started.
static CMTime sEpoch;
// The size of the camera, checked each time.
static int32_t sWidth = 0;
static int32_t sHeight = 0;
static OSType sFormat = 0;
// NO shows the first image only.
static BOOL sPlaying = NO;

+ (void)initialize {
    if (self == [SPKInstantsVideoStreamer class]) {
        sLock = [[NSLock alloc] init];
        sEpoch = kCMTimeInvalid;
    }
}

#pragma mark - Reader lifecycle (call with sLock held)

static void SPKInstantsStreamerReleaseBuffers(void) {
    if (sHeld) {
        CFRelease(sHeld);
        sHeld = NULL;
    }
    if (sNext) {
        CFRelease(sNext);
        sNext = NULL;
    }
}

static void SPKInstantsStreamerTeardownReader(void) {
    [sReader cancelReading];
    sReader = nil;
    sOutput = nil;
    SPKInstantsStreamerReleaseBuffers();
    sEpoch = kCMTimeInvalid;
}

/// Places the video like a photo: centered, with black around it.
static AVVideoComposition *SPKInstantsStreamerComposition(AVAsset *asset, AVAssetTrack *track,
                                                          int32_t width, int32_t height) {
    CGSize natural = track.naturalSize;
    CGAffineTransform preferred = track.preferredTransform;
    CGSize rendered = CGSizeApplyAffineTransform(natural, preferred);
    CGSize oriented = CGSizeMake(fabs(rendered.width), fabs(rendered.height));
    if (oriented.width <= 0.0 || oriented.height <= 0.0)
        return nil;

    CGFloat side = MIN((CGFloat)width, (CGFloat)height);
    CGFloat scale = side / MAX(oriented.width, oriented.height);
    CGSize fitted = CGSizeMake(oriented.width * scale, oriented.height * scale);

    // The right way up, then in the center.
    CGAffineTransform transform = preferred;
    transform = CGAffineTransformConcat(transform, CGAffineTransformMakeScale(scale, scale));
    transform = CGAffineTransformConcat(
        transform, CGAffineTransformMakeTranslation(((CGFloat)width - fitted.width) / 2.0,
                                                    ((CGFloat)height - fitted.height) / 2.0));

    AVMutableVideoCompositionLayerInstruction *layer =
        [AVMutableVideoCompositionLayerInstruction videoCompositionLayerInstructionWithAssetTrack:track];
    [layer setTransform:transform atTime:kCMTimeZero];

    AVMutableVideoCompositionInstruction *instruction = [AVMutableVideoCompositionInstruction videoCompositionInstruction];
    instruction.timeRange = CMTimeRangeMake(kCMTimeZero, asset.duration);
    instruction.layerInstructions = @[ layer ];
    instruction.backgroundColor = [UIColor blackColor].CGColor;

    AVMutableVideoComposition *composition = [AVMutableVideoComposition videoComposition];
    composition.renderSize = CGSizeMake(width, height);
    CMTime frameDuration = track.minFrameDuration;
    if (!CMTIME_IS_NUMERIC(frameDuration) || CMTimeCompare(frameDuration, kCMTimeZero) <= 0) {
        frameDuration = CMTimeMake(1, 30);
    }
    composition.frameDuration = frameDuration;
    composition.instructions = @[ instruction ];
    return composition;
}

/// YES when an image is ready.
static BOOL SPKInstantsStreamerEnsureReader(int32_t width, int32_t height, OSType format) {
    if (sReader && sWidth == width && sHeight == height && sFormat == format)
        return YES;
    if (!sVideoURL)
        return NO;

    SPKInstantsStreamerTeardownReader();
    sWidth = width;
    sHeight = height;
    sFormat = format;

    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:sVideoURL options:nil];
    AVAssetTrack *track = [asset tracksWithMediaType:AVMediaTypeVideo].firstObject;
    if (!track) {
        return NO;
    }
    AVVideoComposition *composition = SPKInstantsStreamerComposition(asset, track, width, height);
    if (!composition)
        return NO;

    NSError *error = nil;
    AVAssetReader *reader = [AVAssetReader assetReaderWithAsset:asset error:&error];
    if (!reader) {
        SPKLog(@"Instants", @"Could not read the video: %@", error.localizedDescription);
        return NO;
    }
    // iOS resizes the images, so the camera is not slowed down.
    AVAssetReaderVideoCompositionOutput *output =
        [AVAssetReaderVideoCompositionOutput assetReaderVideoCompositionOutputWithVideoTracks:@[ track ]
                                                                               videoSettings:@{
                                                                                   (id)kCVPixelBufferPixelFormatTypeKey : @(format)
                                                                               }];
    output.videoComposition = composition;
    output.alwaysCopiesSampleData = NO;
    if (![reader canAddOutput:output]) {
        return NO;
    }
    [reader addOutput:output];
    if (![reader startReading]) {
        SPKLog(@"Instants", @"Could not start reading the video: %@", reader.error.localizedDescription);
        return NO;
    }

    sReader = reader;
    sOutput = output;
    sNext = [output copyNextSampleBuffer];
    return sNext != NULL;
}

#pragma mark - Public

+ (void)startWithVideoURL:(NSURL *)videoURL {
    if (!videoURL)
        return;
    [sLock lock];
    sVideoURL = videoURL;
    sPlaying = NO;
    SPKInstantsStreamerTeardownReader();
    [sLock unlock];
}

+ (void)stop {
    [sLock lock];
    sVideoURL = nil;
    sPlaying = NO;
    SPKInstantsStreamerTeardownReader();
    [sLock unlock];
}

+ (BOOL)isArmed {
    [sLock lock];
    BOOL armed = (sVideoURL != nil);
    [sLock unlock];
    return armed;
}

+ (void)play {
    [sLock lock];
    if (sVideoURL && !sPlaying) {
        // Already on the first image: starting over would lose the beginning.
        sEpoch = kCMTimeInvalid;
        sPlaying = YES;
    }
    [sLock unlock];
}

+ (void)pause {
    [sLock lock];
    if (sVideoURL && sPlaying) {
        SPKInstantsStreamerTeardownReader();
        sPlaying = NO;
    }
    [sLock unlock];
}

+ (CVPixelBufferRef)copyPixelBufferForCameraTime:(CMTime)cameraTime
                                           width:(int32_t)width
                                          height:(int32_t)height
                                          format:(OSType)format {
    if (width <= 0 || height <= 0)
        return NULL;

    [sLock lock];
    if (!sVideoURL) {
        [sLock unlock];
        return NULL;
    }
    if (!SPKInstantsStreamerEnsureReader(width, height, format)) {
        [sLock unlock];
        return NULL;
    }
    if (!sPlaying) {
        // Stays on the first image.
        if (!sHeld && sNext) {
            sHeld = sNext;
            sNext = [sOutput copyNextSampleBuffer];
        }
        CVPixelBufferRef first = sHeld ? CMSampleBufferGetImageBuffer(sHeld) : NULL;
        if (first) {
            CVPixelBufferRetain(first);
        }
        [sLock unlock];
        return first;
    }

    if (!CMTIME_IS_NUMERIC(cameraTime)) {
        [sLock unlock];
        return NULL;
    }
    if (!CMTIME_IS_NUMERIC(sEpoch)) {
        sEpoch = cameraTime;
    }

    CMTime target = CMTimeSubtract(cameraTime, sEpoch);
    // One log line per second at most.
    static int64_t sLoggedSecond = -1;
    int64_t second = (int64_t)CMTimeGetSeconds(target);
    if (second != sLoggedSecond) {
        sLoggedSecond = second;
    }
    // Goes to the next image when it is time.
    while (sNext && CMTimeCompare(CMSampleBufferGetPresentationTimeStamp(sNext), target) <= 0) {
        if (sHeld) {
            CFRelease(sHeld);
        }
        sHeld = sNext;
        sNext = [sOutput copyNextSampleBuffer];
    }

    if (!sNext) {
        // At the end, starts again right away.
        SPKInstantsStreamerTeardownReader();
        if (!SPKInstantsStreamerEnsureReader(width, height, format)) {
            [sLock unlock];
            return NULL;
        }
        sEpoch = cameraTime;
        if (sNext) {
            sHeld = sNext;
            sNext = [sOutput copyNextSampleBuffer];
        }
    }
    if (!sHeld) {
        [sLock unlock];
        return NULL;
    }

    CVPixelBufferRef pixelBuffer = CMSampleBufferGetImageBuffer(sHeld);
    if (pixelBuffer) {
        CVPixelBufferRetain(pixelBuffer);
    }
    [sLock unlock];
    return pixelBuffer;
}

@end
