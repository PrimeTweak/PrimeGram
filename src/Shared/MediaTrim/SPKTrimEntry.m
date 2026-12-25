#import "SPKTrimEntry.h"
#import "SPKTrimConfiguration.h"
#import "SPKTrimEditorViewController.h"
#import "SPKTrimResult.h"
#import "SPKTrimSaveCoordinator.h"
#import "SPKTrimSourcePlan.h"

#import "../../Utils.h"
#import "../Downloads/SPKDownloadDestinationWriter.h"
#import "../Gallery/SPKGalleryFile.h"
#import "../Gallery/SPKGallerySaveMetadata.h"
#import "../Gallery/SPKGalleryViewController.h"
#import "../MediaDownload/SPKMediaQualityManager.h"
#import "../UI/SPKNotificationCenter.h"

#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

@interface SPKTrimEntry () <NSURLSessionDownloadDelegate>
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, strong) NSURLSessionDownloadTask *task;
@property (nonatomic, strong) SPKNotificationPillView *prepPill;
@property (nonatomic, weak) UIViewController *presenter;
@property (nonatomic, strong, nullable) SPKGallerySaveMetadata *metadata;
@property (nonatomic, strong, nullable) id mediaObject;
@property (nonatomic, copy, nullable) NSURL *photoURL;
@property (nonatomic, copy, nullable) NSURL *videoURL;
@property (nonatomic, copy, nullable) NSURL *localFileURL;
@property (nonatomic, copy, nullable) NSURL *localSourceURL;
@property (nonatomic, strong) SPKTrimSourcePlan *plan;
@property (nonatomic, strong) NSMutableArray<NSString *> *tempPaths;
@property (nonatomic, assign) BOOL cancelled;
@property (nonatomic, strong, nullable) SPKTrimEntry *selfRetain;

// One download after the other.
@property (nonatomic, strong) NSMutableArray<NSURL *> *pendingURLs;
@property (nonatomic, strong) NSMutableArray<NSURL *> *downloadedURLs;
@property (nonatomic, assign) BOOL ownsPrepPill;
@property (nonatomic, copy, nullable) void (^queueCompletion)(NSArray<NSURL *> *_Nullable localURLs);
@end

@implementation SPKTrimEntry

+ (void)beginTrimAndSaveForMediaObject:(id)mediaObject
                              photoURL:(NSURL *)photoURL
                              videoURL:(NSURL *)videoURL
                              metadata:(SPKGallerySaveMetadata *)metadata
                             presenter:(UIViewController *)presenter {
    [self beginTrimAndSaveForMediaObject:mediaObject
                                photoURL:photoURL
                                videoURL:videoURL
                            localFileURL:nil
                          localSourceURL:nil
                                metadata:metadata
                               presenter:presenter];
}

+ (void)beginTrimAndSaveForMediaObject:(id)mediaObject
                              photoURL:(NSURL *)photoURL
                              videoURL:(NSURL *)videoURL
                          localFileURL:(NSURL *)localFileURL
                        localSourceURL:(NSURL *)localSourceURL
                              metadata:(SPKGallerySaveMetadata *)metadata
                             presenter:(UIViewController *)presenter {
    if (!presenter) {
        return;
    }
    SPKTrimEntry *entry = [[self alloc] init];
    entry.presenter = presenter;
    entry.metadata = metadata;
    entry.mediaObject = mediaObject;
    entry.photoURL = photoURL;
    entry.videoURL = videoURL;
    if (localFileURL.isFileURL && [[NSFileManager defaultManager] fileExistsAtPath:localFileURL.path]) {
        entry.localFileURL = localFileURL;
        entry.localSourceURL = localSourceURL;
    }
    entry.tempPaths = [NSMutableArray array];
    entry.selfRetain = entry; // kept until the end

    NSString *quality = [SPKUtils getStringPref:@"downloads_video_quality"];
    if ([quality isEqualToString:@"always_ask"]) {
        // The usual question about the quality.
        [SPKMediaQualityManager presentTrimQualityPickerForMediaObject:mediaObject
                                                              photoURL:photoURL
                                                              videoURL:videoURL
                                                                  from:presenter
                                                            completion:^(SPKTrimSourcePlan *plan) {
                                                                if (!plan) {
                                                                    [entry finish];
                                                                    return;
                                                                } // closed
                                                                entry.plan = plan;
                                                                [entry startWithPlan];
                                                            }];
        return;
    }

    SPKTrimSourcePlan *plan = [SPKMediaQualityManager trimSourcePlanForMediaObject:mediaObject
                                                                          photoURL:photoURL
                                                                          videoURL:videoURL
                                                                   qualityOverride:nil];
    if (!plan) {
        SPKNotify(kSPKNotificationTrim, @"No video to trim", nil, @"info", SPKNotificationToneInfo);
        [entry finish];
        return;
    }
    entry.plan = plan;
    [entry startWithPlan];
}

