#import <AVFoundation/AVFoundation.h>
#import <Accelerate/Accelerate.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <objc/runtime.h>
#import <substrate.h>

#import "../../AssetUtils.h"
#import "../../Shared/ActionButton/ActionButtonCore.h"
#import "../../Settings/Topics/SPKInstantsSettingsProvider.h"
#import "../../Shared/Gallery/SPKGalleryFile.h"
#import "../../Shared/Gallery/SPKGalleryPickerViewController.h"
#import "../../Shared/Instants/SPKInstantsVideoConfirmation.h"
#import "../../Shared/Instants/SPKInstantsSavedUsersViewController.h"
#import "../../Shared/Instants/SPKInstantsVideoStreamer.h"
#import "../../Shared/MediaTrim/SPKTrimConfiguration.h"
#import "../../Shared/MediaTrim/SPKTrimEditorViewController.h"
#import "../../Shared/MediaTrim/SPKTrimResult.h"
#import "../../Shared/MediaTrim/SPKTrimSaveCoordinator.h"
#import "../../Shared/PhotoEdit/SPKPhotoEditorViewController.h"
#import "../../Shared/UI/SPKChrome.h"
#import "../../Shared/UI/SPKNotificationCenter.h"
#import "../../Utils.h"
#import "InstantsModeViews.h"

// The PrimeGram button of the Instants camera. Its menu sends a photo or a video from Photos,
// the Gallery or Files, shows what was saved, and opens the settings.
static NSString *const kSPKInstantsCameraButtonPref = @"instants_camera_btn";

static BOOL SPKInstantsCameraButtonEnabled(void) {
    return [SPKUtils getBoolPref:kSPKInstantsCameraButtonPref];
}

static UIImage *sSPKInstantsPendingImage = nil;
static CVPixelBufferRef sSPKInstantsCachedPixelBuffer = NULL;
static __weak UIImage *sSPKInstantsCachedImage = nil;
static int32_t sSPKInstantsCachedWidth = 0;
static int32_t sSPKInstantsCachedHeight = 0;
static OSType sSPKInstantsCachedFormat = 0;

static const void *kSPKInstantsGalleryButtonKey = &kSPKInstantsGalleryButtonKey;
static const void *kSPKInstantsGalleryFrameKey = &kSPKInstantsGalleryFrameKey;
static const void *kSPKInstantsGalleryIconKey = &kSPKInstantsGalleryIconKey;
static const void *kSPKInstantsVideoInjectorKey = &kSPKInstantsVideoInjectorKey;
static NSInteger const kSPKInstantsGalleryButtonTag = 921401;
static __weak UIView *sSPKInstantsVisibleCreationView = nil;

static void SPKInstantsPinEdges(UIView *view, UIView *host) {
    if (!view || !host)
        return;
    view.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [view.leadingAnchor constraintEqualToAnchor:host.leadingAnchor],
        [view.trailingAnchor constraintEqualToAnchor:host.trailingAnchor],
        [view.topAnchor constraintEqualToAnchor:host.topAnchor],
        [view.bottomAnchor constraintEqualToAnchor:host.bottomAnchor]
    ]];
}

static void SPKInstantsClearFrameCache(void) {
    if (sSPKInstantsCachedPixelBuffer) {
        CVPixelBufferRelease(sSPKInstantsCachedPixelBuffer);
        sSPKInstantsCachedPixelBuffer = NULL;
    }
    sSPKInstantsCachedImage = nil;
    sSPKInstantsCachedWidth = 0;
    sSPKInstantsCachedHeight = 0;
    sSPKInstantsCachedFormat = 0;
}

static UIImage *SPKInstantsNormalizedImage(UIImage *image) {
    if (!image || image.imageOrientation == UIImageOrientationUp)
        return image;
    UIGraphicsBeginImageContextWithOptions(image.size, YES, image.scale);
    [image drawInRect:(CGRect){CGPointZero, image.size}];
    UIImage *normalized = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return normalized ?: image;
}

static void SPKInstantsSetPendingImage(UIImage *image) {
    sSPKInstantsPendingImage = SPKInstantsNormalizedImage(image);
    SPKInstantsClearFrameCache();
    UIImage *capturedImage = sSPKInstantsPendingImage;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(30.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (sSPKInstantsPendingImage == capturedImage) {
            sSPKInstantsPendingImage = nil;
            SPKInstantsClearFrameCache();
        }
    });
}

static UIViewController *SPKInstantsTopPresenter(void) {
    UIViewController *presenter = topMostController();
    while (presenter.presentedViewController) {
        presenter = presenter.presentedViewController;
    }
    return presenter;
}

static UIWindow *SPKInstantsWindowForView(UIView *view) {
    if (view.window)
        return view.window;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class])
            continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window.isKeyWindow)
                return window;
        }
    }
    return nil;
}

static void SPKInstantsWalkViews(UIView *root, void (^visitor)(UIView *view, BOOL *stop)) {
    if (!root || !visitor)
        return;
    BOOL stop = NO;
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:root];
    for (NSUInteger idx = 0; idx < queue.count && !stop; idx++) {
        UIView *view = queue[idx];
        visitor(view, &stop);
        if (stop)
            break;
        [queue addObjectsFromArray:view.subviews];
    }
}

static BOOL SPKInstantsViewIsVisible(UIView *view) {
    return SPKInstantsModeViewIsVisible(view);
}

static BOOL SPKInstantsHeaderHasVisibleCreationView(UIView *header) {
    return SPKInstantsWindowShowsCreationView(SPKInstantsWindowForView(header));
}

static BOOL SPKInstantsHeaderHasVisibleSnapView(UIView *header) {
    return SPKInstantsWindowShowsSnapView(SPKInstantsWindowForView(header));
}

static UIView *SPKInstantsHeaderOwnedView(UIView *header, NSString *key) {
    if (!header || key.length == 0)
        return nil;
    id view = nil;
    @try {
        view = SPKKVCObject(header, key);
    } @catch (__unused NSException *exception) {
    }
    if (![view isKindOfClass:UIView.class]) {
        Ivar ivar = class_getInstanceVariable(header.class, key.UTF8String);
        if (ivar) {
            @try {
                view = object_getIvar(header, ivar);
            } @catch (__unused NSException *exception) {
            }
        }
    }
    return [view isKindOfClass:UIView.class] ? (UIView *)view : nil;
}

static UIView *SPKInstantsHeaderArchiveButton(UIView *header) {
    UIView *archiveButton = SPKInstantsHeaderOwnedView(header, @"archiveButton");
    if (archiveButton && archiveButton.superview == header && !archiveButton.hidden && archiveButton.alpha >= 0.01) {
        return archiveButton;
    }
    return nil;
}

