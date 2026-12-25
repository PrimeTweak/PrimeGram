#import "SPKDownloadPresenter.h"
#import "SPKDownloadService.h"

#import "../../Utils.h"
#import "../Gallery/SPKGalleryFile.h"
#import "../Gallery/SPKGalleryViewController.h"
#import "../UI/SPKNotificationCenter.h"
#import "SPKDownloadJob.h"
#import "SPKDownloadTypes.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static UIViewController *SPKDownloadPresenterHost(SPKDownloadJob *job) {
    return job.request.presenter ?: topMostController();
}

static NSArray<NSURL *> *SPKDownloadSucceededFileURLsForJob(SPKDownloadJob *job) {
    NSMutableArray<NSURL *> *urls = [NSMutableArray array];
    for (SPKDownloadItem *item in job.items) {
        if (item.state != SPKDownloadStateSucceeded)
            continue;
        NSString *path = item.finalPath ?: item.stagedPath;
        if (path.length && [[NSFileManager defaultManager] fileExistsAtPath:path]) {
            [urls addObject:[NSURL fileURLWithPath:path]];
        }
    }
    return urls;
}

@interface SPKDownloadPresenter ()
@property (nonatomic, strong, nullable) SPKNotificationPillView *activePill;
@property (nonatomic, copy, nullable) NSString *activeJobID;
@property (nonatomic, assign) NSTimeInterval lastProgressUpdate;
@property (nonatomic, assign) BOOL terminalShownForActiveJob;
@property (nonatomic, assign) BOOL pillDismissedByUser;
@end

@implementation SPKDownloadPresenter

- (BOOL)itemIsInFlight:(SPKDownloadItem *)item {
    switch (item.state) {
    case SPKDownloadStatePending:
    case SPKDownloadStateWaitingForPreflight:
    case SPKDownloadStateQueued:
    case SPKDownloadStateRunning:
    case SPKDownloadStateFinalizing:
        return YES;
    default:
        return NO;
    }
}

- (BOOL)jobIsActive:(SPKDownloadJob *)job {
    if (job.state == SPKDownloadStateRunning || job.state == SPKDownloadStateQueued || job.state == SPKDownloadStateFinalizing) {
        return YES;
    }
    for (SPKDownloadItem *item in job.items) {
        if ([self itemIsInFlight:item])
            return YES;
    }
    return NO;
}

- (NSUInteger)completedItemCount:(SPKDownloadJob *)job {
    NSUInteger count = 0;
    for (SPKDownloadItem *item in job.items) {
        if (item.state == SPKDownloadStateSucceeded)
            count++;
    }
    return count;
}

- (NSString *)progressTitleForJob:(SPKDownloadJob *)job {
    if (job.items.count > 1) {
        NSUInteger current = MIN(job.items.count, [self completedItemCount:job] + 1);
        return [NSString stringWithFormat:@"Downloads [%lu of %lu]", (unsigned long)current, (unsigned long)job.items.count];
    }
    SPKDownloadItem *item = job.items.firstObject;
    if (item.state == SPKDownloadStateFinalizing) {
        return [NSString stringWithFormat:@"Saving to %@", SPKDownloadDestinationDisplayName(job.request.destination)];
    }
    if (item.detail.length > 0) {
        if ([item.detail containsString:@"Merging"] || [item.detail containsString:@"Re-encoding"])
            return item.detail;
        if ([item.detail containsString:@"Converting"])
            return @"Converting audio";
        if ([item.detail containsString:@"Downloading video"])
            return @"Downloading video";
        if ([item.detail containsString:@"Downloading audio"])
            return @"Downloading audio";
    }
    switch (item.mediaKind) {
    case SPKDownloadMediaKindVideo:
        return @"Downloading video";
    case SPKDownloadMediaKindAudio:
        return @"Downloading audio";
    case SPKDownloadMediaKindImage:
        return @"Downloading image";
    default:
        return @"Downloading";
    }
}

- (float)displayProgressForJob:(SPKDownloadJob *)job {
    float progress = (float)job.aggregateProgress;
    SPKDownloadItem *item = job.items.firstObject;
    if (item.state == SPKDownloadStateFinalizing) {
        return fmaxf(progress, 0.97f);
    }
    return progress;
}