#pragma mark - Start

- (void)startWithPlan {
    // The editor uses a small file with sound. Sometimes it is also the final one.
    NSURL *editURL = self.plan.needsHighQualityFetch ? self.plan.editURL : self.plan.finalVideoURL;
    // The file of the phone is used for the editor, and for the result only when it is the
    // same.
    if (self.localFileURL &&
        (self.plan.needsHighQualityFetch || [self.plan.finalVideoURL isEqual:self.localSourceURL])) {
        editURL = self.localFileURL;
    }
    if (editURL.isFileURL) {
        [self presentEditorForLocalURL:editURL];
        return;
    }
    __weak typeof(self) weakSelf = self;
    [self downloadURLs:@[ editURL ]
                 title:@"Preparing video..."
                  pill:nil
            completion:^(NSArray<NSURL *> *locals) {
                if (locals.count > 0) {
                    [weakSelf presentEditorForLocalURL:locals[0]];
                }
            }];
}

#pragma mark - Download queue

// Continues the message `pill`, or shows its own.
- (void)downloadURLs:(NSArray<NSURL *> *)urls
               title:(NSString *)title
                pill:(SPKNotificationPillView *)pill
          completion:(void (^)(NSArray<NSURL *> *_Nullable))completion {
    self.pendingURLs = [urls mutableCopy];
    self.downloadedURLs = [NSMutableArray array];
    self.queueCompletion = completion;

    __weak typeof(self) weakSelf = self;
    void (^onCancel)(void) = ^{
        // Asks before cancelling.
        [SPKTrimSaveCoordinator confirmCancelThen:^{
            __strong typeof(weakSelf) self = weakSelf;
            self.cancelled = YES;
            [self.task cancel];
            [self.prepPill dismiss];
            self.prepPill = nil;
            [self cleanupAndFinish];
        }];
    };
    if (pill) {
        self.prepPill = pill;
        self.ownsPrepPill = NO;
        [pill updateProgressTitle:title subtitle:nil];
        [pill setProgress:0.0f animated:NO];
        pill.onCancel = onCancel;
    } else {
        self.ownsPrepPill = YES;
        self.prepPill = [[SPKNotificationCenter shared] beginUnmanagedProgressWithTitle:title
                                                                               onCancel:onCancel];
    }

    if (!self.session) {
        self.session = [NSURLSession sessionWithConfiguration:[NSURLSessionConfiguration defaultSessionConfiguration]
                                                     delegate:self
                                                delegateQueue:nil];
    }
    [self startNextDownload];
}

- (void)startNextDownload {
    if (self.cancelled)
        return;
    if (self.pendingURLs.count == 0) {
        // A message that came from elsewhere continues.
        if (self.ownsPrepPill) {
            [self.prepPill dismiss];
        }
        self.prepPill = nil;
        void (^completion)(NSArray<NSURL *> *) = self.queueCompletion;
        self.queueCompletion = nil;
        if (completion)
            completion([self.downloadedURLs copy]);
        return;
    }
    NSURL *next = self.pendingURLs.firstObject;
    [self.pendingURLs removeObjectAtIndex:0];
    self.task = [self.session downloadTaskWithURL:next];
    [self.task resume];
}

- (void)URLSession:(NSURLSession *)session
                 downloadTask:(NSURLSessionDownloadTask *)downloadTask
                 didWriteData:(int64_t)bytesWritten
            totalBytesWritten:(int64_t)totalBytesWritten
    totalBytesExpectedToWrite:(int64_t)totalBytesExpectedToWrite {
    if (totalBytesExpectedToWrite <= 0)
        return;
    float p = (float)totalBytesWritten / (float)totalBytesExpectedToWrite;
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.prepPill setProgress:MAX(0.0f, MIN(1.0f, p)) animated:YES];
    });
}

- (void)URLSession:(NSURLSession *)session
                 downloadTask:(NSURLSessionDownloadTask *)downloadTask
    didFinishDownloadingToURL:(NSURL *)location {
    NSString *dest = [NSTemporaryDirectory() stringByAppendingPathComponent:
                                                 [NSString stringWithFormat:@"SPKTrimSrc-%@.mp4", NSUUID.UUID.UUIDString]];
    [[NSFileManager defaultManager] removeItemAtPath:dest error:nil];
    if ([[NSFileManager defaultManager] moveItemAtPath:location.path toPath:dest error:nil]) {
        @synchronized(self) {
            [self.downloadedURLs addObject:[NSURL fileURLWithPath:dest]];
            [self.tempPaths addObject:dest];
        }
    }
}