static BOOL SPKInstantsCreationViewIsPostCapture(UIView *creationView) {
    if (!creationView)
        return NO;
    __block BOOL foundUndo = NO;
    SPKInstantsWalkViews(creationView, ^(UIView *view, BOOL *stop) {
        if (!SPKInstantsViewIsVisible(view))
            return;

        // The action and the icon, since the text changes with the language.
        if ([view isKindOfClass:UIControl.class] &&
            [SPKUtils control:(UIControl *)view
                hasTapActionContaining:@"undo"]) {
            foundUndo = YES;
            *stop = YES;
            return;
        }
        if ([view isKindOfClass:UIButton.class]) {
            NSString *iconName = [SPKUtils igImageNameForImage:((UIButton *)view).currentImage];
            if ([iconName rangeOfString:@"undo" options:NSCaseInsensitiveSearch].location != NSNotFound) {
                foundUndo = YES;
                *stop = YES;
                return;
            }
        }
    });
    return foundUndo;
}

static void SPKInstantsClearPendingVideo(void);
static void SPKInstantsPresentVideoForPositioning(NSURL *videoURL);

static NSString *const kSPKInstantsImportPrefix = @"SPKInstantImport-";

/// Copies the picked video, because the video tool cannot read it where Photos leaves it. The
/// previous copy is deleted.
static NSURL *SPKInstantsImportPickedVideo(NSURL *sourceURL) {
    if (!sourceURL)
        return nil;
    NSFileManager *manager = [NSFileManager defaultManager];
    NSString *temporaryPath = NSTemporaryDirectory();
    for (NSString *name in [manager contentsOfDirectoryAtPath:temporaryPath error:nil] ?: @[]) {
        if ([name hasPrefix:kSPKInstantsImportPrefix]) {
            [manager removeItemAtPath:[temporaryPath stringByAppendingPathComponent:name] error:nil];
        }
    }

    NSString *extension = sourceURL.pathExtension.length > 0 ? sourceURL.pathExtension : @"mov";
    NSString *fileName = [NSString stringWithFormat:@"%@%@.%@", kSPKInstantsImportPrefix,
                                                    NSUUID.UUID.UUIDString, extension];
    NSURL *destination = [NSURL fileURLWithPath:[temporaryPath stringByAppendingPathComponent:fileName]];

    BOOL scoped = [sourceURL startAccessingSecurityScopedResource];
    NSError *error = nil;
    BOOL ok = [manager copyItemAtURL:sourceURL toURL:destination error:&error];
    if (scoped) {
        [sourceURL stopAccessingSecurityScopedResource];
    }
    if (!ok) {
        SPKLog(@"Instants", @"Could not import the picked video: %@", error.localizedDescription);
        return nil;
    }
    return destination;
}

/// Copies off the main thread, with a progress banner. After a cancel, the copy is deleted and
/// `completion` is not called.
static void SPKInstantsImportPickedVideoAsync(NSURL *sourceURL, void (^completion)(NSURL *_Nullable)) {
    __block BOOL cancelled = NO;
    __block SPKNotificationPillView *pill = SPKNotifyProgress(kSPKNotificationInstantsUpload, @"Importing video", ^{
        cancelled = YES;
        [pill dismiss];
    });
    [pill setProgressIndeterminate:YES];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSURL *localURL = SPKInstantsImportPickedVideo(sourceURL);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (cancelled) {
                if (localURL)
                    [[NSFileManager defaultManager] removeItemAtURL:localURL error:nil];
                return;
            }
            if (localURL) {
                [pill dismiss];
            } else {
                [pill showErrorWithTitle:@"Could not open video"
                                subtitle:@"The picked file could not be read."
                                    icon:nil];
            }
            completion(localURL);
        });
    });
}

static void SPKInstantsClearPendingImage(void) {
    sSPKInstantsPendingImage = nil;
    SPKInstantsClearFrameCache();
    SPKInstantsClearPendingVideo();
}

static void SPKInstantsPresentImageForPositioning(UIImage *image) {
    if (!image)
        return;
    [SPKPhotoEditorViewController presentWithSourceImage:SPKInstantsNormalizedImage(image)
                                           configuration:[SPKPhotoEditorConfiguration lockedSquareConfiguration]
                                                    from:SPKInstantsTopPresenter()
                                              completion:^(UIImage *croppedImage) {
                                                  SPKInstantsSetPendingImage(croppedImage);
                                              }];
}

static CVPixelBufferRef SPKInstantsRenderImageToPixelBuffer(UIImage *image,
                                                            int32_t width,
                                                            int32_t height,
                                                            OSType format) CF_RETURNS_RETAINED;