- (NSArray<SPKDownloadJob *> *)activeJobsSortedByCreationTime {
    NSArray<SPKDownloadJob *> *allJobs = [[SPKDownloadService shared] jobsMatchingFilter:SPKDownloadHistoryFilterAll];
    NSMutableArray<SPKDownloadJob *> *activeJobs = [NSMutableArray array];
    for (SPKDownloadJob *job in allJobs) {
        if ([self jobIsActive:job]) {
            [activeJobs addObject:job];
        }
    }
    [activeJobs sortUsingComparator:^NSComparisonResult(SPKDownloadJob *a, SPKDownloadJob *b) {
        if (a.createdAt == b.createdAt)
            return NSOrderedSame;
        return a.createdAt < b.createdAt ? NSOrderedAscending : NSOrderedDescending;
    }];
    return activeJobs;
}

- (NSString *)progressSubtitleForJob:(SPKDownloadJob *)job activeJobsCount:(NSUInteger)activeCount activeJobIndex:(NSUInteger)activeIndex {
    float progress = [self displayProgressForJob:job];
    NSInteger percent = (NSInteger)lroundf(progress * 100.0f);
    percent = MAX(0, MIN(100, percent));
    NSString *percentString = [NSString stringWithFormat:@"%ld%%", (long)percent];

    NSString *style = [SPKUtils getStringPref:kSPKNotificationProgressSubtitleStyleKey];
    if (style.length == 0)
        style = @"both";
    if ([style isEqualToString:@"off"]) {
        return nil;
    }

    SPKDownloadItem *primary = job.items.firstObject;
    int64_t bytesWritten = primary.bytesWritten;
    int64_t totalBytesExpected = primary.totalBytesExpected;

    BOOL hasByteTotals = (bytesWritten > 0 && totalBytesExpected > 0);
    NSString *bytesString = nil;
    if (hasByteTotals) {
        NSByteCountFormatter *formatter = [[NSByteCountFormatter alloc] init];
        formatter.countStyle = NSByteCountFormatterCountStyleFile;
        formatter.allowedUnits = NSByteCountFormatterUseKB | NSByteCountFormatterUseMB | NSByteCountFormatterUseGB;
        formatter.includesUnit = YES;
        formatter.includesCount = YES;
        formatter.zeroPadsFractionDigits = NO;
        bytesString = [NSString stringWithFormat:@"%@ of %@",
                                                 [formatter stringFromByteCount:bytesWritten],
                                                 [formatter stringFromByteCount:totalBytesExpected]];
    }

    NSMutableArray *parts = [NSMutableArray array];
    if ([style isEqualToString:@"percent"]) {
        [parts addObject:percentString];
    } else if ([style isEqualToString:@"bytes"]) {
        if (bytesString)
            [parts addObject:bytesString];
        else
            [parts addObject:percentString];
    } else { // both
        [parts addObject:percentString];
        if (bytesString)
            [parts addObject:bytesString];
    }

    if (activeCount > 1) {
        [parts addObject:[NSString stringWithFormat:@"%lu of %lu", (unsigned long)activeIndex, (unsigned long)activeCount]];
    }

    return [parts componentsJoinedByString:@" • "];
}