- (void)URLSession:(NSURLSession *)session
                    task:(NSURLSessionTask *)task
    didCompleteWithError:(NSError *)error {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.cancelled)
            return;
        BOOL gotFile = self.downloadedURLs.count > 0 &&
                       [[NSFileManager defaultManager] fileExistsAtPath:self.downloadedURLs.lastObject.path];
        if (error || !gotFile) {
            [self.prepPill showErrorWithTitle:@"Could not download the video" subtitle:error.localizedDescription];
            self.prepPill = nil;
            [self cleanupAndFinish];
            return;
        }
        [self startNextDownload];
    });
}

#pragma mark - Editor

- (void)presentEditorForLocalURL:(NSURL *)localURL {
    UIViewController *presenter = self.presenter;
    if (!presenter) {
        [self cleanupAndFinish];
        return;
    }
    SPKTrimConfiguration *config = [SPKTrimConfiguration configurationWithVideoURL:localURL];
    // Without a sound, "Audio only" is not offered.
    if (self.plan.sourceIsSilent) {
        config.allowsAudioOnly = NO;
    }
    // "Done" asks where to save.
    config.doneOptions = @[
        [SPKTrimDoneOption optionWithTitle:@"Save to Photos"
                                identifier:@"photos"
                                  iconName:@"download"],
        [SPKTrimDoneOption optionWithTitle:@"Share"
                                identifier:@"share"
                                  iconName:@"share"],
        [SPKTrimDoneOption optionWithTitle:@"Copy"
                                identifier:@"clipboard"
                                  iconName:@"copy"],
        [SPKTrimDoneOption optionWithTitle:@"Save to Gallery"
                                identifier:@"gallery"
                                  iconName:@"sparkle_gallery"],
    ];
    __weak typeof(self) weakSelf = self;
    [SPKTrimEditorViewController presentWithConfiguration:config
                                                     from:presenter
                                               completion:^(SPKTrimResult *result) {
                                                   __strong typeof(weakSelf) self = weakSelf;
                                                   if (!self)
                                                       return;
                                                   if (!result) {
                                                       [self cleanupAndFinish]; // cancelled
                                                       return;
                                                   }
                                                   [self renderResult:result toDestination:(result.destinationTag ?: @"gallery")];
                                               }];
}

#pragma mark - Render

// A separate picture and sound are downloaded first.
- (void)renderResult:(SPKTrimResult *)result toDestination:(NSString *)destination {
    if (self.plan.needsHighQualityFetch && !result.renderVideoURL) {
        // The result uses the chosen quality, downloaded now.
        NSMutableArray<NSURL *> *sources =
            [NSMutableArray arrayWithObject:self.plan.finalVideoURL];
        if (self.plan.finalAudioURL) {
            [sources addObject:self.plan.finalAudioURL];
        }
        // One message for the download and the rest.
        SPKNotificationPillView *pill =
            [[SPKNotificationCenter shared] beginUnmanagedProgressWithTitle:@"Downloading..."
                                                                   onCancel:nil];
        __weak typeof(self) weakSelf = self;
        [self downloadURLs:sources
                     title:@"Downloading high quality..."
                      pill:pill
                completion:^(NSArray<NSURL *> *locals) {
                    __strong typeof(weakSelf) self = weakSelf;
                    if (locals.count < sources.count) {
                        [self cleanupAndFinish];
                        return;
                    }
                    result.renderVideoURL = locals[0];
                    result.renderAudioURL = (locals.count > 1) ? locals[1] : nil;
                    result.width = self.plan.width;
                    result.height = self.plan.height;
                    [self performRenderResult:result toDestination:destination pill:pill];
                }];
        return;
    }
    [self performRenderResult:result toDestination:destination pill:nil];
}

- (void)performRenderResult:(SPKTrimResult *)result toDestination:(NSString *)destination pill:(SPKNotificationPillView *)pill {
    __weak typeof(self) weakSelf = self;
    [SPKTrimSaveCoordinator routeResult:result
                          toDestination:destination
                               metadata:self.metadata
                              presenter:self.presenter
                           existingPill:pill
                             completion:^(BOOL ok) {
                                 [weakSelf cleanupAndFinish];
                             }];
}

#pragma mark - Lifecycle

- (void)cleanupAndFinish {
    for (NSString *path in self.tempPaths) {
        [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
    }
    [self.tempPaths removeAllObjects];
    [self finish];
}

- (void)finish {
    [self.session finishTasksAndInvalidate];
    self.session = nil;
    self.selfRetain = nil; // can be freed
}

@end