static CVPixelBufferRef SPKInstantsRenderImageToPixelBuffer(UIImage *image,
                                                            int32_t width,
                                                            int32_t height,
                                                            OSType format) {
    if (!image.CGImage || width <= 0 || height <= 0)
        return NULL;
    NSDictionary *attributes = @{
        (NSString *)kCVPixelBufferIOSurfacePropertiesKey : @{},
        (NSString *)kCVPixelBufferMetalCompatibilityKey : @YES,
        (NSString *)kCVPixelBufferOpenGLESCompatibilityKey : @YES
    };

    CVPixelBufferRef pixelBuffer = NULL;
    CVReturn status = CVPixelBufferCreate(kCFAllocatorDefault,
                                          width,
                                          height,
                                          format,
                                          (__bridge CFDictionaryRef)attributes,
                                          &pixelBuffer);
    if (status != kCVReturnSuccess || !pixelBuffer)
        return NULL;

    CGFloat visibleSide = MIN((CGFloat)width, (CGFloat)height);
    CGRect drawRect = CGRectMake(((CGFloat)width - visibleSide) / 2.0,
                                 ((CGFloat)height - visibleSide) / 2.0,
                                 visibleSide,
                                 visibleSide);
    BOOL rendered = NO;

    if (format == kCVPixelFormatType_32BGRA) {
        CVPixelBufferLockBaseAddress(pixelBuffer, 0);
        void *base = CVPixelBufferGetBaseAddress(pixelBuffer);
        size_t bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer);
        CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
        CGContextRef context = CGBitmapContextCreate(base,
                                                     width,
                                                     height,
                                                     8,
                                                     bytesPerRow,
                                                     colorSpace,
                                                     kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little);
        if (context) {
            CGContextSetFillColorWithColor(context, UIColor.blackColor.CGColor);
            CGContextFillRect(context, CGRectMake(0.0, 0.0, width, height));
            CGContextDrawImage(context, drawRect, image.CGImage);
            CGContextRelease(context);
            rendered = YES;
        }
        CGColorSpaceRelease(colorSpace);
        CVPixelBufferUnlockBaseAddress(pixelBuffer, 0);
    } else if (format == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange ||
               format == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange) {
        size_t bgraBytesPerRow = ((width * 4 + 63) / 64) * 64;
        void *bgra = calloc(bgraBytesPerRow * height, 1);
        if (bgra) {
            CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
            CGContextRef context = CGBitmapContextCreate(bgra,
                                                         width,
                                                         height,
                                                         8,
                                                         bgraBytesPerRow,
                                                         colorSpace,
                                                         kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little);
            if (context) {
                CGContextSetFillColorWithColor(context, UIColor.blackColor.CGColor);
                CGContextFillRect(context, CGRectMake(0.0, 0.0, width, height));
                CGContextDrawImage(context, drawRect, image.CGImage);
                CGContextRelease(context);

                if (CVPixelBufferLockBaseAddress(pixelBuffer, 0) == kCVReturnSuccess) {
                    void *yBase = CVPixelBufferGetBaseAddressOfPlane(pixelBuffer, 0);
                    void *cbcrBase = CVPixelBufferGetBaseAddressOfPlane(pixelBuffer, 1);
                    if (yBase && cbcrBase) {
                        vImage_Buffer src = {bgra, (vImagePixelCount)height, (vImagePixelCount)width, bgraBytesPerRow};
                        vImage_Buffer yPlane = {
                            yBase,
                            CVPixelBufferGetHeightOfPlane(pixelBuffer, 0),
                            CVPixelBufferGetWidthOfPlane(pixelBuffer, 0),
                            CVPixelBufferGetBytesPerRowOfPlane(pixelBuffer, 0)};
                        vImage_Buffer cbcrPlane = {
                            cbcrBase,
                            CVPixelBufferGetHeightOfPlane(pixelBuffer, 1),
                            CVPixelBufferGetWidthOfPlane(pixelBuffer, 1),
                            CVPixelBufferGetBytesPerRowOfPlane(pixelBuffer, 1)};
                        BOOL fullRange = (format == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange);
                        vImage_YpCbCrPixelRange range = fullRange
                                                            ? (vImage_YpCbCrPixelRange){0, 128, 255, 255, 255, 1, 255, 0}
                                                            : (vImage_YpCbCrPixelRange){16, 128, 235, 240, 235, 16, 240, 16};
                        vImage_ARGBToYpCbCr conversion;
                        if (vImageConvert_ARGBToYpCbCr_GenerateConversion(kvImage_ARGBToYpCbCrMatrix_ITU_R_601_4,
                                                                          &range,
                                                                          &conversion,
                                                                          kvImageARGB8888,
                                                                          kvImage420Yp8_CbCr8,
                                                                          kvImageNoFlags) == kvImageNoError) {
                            const uint8_t permuteMap[4] = {3, 2, 1, 0};
                            rendered = (vImageConvert_ARGB8888To420Yp8_CbCr8(&src,
                                                                             &yPlane,
                                                                             &cbcrPlane,
                                                                             &conversion,
                                                                             permuteMap,
                                                                             kvImageNoFlags) == kvImageNoError);
                        }
                    }
                    CVPixelBufferUnlockBaseAddress(pixelBuffer, 0);
                }
            }
            CGColorSpaceRelease(colorSpace);
            free(bgra);
        }
    }

    if (!rendered) {
        CVPixelBufferRelease(pixelBuffer);
        return NULL;
    }
    return pixelBuffer;
}

// Puts an image in the format of a camera frame.
static CMSampleBufferRef SPKInstantsSampleBufferForPixelBuffer(CVPixelBufferRef pixelBuffer,
                                                               CMSampleBufferRef templateBuffer) CF_RETURNS_RETAINED;
static CMSampleBufferRef SPKInstantsSampleBufferForPixelBuffer(CVPixelBufferRef pixelBuffer,
                                                               CMSampleBufferRef templateBuffer) {
    if (!pixelBuffer || !templateBuffer)
        return NULL;

    CMVideoFormatDescriptionRef formatDescription = NULL;
    if (CMVideoFormatDescriptionCreateForImageBuffer(kCFAllocatorDefault,
                                                     pixelBuffer,
                                                     &formatDescription) != noErr ||
        !formatDescription) {
        return NULL;
    }

    CMSampleTimingInfo timing = {kCMTimeInvalid, kCMTimeZero, kCMTimeInvalid};
    CMSampleBufferGetSampleTimingInfo(templateBuffer, 0, &timing);

    CMSampleBufferRef output = NULL;
    CMSampleBufferCreateForImageBuffer(kCFAllocatorDefault,
                                       pixelBuffer,
                                       true,
                                       NULL,
                                       NULL,
                                       formatDescription,
                                       &timing,
                                       &output);
    CFRelease(formatDescription);
    return output;
}

static CMSampleBufferRef SPKInstantsSampleBufferForImage(UIImage *image,
                                                         CMSampleBufferRef templateBuffer) CF_RETURNS_RETAINED;
static CMSampleBufferRef SPKInstantsSampleBufferForImage(UIImage *image,
                                                         CMSampleBufferRef templateBuffer) {
    if (!image.CGImage || !templateBuffer)
        return NULL;
    CMFormatDescriptionRef templateFormat = CMSampleBufferGetFormatDescription(templateBuffer);
    if (!templateFormat)
        return NULL;

    CMVideoDimensions dimensions = CMVideoFormatDescriptionGetDimensions(templateFormat);
    OSType format = CMFormatDescriptionGetMediaSubType(templateFormat);
    if (!sSPKInstantsCachedPixelBuffer ||
        sSPKInstantsCachedImage != image ||
        sSPKInstantsCachedWidth != dimensions.width ||
        sSPKInstantsCachedHeight != dimensions.height ||
        sSPKInstantsCachedFormat != format) {
        SPKInstantsClearFrameCache();
        sSPKInstantsCachedPixelBuffer = SPKInstantsRenderImageToPixelBuffer(image, dimensions.width, dimensions.height, format);
        sSPKInstantsCachedImage = image;
        sSPKInstantsCachedWidth = dimensions.width;
        sSPKInstantsCachedHeight = dimensions.height;
        sSPKInstantsCachedFormat = format;
    }
    if (!sSPKInstantsCachedPixelBuffer)
        return NULL;

    CMVideoFormatDescriptionRef formatDescription = NULL;
    if (CMVideoFormatDescriptionCreateForImageBuffer(kCFAllocatorDefault,
                                                     sSPKInstantsCachedPixelBuffer,
                                                     &formatDescription) != noErr ||
        !formatDescription) {
        return NULL;
    }

    CMSampleTimingInfo timing = {kCMTimeInvalid, kCMTimeZero, kCMTimeInvalid};
    CMSampleBufferGetSampleTimingInfo(templateBuffer, 0, &timing);

    CMSampleBufferRef output = NULL;
    CMSampleBufferCreateForImageBuffer(kCFAllocatorDefault,
                                       sSPKInstantsCachedPixelBuffer,
                                       true,
                                       NULL,
                                       NULL,
                                       formatDescription,
                                       &timing,
                                       &output);
    CFRelease(formatDescription);
    return output;
}