- (void)handleJobSnapshot:(SPKDownloadJob *)job {
    if (job.request.presentationMode == SPKDownloadPresentationModeQuiet)
        return;

    NSArray<SPKDownloadJob *> *activeJobs = [self activeJobsSortedByCreationTime];

    if (activeJobs.count > 0) {
        SPKDownloadJob *focusedJob = activeJobs.firstObject;

        if (![focusedJob.jobID isEqualToString:self.activeJobID]) {
            self.activeJobID = focusedJob.jobID;
            self.terminalShownForActiveJob = NO;
        }

        NSTimeInterval now = NSDate.date.timeIntervalSince1970;
        BOOL throttle = (now - self.lastProgressUpdate < 0.066) && self.activePill;
        if (!throttle)
            self.lastProgressUpdate = now;

        if (!self.activePill && !self.pillDismissedByUser) {
            // A new message has not shown any result yet.
            self.terminalShownForActiveJob = NO;
            __weak typeof(self) weakSelf = self;
            NSString *identifier = focusedJob.request.notificationIdentifier ?: kSPKNotificationDownloadLibrary;
            self.activePill = SPKNotifyProgress(identifier, [self progressTitleForJob:focusedJob], ^{
                __strong typeof(weakSelf) strongSelf = weakSelf;
                if (strongSelf && strongSelf.cancelHandlerForActiveJob) {
                    strongSelf.cancelHandlerForActiveJob(strongSelf.activeJobID);
                } else if (weakSelf.cancelAllActiveHandler) {
                    weakSelf.cancelAllActiveHandler();
                }
            });
            self.activePill.onTapWhenProgress = ^{
                if (weakSelf.openHistoryForJobID)
                    weakSelf.openHistoryForJobID(focusedJob.jobID);
            };
            void (^previousDismiss)(void) = [self.activePill.onDidDismiss copy];
            __weak SPKNotificationPillView *weakPill = self.activePill;
            self.activePill.onDidDismiss = ^{
                __strong typeof(weakSelf) strongSelf = weakSelf;
                if (strongSelf) {
                    if (strongSelf.activePill == weakPill) {
                        if (!strongSelf.terminalShownForActiveJob) {
                            strongSelf.pillDismissedByUser = YES;
                        }
                        strongSelf.activePill = nil;
                    }
                }
                if (previousDismiss) {
                    previousDismiss();
                }
            };
            throttle = NO;
        }

        if (self.activePill && !throttle) {
            NSUInteger activeIndex = [activeJobs indexOfObject:focusedJob] + 1;
            NSString *title = [self progressTitleForJob:focusedJob];
            NSString *subtitle = [self progressSubtitleForJob:focusedJob activeJobsCount:activeJobs.count activeJobIndex:activeIndex];

            [self.activePill updateProgressTitle:title subtitle:subtitle];

            float progress = [self displayProgressForJob:focusedJob];
            [self.activePill setProgress:progress animated:YES];
        }
    } else {
        // The end of a very short download can arrive before its start.
        if (!SPKDownloadStateIsTerminal(job.state) && job.state != SPKDownloadStatePartial)
            return;
        if ([job.jobID isEqualToString:self.activeJobID] && self.activePill && !self.terminalShownForActiveJob) {
            [self showTerminalOnActivePillForJob:job];
            self.terminalShownForActiveJob = YES;
        }
    }
}

- (void)presentBatchShareForJob:(SPKDownloadJob *)job {
    NSArray<NSURL *> *urls = SPKDownloadSucceededFileURLsForJob(job);
    if (urls.count == 0)
        return;
    UIViewController *host = SPKDownloadPresenterHost(job);
    if (!host)
        return;
    UIActivityViewController *activity = [[UIActivityViewController alloc] initWithActivityItems:urls applicationActivities:nil];
    if (UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad) {
        UIView *source = job.request.anchorView ?: host.view;
        activity.popoverPresentationController.sourceView = source;
        activity.popoverPresentationController.sourceRect = source.bounds;
    }
    [host presentViewController:activity animated:YES completion:nil];
}

- (void)copyBatchToClipboardForJob:(SPKDownloadJob *)job {
    NSArray<NSURL *> *urls = SPKDownloadSucceededFileURLsForJob(job);
    if (urls.count == 0)
        return;
    NSMutableArray *items = [NSMutableArray array];
    for (NSURL *url in urls) {
        NSData *data = [NSData dataWithContentsOfURL:url];
        UTType *type = [UTType typeWithFilenameExtension:url.pathExtension];
        if (data && type.identifier)
            [items addObject:@{type.identifier : data}];
    }
    if (items.count > 0)
        UIPasteboard.generalPasteboard.items = items;
}

// The first file that was saved, in place of the icon.
- (void)showThumbnailOfJob:(SPKDownloadJob *)job {
    NSURL *fileURL = SPKDownloadSucceededFileURLsForJob(job).firstObject;
    if (!fileURL)
        return;
    SPKGalleryMediaType type = [SPKGalleryFile inferMediaTypeFromFileURL:fileURL];
    if (type == SPKGalleryMediaTypeAudio)
        return;
    __weak SPKNotificationPillView *weakPill = self.activePill;
    [SPKGalleryFile generateThumbnailForURL:fileURL
                                  mediaType:type
                                       size:CGSizeMake(120.0, 120.0)
                                 completion:^(UIImage *thumbnail) {
                                     if (thumbnail && !weakPill.running)
                                         [weakPill setPicture:thumbnail round:NO];
                                 }];
}