@interface SPKInstantsVideoBufferInjector : NSObject <AVCaptureVideoDataOutputSampleBufferDelegate>
@property (nonatomic, strong) id realDelegate;
@end

@implementation SPKInstantsVideoBufferInjector
- (BOOL)respondsToSelector:(SEL)selector {
    return [super respondsToSelector:selector] || [self.realDelegate respondsToSelector:selector];
}

- (id)forwardingTargetForSelector:(SEL)selector {
    return self.realDelegate;
}

- (void)captureOutput:(AVCaptureOutput *)output
    didOutputSampleBuffer:(CMSampleBufferRef)sampleBuffer
           fromConnection:(AVCaptureConnection *)connection {
    id realDelegate = self.realDelegate;
    if (!realDelegate)
        return;

    // The chosen video replaces the camera image. Its frames already have the right size.
    if (SPKInstantsCameraButtonEnabled() && [SPKInstantsVideoStreamer isArmed]) {
        CMFormatDescriptionRef templateFormat = CMSampleBufferGetFormatDescription(sampleBuffer);
        if (templateFormat) {
            CMVideoDimensions dimensions = CMVideoFormatDescriptionGetDimensions(templateFormat);
            CVPixelBufferRef streamed =
                [SPKInstantsVideoStreamer copyPixelBufferForCameraTime:CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
                                                                 width:dimensions.width
                                                                height:dimensions.height
                                                                format:CMFormatDescriptionGetMediaSubType(templateFormat)];
            if (streamed) {
                CMSampleBufferRef replacement = SPKInstantsSampleBufferForPixelBuffer(streamed, sampleBuffer);
                CVPixelBufferRelease(streamed);
                if (replacement) {
                    [(id<AVCaptureVideoDataOutputSampleBufferDelegate>)realDelegate captureOutput:output
                                                                            didOutputSampleBuffer:replacement
                                                                                   fromConnection:connection];
                    CFRelease(replacement);
                    return;
                }
            }
        }
    }

    // The chosen photo replaces the camera image.
    UIImage *pendingImage = SPKInstantsCameraButtonEnabled() ? sSPKInstantsPendingImage : nil;
    if (pendingImage) {
        CMSampleBufferRef replacement = SPKInstantsSampleBufferForImage(pendingImage, sampleBuffer);
        if (replacement) {
            [(id<AVCaptureVideoDataOutputSampleBufferDelegate>)realDelegate captureOutput:output
                                                                    didOutputSampleBuffer:replacement
                                                                           fromConnection:connection];
            CFRelease(replacement);
            return;
        }
    }

    if ([realDelegate respondsToSelector:@selector(captureOutput:didOutputSampleBuffer:fromConnection:)]) {
        [(id<AVCaptureVideoDataOutputSampleBufferDelegate>)realDelegate captureOutput:output
                                                                didOutputSampleBuffer:sampleBuffer
                                                                       fromConnection:connection];
    }
}
@end

@interface SPKInstantsImagePickerDelegate : NSObject <UIImagePickerControllerDelegate, UINavigationControllerDelegate>
@end

@implementation SPKInstantsImagePickerDelegate
+ (instancetype)shared {
    static SPKInstantsImagePickerDelegate *delegate;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        delegate = [[SPKInstantsImagePickerDelegate alloc] init];
    });
    return delegate;
}

- (void)imagePickerController:(UIImagePickerController *)picker didFinishPickingMediaWithInfo:(NSDictionary<UIImagePickerControllerInfoKey, id> *)info {
    UIImage *image = info[UIImagePickerControllerOriginalImage];
    NSURL *pickedURL = info[UIImagePickerControllerMediaURL];
    [picker dismissViewControllerAnimated:YES
                               completion:^{
                                   if (pickedURL) {
                                       SPKInstantsImportPickedVideoAsync(pickedURL, ^(NSURL *localURL) {
                                           if (localURL) {
                                               SPKInstantsPresentVideoForPositioning(localURL);
                                           }
                                       });
                                   } else if (image) {
                                       SPKInstantsPresentImageForPositioning(image);
                                   }
                               }];
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker {
    [picker dismissViewControllerAnimated:YES completion:nil];
}
@end

@interface SPKInstantsDocumentPickerDelegate : NSObject <UIDocumentPickerDelegate>
@end

@implementation SPKInstantsDocumentPickerDelegate
+ (instancetype)shared {
    static SPKInstantsDocumentPickerDelegate *delegate;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        delegate = [[SPKInstantsDocumentPickerDelegate alloc] init];
    });
    return delegate;
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject;
    if (!url)
        return;
    // A video is opened from its file; a photo is read here.
    BOOL scoped = [url startAccessingSecurityScopedResource];
    UIImage *image = nil;
    BOOL isVideo = NO;
    NSString *type = nil;
    if ([url getResourceValue:&type forKey:NSURLTypeIdentifierKey error:nil] && type) {
        isVideo = [[UTType typeWithIdentifier:type] conformsToType:UTTypeMovie];
    }
    if (!isVideo) {
        NSData *data = [NSData dataWithContentsOfURL:url];
        image = data ? [UIImage imageWithData:data] : nil;
    }
    if (scoped)
        [url stopAccessingSecurityScopedResource];
    [controller dismissViewControllerAnimated:YES
                                   completion:^{
                                       if (isVideo) {
                                           SPKInstantsPresentVideoForPositioning(url);
                                       } else if (image) {
                                           SPKInstantsPresentImageForPositioning(image);
                                       }
                                   }];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentAtURL:(NSURL *)url {
    [self documentPicker:controller didPickDocumentsAtURLs:(url ? @[ url ] : @[])];
}
@end

@interface SPKInstantsGalleryButtonTarget : NSObject
+ (instancetype)shared;
- (void)buttonTapped:(UIButton *)sender;
@end

/// A plain button, with the same vibration as the other menus.
@interface SPKInstantsGalleryButton : UIButton
@end

@implementation SPKInstantsGalleryButton
- (void)contextMenuInteraction:(UIContextMenuInteraction *)interaction
    willDisplayMenuForConfiguration:(UIContextMenuConfiguration *)configuration
                           animator:(id<UIContextMenuInteractionAnimating>)animator {
    if ([UIButton instancesRespondToSelector:_cmd]) {
        [super contextMenuInteraction:interaction
      willDisplayMenuForConfiguration:configuration
                             animator:animator];
    }
    if (![SPKUtils getBoolPref:@"general_disable_haptics"]) {
        UISelectionFeedbackGenerator *feedback = [UISelectionFeedbackGenerator new];
        [feedback selectionChanged];
    }
}
@end

/// Instagram records six seconds at most.
static NSTimeInterval const kSPKInstantsMaxVideoSeconds = 6.0;

static NSURL *SPKInstantsPendingVideoURL(void) {
    return [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"SPKInstantVideo.mp4"]];
}

static void SPKInstantsClearPendingVideo(void) {
    [SPKInstantsVideoStreamer stop];
    [[NSFileManager defaultManager] removeItemAtURL:SPKInstantsPendingVideoURL() error:nil];
}

/// The video is cut and cropped to a square first, then shown in place of the camera.
static void SPKInstantsPresentVideoForPositioning(NSURL *videoURL) {
    if (!videoURL)
        return;
    SPKTrimConfiguration *configuration = [SPKTrimConfiguration configurationWithVideoURL:videoURL];
    configuration.title = @"Trim Instant";
    configuration.allowsFrameOnly = NO;
    configuration.allowsAudioOnly = NO;
    configuration.allowsCrop = YES;
    configuration.lockedCropAspectRatio = 1.0;
    configuration.maximumDuration = kSPKInstantsMaxVideoSeconds;

    [SPKTrimEditorViewController presentWithConfiguration:configuration
                                                    from:SPKInstantsTopPresenter()
                                              completion:^(SPKTrimResult *result) {
                                                  if (!result)
                                                      return;
                                                  [SPKTrimSaveCoordinator renderResult:result
                                                      progressTitle:@"Preparing instant..."
                                                       existingPill:nil
                                                              store:^(NSURL *renderedURL, SPKTrimStoreCompletion done) {
                                                                  NSURL *destination = SPKInstantsPendingVideoURL();
                                                                  NSFileManager *manager = [NSFileManager defaultManager];
                                                                  [manager removeItemAtURL:destination error:nil];
                                                                  NSError *error = nil;
                                                                  // The editor deletes its file afterwards, so a
                                                                  // copy is kept.
                                                                  BOOL ok = [manager copyItemAtURL:renderedURL toURL:destination error:&error];
                                                                  if (ok) {
                                                                      [SPKInstantsVideoStreamer startWithVideoURL:destination];
                                                                  } else {
                                                                      SPKLog(@"Instants", @"Could not copy the video: %@", error.localizedDescription);
                                                                  }
                                                                  done(ok, ok ? @"Press and hold to record" : @"Could not prepare video");
                                                              }
                                                       onSuccessTap:nil
                                                         completion:nil];
                                              }];
}

static void SPKInstantsPickFromPhotos(void) {
    UIImagePickerController *picker = [[UIImagePickerController alloc] init];
    picker.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
    picker.mediaTypes = @[ @"public.image", @"public.movie" ];
    // The original file, since the editor does the cutting.
    picker.videoExportPreset = AVAssetExportPresetPassthrough;
    picker.delegate = [SPKInstantsImagePickerDelegate shared];
    picker.modalPresentationStyle = UIModalPresentationFullScreen;
    [SPKInstantsTopPresenter() presentViewController:picker animated:YES completion:nil];
}

static NSSet<NSNumber *> *SPKInstantsUploadableMediaTypes(void) {
    return [NSSet setWithObjects:@(SPKGalleryMediaTypeImage), @(SPKGalleryMediaTypeVideo), nil];
}

static void SPKInstantsPickFromGallery(void) {
    [SPKGalleryPickerViewController presentFromViewController:SPKInstantsTopPresenter()
                                                        title:@"Choose media"
                                            allowedMediaTypes:SPKInstantsUploadableMediaTypes()
                                      allowsMultipleSelection:NO
                                                   completion:^(NSArray<SPKGalleryFile *> *selectedFiles) {
                                                       SPKGalleryFile *file = selectedFiles.firstObject;
                                                       if (!file.filePath)
                                                           return;
                                                       if (file.mediaType == SPKGalleryMediaTypeVideo) {
                                                           SPKInstantsPresentVideoForPositioning([NSURL fileURLWithPath:file.filePath]);
                                                           return;
                                                       }
                                                       UIImage *image = [UIImage imageWithContentsOfFile:file.filePath];
                                                       if (image)
                                                           SPKInstantsPresentImageForPositioning(image);
                                                   }];
}

static void SPKInstantsPickFromFiles(void) {
    UIDocumentPickerViewController *picker =
        [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[ UTTypeImage, UTTypeMovie ] asCopy:YES];
    picker.allowsMultipleSelection = NO;
    picker.delegate = [SPKInstantsDocumentPickerDelegate shared];
    [SPKInstantsTopPresenter() presentViewController:picker animated:YES completion:nil];
}

/// Three groups: send, saved Instants, settings.
static NSArray<UIMenuElement *> *SPKInstantsCameraButtonMenuGroups(void) {
    NSMutableArray<UIAction *> *sourceActions = [NSMutableArray array];
    [sourceActions addObject:[UIAction actionWithTitle:@"Select from Photos"
                                                 image:[SPKAssetUtils menuIconNamed:@"photo_gallery"]
                                            identifier:nil
                                               handler:^(__unused UIAction *action) {
                                                   SPKInstantsPickFromPhotos();
                                               }]];
    if ([SPKGalleryPickerViewController hasSelectableFilesForAllowedMediaTypes:SPKInstantsUploadableMediaTypes()]) {
        [sourceActions addObject:[UIAction actionWithTitle:@"Select from Gallery"
                                                     image:[SPKAssetUtils menuIconNamed:@"sparkle_gallery"]
                                                identifier:nil
                                                   handler:^(__unused UIAction *action) {
                                                       SPKInstantsPickFromGallery();
                                                   }]];
    }
    [sourceActions addObject:[UIAction actionWithTitle:@"Select from Files"
                                                 image:[SPKAssetUtils menuIconNamed:@"folder"]
                                            identifier:nil
                                               handler:^(__unused UIAction *action) {
                                                   SPKInstantsPickFromFiles();
                                               }]];

    UIAction *browseAction = [UIAction actionWithTitle:@"Browse saved"
                                                 image:[SPKAssetUtils menuIconNamed:@"instants"]
                                            identifier:nil
                                               handler:^(__unused UIAction *action) {
                                                   [SPKInstantsSavedUsersViewController presentFromViewController:SPKInstantsTopPresenter()];
                                               }];

    UIAction *settingsAction = [UIAction actionWithTitle:@"Instants settings"
                                                   image:[SPKAssetUtils menuIconNamed:@"settings"]
                                              identifier:nil
                                                 handler:^(__unused UIAction *action) {
                                                     [SPKUtils showSettingsForTopicTitle:@"Instants"];
                                                 }];

    return @[
        [UIMenu menuWithTitle:@"Upload" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:sourceActions],
        [UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:@[ browseAction ]],
        [UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:@[ settingsAction ]],
    ];
}