- (void)showTerminalOnActivePillForJob:(SPKDownloadJob *)job {
    if (!self.activePill)
        return;
    __weak typeof(self) weakSelf = self;
    void (^openHistory)(void) = ^{
        if (weakSelf.openHistoryForJobID)
            weakSelf.openHistoryForJobID(nil);
    };

    // Everything else is a failure, so a missing file is never said to be saved.
    if (job.state == SPKDownloadStateCancelled) {
        [self.activePill showInfoWithTitle:@"Download cancelled" subtitle:nil icon:SPKNotificationIconNamed(@"download_off")];
        [self.activePill setActionTitle:@"View" handler:openHistory];
        return;
    }
    if (job.state != SPKDownloadStateSucceeded) {
        NSString *jobID = job.jobID;
        [self.activePill showErrorWithTitle:job.state == SPKDownloadStatePartial ? @"Could not download everything" : @"Could not download"
                                   subtitle:job.items.firstObject.error.localizedDescription];
        [self.activePill setActionTitle:@"Retry"
                                handler:^{
                                    [[SPKDownloadService shared] retryJobID:jobID];
                                }];
        self.activePill.onTap = openHistory;
        return;
    }

    if (job.request.finalizeAsBatchShare)
        [self presentBatchShareForJob:job];
    else if (job.request.finalizeAsBatchClipboard)
        [self copyBatchToClipboardForJob:job];

    // The text, the icon and the button depend on the destination.
    NSString *title = nil;
    NSString *icon = @"download";
    void (^view)(void) = openHistory;
    NSUInteger count = [self completedItemCount:job];
    switch (job.request.destination) {
    case SPKDownloadDestinationPhotos:
        title = @"Saved to Photos";
        icon = @"photo";
        view = ^{
            [SPKUtils openPhotosApp];
        };
        break;
    case SPKDownloadDestinationGallery:
        title = @"Saved to Gallery";
        icon = @"sparkle_gallery";
        view = ^{
            [SPKGalleryViewController presentGallery];
        };
        break;
    case SPKDownloadDestinationShare:
        icon = @"share";
        if (job.request.finalizeAsBatchShare) {
            title = count > 1 ? [NSString stringWithFormat:@"Shared %lu items", (unsigned long)count] : @"Shared";
        } else {
            title = @"Ready to share";
            view = nil;
        }
        break;
    case SPKDownloadDestinationClipboard:
        icon = @"copy";
        view = nil;
        if (job.request.finalizeAsBatchClipboard) {
            title = count > 1 ? [NSString stringWithFormat:@"Copied %lu items", (unsigned long)count] : @"Copied";
            break;
        }
        switch (job.items.firstObject.mediaKind) {
        case SPKDownloadMediaKindVideo:
            title = @"Copied video";
            break;
        case SPKDownloadMediaKindAudio:
            title = @"Copied audio";
            break;
        case SPKDownloadMediaKindImage:
            title = @"Copied photo";
            break;
        default:
            title = @"Copied";
            break;
        }
        break;
    case SPKDownloadDestinationCacheOnly:
    default:
        title = job.items.count > 1 ? [NSString stringWithFormat:@"%lu items saved", (unsigned long)count] : @"Download complete";
        break;
    }

    [self.activePill showSuccessWithTitle:title subtitle:nil icon:SPKNotificationIconNamed(icon)];
    [self.activePill setActionTitle:@"View" handler:view];
    [self showThumbnailOfJob:job];
}

- (void)dismissProgress {
    SPKNotificationPillView *oldPill = self.activePill;
    self.activePill = nil;
    [oldPill dismiss];
    self.activeJobID = nil;
    self.terminalShownForActiveJob = NO;
    self.pillDismissedByUser = NO;
}

- (void)prepareForNewJobSubmission {
    self.pillDismissedByUser = NO;
    self.terminalShownForActiveJob = NO;
}

- (BOOL)hasActiveJobWithoutPillForJobID:(NSString *)jobID {
    if ([self.activeJobID isEqualToString:jobID] && self.activePill == nil) {
        return YES;
    }
    if (self.activeJobID == nil && self.activePill == nil) {
        return YES;
    }
    return NO;
}

- (void)reshowPillForJob:(SPKDownloadJob *)job {
    self.activeJobID = job.jobID;
    self.pillDismissedByUser = NO;
    [self handleJobSnapshot:job];
}

@end