/// Built each time it opens, since "Select from Gallery" depends on what the Gallery has.
static UIMenu *SPKInstantsCameraButtonMenu(void) {
    UIDeferredMenuElement *deferred =
        [UIDeferredMenuElement elementWithUncachedProvider:^(void (^completion)(NSArray<UIMenuElement *> *)) {
            completion(SPKInstantsCameraButtonMenuGroups());
        }];
    return [UIMenu menuWithTitle:@"" children:@[ deferred ]];
}

@implementation SPKInstantsGalleryButtonTarget
+ (instancetype)shared {
    static SPKInstantsGalleryButtonTarget *target;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        target = [[SPKInstantsGalleryButtonTarget alloc] init];
    });
    return target;
}

- (void)buttonTapped:(UIButton *)sender {
    // For iOS versions where the tap does not open the menu.
    sender.menu = SPKInstantsCameraButtonMenu();
}
@end

static BOOL SPKInstantsGalleryFrameMatches(UIView *view, CGRect frame) {
    if (![view isKindOfClass:UIView.class] || view.hidden || !view.superview)
        return NO;
    return ABS(CGRectGetMinX(view.frame) - CGRectGetMinX(frame)) < 0.5 &&
           ABS(CGRectGetMinY(view.frame) - CGRectGetMinY(frame)) < 0.5 &&
           ABS(CGRectGetWidth(view.frame) - CGRectGetWidth(frame)) < 0.5 &&
           ABS(CGRectGetHeight(view.frame) - CGRectGetHeight(frame)) < 0.5;
}

static UIView *SPKInstantsGalleryFallbackRightAnchor(UIView *header, UIView *host) {
    CGFloat halfWidth = header.bounds.size.width / 2.0;
    UIView *anchor = nil;
    CGFloat minX = CGFLOAT_MAX;

    for (UIView *subview in header.subviews) {
        if (subview == host || subview.hidden || subview.alpha < 0.01)
            continue;
        if (subview.bounds.size.width < 4.0 || subview.bounds.size.height < 4.0)
            continue;
        if (CGRectGetMidX(subview.frame) < halfWidth)
            continue;
        if (CGRectGetMinX(subview.frame) < minX) {
            anchor = subview;
            minX = CGRectGetMinX(subview.frame);
        }
    }
    return anchor;
}

static CGRect SPKInstantsGalleryButtonFrame(UIView *header, UIView *host) {
    CGFloat side = 44.0;
    CGFloat gap = 0.0;
    UIView *anchor = SPKInstantsHeaderArchiveButton(header) ?: SPKInstantsGalleryFallbackRightAnchor(header, host);

    if (anchor) {
        return CGRectMake(CGRectGetMinX(anchor.frame) - side - gap,
                          CGRectGetMidY(anchor.frame) - side / 2.0,
                          side,
                          side);
    }

    return CGRectMake(header.bounds.size.width - side - 12.0,
                      (header.bounds.size.height - side) / 2.0,
                      side,
                      side);
}

static NSString *SPKInstantsGalleryFrameKey(UIView *header, UIView *anchor, CGRect frame) {
    return [NSString stringWithFormat:@"%p|%@|%@",
                                      anchor ?: header,
                                      NSStringFromCGRect(anchor ? anchor.frame : CGRectZero),
                                      NSStringFromCGRect(frame)];
}

static void SPKRemoveInstantsGalleryButton(UIView *header) {
    UIView *host = [header viewWithTag:kSPKInstantsGalleryButtonTag];
    [host removeFromSuperview];
}

static void SPKInstantsInstallGalleryButton(UIView *header) {
    if (!header)
        return;
    UIView *host = [header viewWithTag:kSPKInstantsGalleryButtonTag];
    UIButton *button = [host isKindOfClass:UIView.class] ? objc_getAssociatedObject(host, kSPKInstantsGalleryButtonKey) : nil;
    if (!SPKInstantsCameraButtonEnabled()) {
        SPKRemoveInstantsGalleryButton(header);
        return;
    }

    if (!SPKInstantsHeaderHasVisibleCreationView(header) || SPKInstantsHeaderHasVisibleSnapView(header)) {
        SPKRemoveInstantsGalleryButton(header);
        return;
    }

    if (![button isKindOfClass:SPKInstantsGalleryButton.class]) {
        [host removeFromSuperview];
        host = [[UIView alloc] init];
        host.tag = kSPKInstantsGalleryButtonTag;
        host.translatesAutoresizingMaskIntoConstraints = YES;
        host.clipsToBounds = NO;

        SPKChromeCanvas *canvas = [[SPKChromeCanvas alloc] init];
        canvas.userInteractionEnabled = YES;
        [host addSubview:canvas];
        SPKInstantsPinEdges(canvas, host);

        button = [SPKInstantsGalleryButton buttonWithType:UIButtonTypeSystem];
        button.translatesAutoresizingMaskIntoConstraints = NO;
        // A tap opens the menu.
        button.showsMenuAsPrimaryAction = YES;
        button.menu = SPKInstantsCameraButtonMenu();
        button.adjustsImageWhenHighlighted = YES;
        button.tintColor = [UIColor whiteColor];
        button.accessibilityLabel = @"PrimeGram";
        [button addTarget:[SPKInstantsGalleryButtonTarget shared]
                      action:@selector(buttonTapped:)
            forControlEvents:UIControlEventTouchUpInside];
        [canvas.contentContainer addSubview:button];
        SPKInstantsPinEdges(button, canvas.contentContainer);
        objc_setAssociatedObject(host, kSPKInstantsGalleryButtonKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [header addSubview:host];
    }

    // The icon chosen under "Menu icon". A change applies right away.
    NSString *iconName = SPKActionButtonOpenMenuIconName();
    NSString *appliedIconName = objc_getAssociatedObject(button, kSPKInstantsGalleryIconKey);
    if (![appliedIconName isEqualToString:iconName]) {
        UIImage *image = [SPKAssetUtils instagramIconNamed:iconName
                                                 pointSize:24.0
                                             renderingMode:UIImageRenderingModeAlwaysTemplate];
        [button setImage:image forState:UIControlStateNormal];
        objc_setAssociatedObject(button, kSPKInstantsGalleryIconKey, iconName, OBJC_ASSOCIATION_COPY_NONATOMIC);
    }

    UIView *anchor = SPKInstantsHeaderArchiveButton(header) ?: SPKInstantsGalleryFallbackRightAnchor(header, host);
    CGRect frame = SPKInstantsGalleryButtonFrame(header, host);
    NSString *frameKey = SPKInstantsGalleryFrameKey(header, anchor, frame);
    NSString *previousFrameKey = objc_getAssociatedObject(host, kSPKInstantsGalleryFrameKey);
    if ([previousFrameKey isEqualToString:frameKey] && SPKInstantsGalleryFrameMatches(host, frame)) {
        return;
    }

    if (!SPKInstantsGalleryFrameMatches(host, frame)) {
        host.frame = frame;
    }
    objc_setAssociatedObject(host, kSPKInstantsGalleryFrameKey, frameKey, OBJC_ASSOCIATION_COPY_NONATOMIC);

    host.hidden = NO;
    host.alpha = 1.0;
    [header bringSubviewToFront:host];
}

typedef void (*SPKInstantsCreationViewLayoutIMP)(id, SEL);
typedef void (*SPKInstantsCreationViewMoveIMP)(id, SEL, id);
typedef void (*SPKInstantsHeaderLayoutIMP)(id, SEL);
typedef void (*SPKInstantsSetSampleDelegateIMP)(id, SEL, id, dispatch_queue_t);

static SPKInstantsCreationViewLayoutIMP orig_creationViewLayoutSubviews = NULL;
static SPKInstantsCreationViewMoveIMP orig_creationViewWillMoveToWindow = NULL;
static SPKInstantsHeaderLayoutIMP orig_headerLayoutSubviews = NULL;
static SPKInstantsSetSampleDelegateIMP orig_setSampleBufferDelegate = NULL;

static void replaced_creationViewLayoutSubviews(id self, SEL _cmd) {
    if (orig_creationViewLayoutSubviews)
        orig_creationViewLayoutSubviews(self, _cmd);
    UIView *creationView = (UIView *)self;
    if (SPKInstantsViewIsVisible(creationView)) {
        sSPKInstantsVisibleCreationView = creationView;
        if (sSPKInstantsPendingImage && SPKInstantsCreationViewIsPostCapture(creationView)) {
            SPKInstantsClearPendingImage();
            return;
        }
        UIView *header = SPKInstantsVisibleHeaderInWindow(SPKInstantsWindowForView(creationView));
        if (header)
            SPKInstantsInstallGalleryButton(header);
    }
}

static void replaced_creationViewWillMoveToWindow(id self, SEL _cmd, id window) {
    if (!window && (sSPKInstantsPendingImage || [SPKInstantsVideoStreamer isArmed])) {
        SPKInstantsClearPendingImage();
    }
    if (!window && sSPKInstantsVisibleCreationView == (UIView *)self) {
        sSPKInstantsVisibleCreationView = nil;
    }
    if (orig_creationViewWillMoveToWindow)
        orig_creationViewWillMoveToWindow(self, _cmd, window);
}

static void replaced_headerLayoutSubviews(id self, SEL _cmd) {
    if (orig_headerLayoutSubviews)
        orig_headerLayoutSubviews(self, _cmd);
    SPKInstantsInstallGalleryButton((UIView *)self);
}

static void replaced_setSampleBufferDelegate(id self, SEL _cmd, id delegate, dispatch_queue_t queue) {
    if (delegate && SPKInstantsCameraButtonEnabled() && ![delegate isKindOfClass:SPKInstantsVideoBufferInjector.class]) {
        SPKInstantsVideoBufferInjector *injector = [[SPKInstantsVideoBufferInjector alloc] init];
        injector.realDelegate = delegate;
        objc_setAssociatedObject(self, kSPKInstantsVideoInjectorKey, injector, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (orig_setSampleBufferDelegate)
            orig_setSampleBufferDelegate(self, _cmd, injector, queue);
        return;
    }
    if (orig_setSampleBufferDelegate)
        orig_setSampleBufferDelegate(self, _cmd, delegate, queue);
}

// The chosen video waits on its first image until the recording starts, or its beginning would
// be lost. Several signals tell when it starts; the first one counts.
static void SPKInstantsHandleRecordingStart(void) {
    BOOL armed = [SPKInstantsVideoStreamer isArmed];
    if (SPKInstantsCameraButtonEnabled() && armed) {
        [SPKInstantsVideoStreamer play];
    }
}

static void SPKInstantsHandleRecordingEnd(void) {
    BOOL armed = [SPKInstantsVideoStreamer isArmed];
    if (SPKInstantsCameraButtonEnabled() && armed) {
        [SPKInstantsVideoStreamer pause];
    }
}

static void (*orig_didStartRecording)(id, SEL) = NULL;
static void replaced_didStartRecording(id self, SEL _cmd) {
    SPKInstantsHandleRecordingStart();
    if (orig_didStartRecording)
        orig_didStartRecording(self, _cmd);
}

static void (*orig_didStopRecording)(id, SEL) = NULL;
static void replaced_didStopRecording(id self, SEL _cmd) {
    SPKInstantsHandleRecordingEnd();
    if (orig_didStopRecording)
        orig_didStopRecording(self, _cmd);
}

static void (*orig_startRecordingWithCompletion)(id, SEL, id, BOOL) = NULL;
static void replaced_startRecordingWithCompletion(id self, SEL _cmd, id completion, BOOL echoCancellation) {
    SPKInstantsHandleRecordingStart();
    if (orig_startRecordingWithCompletion)
        orig_startRecordingWithCompletion(self, _cmd, completion, echoCancellation);
}

static void (*orig_stopRecordingWithCompletion)(id, SEL, id, id) = NULL;
static void replaced_stopRecordingWithCompletion(id self, SEL _cmd, id completion, id queue) {
    SPKInstantsHandleRecordingEnd();
    if (orig_stopRecordingWithCompletion)
        orig_stopRecordingWithCompletion(self, _cmd, completion, queue);
}

static void (*orig_cancelRecordingIfAny)(id, SEL) = NULL;
static void replaced_cancelRecordingIfAny(id self, SEL _cmd) {
    SPKInstantsHandleRecordingEnd();
    if (orig_cancelRecordingIfAny)
        orig_cancelRecordingIfAny(self, _cmd);
}

// Holding the shutter button, the closest signal to the start of a recording.
static void (*orig_captureButtonLongPress)(id, SEL, id) = NULL;
static void replaced_captureButtonLongPress(id self, SEL _cmd, id gesture) {
    if ([self isKindOfClass:UIView.class] && [gesture isKindOfClass:UIGestureRecognizer.class]) {
        SPKInstantsVideoConfirmationHandleLongPress((UIView *)self, (UIGestureRecognizer *)gesture);
    }
    UIGestureRecognizerState state = [(UIGestureRecognizer *)gesture state];
    if (state == UIGestureRecognizerStateBegan) {
        SPKInstantsHandleRecordingStart();
    } else if (state == UIGestureRecognizerStateEnded || state == UIGestureRecognizerStateCancelled ||
               state == UIGestureRecognizerStateFailed) {
        SPKInstantsHandleRecordingEnd();
    }
    if (orig_captureButtonLongPress)
        orig_captureButtonLongPress(self, _cmd, gesture);
}

// Some accounts have another shutter button. Its press starts before the recording, so only its
// end is used.
static void (*orig_nativeShutterPress)(id, SEL, id) = NULL;
static void replaced_nativeShutterPress(id self, SEL _cmd, id gesture) {
    if ([gesture isKindOfClass:UIGestureRecognizer.class]) {
        UIGestureRecognizerState state = [(UIGestureRecognizer *)gesture state];
        if (state == UIGestureRecognizerStateEnded || state == UIGestureRecognizerStateCancelled ||
            state == UIGestureRecognizerStateFailed) {
            SPKInstantsHandleRecordingEnd();
        }
    }
    if (orig_nativeShutterPress)
        orig_nativeShutterPress(self, _cmd, gesture);
}

// The first image of a recording, with either button. Does nothing without a chosen video.
static void (*orig_assetWriterStartSession)(id, SEL, CMTime) = NULL;
static void replaced_assetWriterStartSession(id self, SEL _cmd, CMTime startTime) {
    if ([SPKInstantsVideoStreamer isArmed])
        SPKInstantsHandleRecordingStart();
    if (orig_assetWriterStartSession)
        orig_assetWriterStartSession(self, _cmd, startTime);
}

// iOS's own start and end of a recording. Does nothing without a chosen video.
static void (*orig_startRecordingToOutputFileURL)(id, SEL, id, id) = NULL;
static void replaced_startRecordingToOutputFileURL(id self, SEL _cmd, id fileURL, id delegate) {
    SPKInstantsHandleRecordingStart();
    if (orig_startRecordingToOutputFileURL)
        orig_startRecordingToOutputFileURL(self, _cmd, fileURL, delegate);
}

static void (*orig_movieOutputStopRecording)(id, SEL) = NULL;
static void replaced_movieOutputStopRecording(id self, SEL _cmd) {
    SPKInstantsHandleRecordingEnd();
    if (orig_movieOutputStopRecording)
        orig_movieOutputStopRecording(self, _cmd);
}

static void SPKHookInstanceMethod(const char *className, SEL selector, IMP replacement, IMP *original) {
    Class cls = objc_getClass(className);
    Method method = cls ? class_getInstanceMethod(cls, selector) : NULL;
    if (!cls || !method) {
        return;
    }
    MSHookMessageEx(cls, selector, replacement, original);
}

extern "C" void SPKInstallInstantsGalleryUploadHooksIfEnabled(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        SPKInstallInstantsModeViewHooks();
        SPKHookInstanceMethod("_TtC29IGQuickSnapCreationController23IGQuickSnapCreationView",
                              @selector(layoutSubviews),
                              (IMP)replaced_creationViewLayoutSubviews,
                              (IMP *)&orig_creationViewLayoutSubviews);
        SPKHookInstanceMethod("_TtC29IGQuickSnapCreationController23IGQuickSnapCreationView",
                              @selector(willMoveToWindow:),
                              (IMP)replaced_creationViewWillMoveToWindow,
                              (IMP *)&orig_creationViewWillMoveToWindow);
        SPKHookInstanceMethod("_TtC45IGQuickSnapNavigationV3HeaderButtonController39IGQuickSnapNavigationV3HeaderButtonView",
                              @selector(layoutSubviews),
                              (IMP)replaced_headerLayoutSubviews,
                              (IMP *)&orig_headerLayoutSubviews);
        SPKHookInstanceMethod("AVCaptureVideoDataOutput",
                              @selector(setSampleBufferDelegate:queue:),
                              (IMP)replaced_setSampleBufferDelegate,
                              (IMP *)&orig_setSampleBufferDelegate);
        SPKHookInstanceMethod("IGCameraOpticVideoProcessorController",
                              @selector(didStartRecording),
                              (IMP)replaced_didStartRecording,
                              (IMP *)&orig_didStartRecording);
        SPKHookInstanceMethod("IGCameraOpticVideoProcessorController",
                              @selector(didStopRecording),
                              (IMP)replaced_didStopRecording,
                              (IMP *)&orig_didStopRecording);
        SPKHookInstanceMethod("FBCaptureCoordinator",
                              @selector(startRecordingWithCompletion:enableEchoCancellation:),
                              (IMP)replaced_startRecordingWithCompletion,
                              (IMP *)&orig_startRecordingWithCompletion);
        SPKHookInstanceMethod("FBCaptureCoordinator",
                              @selector(stopRecordingWithCompletion:callbackQueue:),
                              (IMP)replaced_stopRecordingWithCompletion,
                              (IMP *)&orig_stopRecordingWithCompletion);
        SPKHookInstanceMethod("FBCaptureCoordinator",
                              @selector(cancelRecordingIfAny),
                              (IMP)replaced_cancelRecordingIfAny,
                              (IMP *)&orig_cancelRecordingIfAny);
        SPKHookInstanceMethod("IGCameraCaptureButton",
                              @selector(_longPress:),
                              (IMP)replaced_captureButtonLongPress,
                              (IMP *)&orig_captureButtonLongPress);
        SPKHookInstanceMethod("_TtC24IGQuickSnapCaptureButton24IGQuickSnapCaptureButton",
                              @selector(handlePressGesture:),
                              (IMP)replaced_nativeShutterPress,
                              (IMP *)&orig_nativeShutterPress);
        SPKHookInstanceMethod("AVAssetWriter",
                              @selector(startSessionAtSourceTime:),
                              (IMP)replaced_assetWriterStartSession,
                              (IMP *)&orig_assetWriterStartSession);
        SPKHookInstanceMethod("AVCaptureMovieFileOutput",
                              @selector(startRecordingToOutputFileURL:recordingDelegate:),
                              (IMP)replaced_startRecordingToOutputFileURL,
                              (IMP *)&orig_startRecordingToOutputFileURL);
        SPKHookInstanceMethod("AVCaptureMovieFileOutput",
                              @selector(stopRecording),
                              (IMP)replaced_movieOutputStopRecording,
                              (IMP *)&orig_movieOutputStopRecording);
        [[NSNotificationCenter defaultCenter] addObserverForName:SPKInstantsVideoSendConfirmedNotification
                                                          object:nil
                                                           queue:NSOperationQueue.mainQueue
                                                      usingBlock:^(__unused NSNotification *note) {
                                                          if ([SPKInstantsVideoStreamer isArmed]) {
                                                              SPKInstantsClearPendingImage();
                                                          }
                                                      }];
    });
}
