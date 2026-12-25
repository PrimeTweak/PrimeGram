#import "SPKAutoSave.h"

#import "../../Utils.h"
#import "../Downloads/SPKDownloadHelpers.h"
#import "../Downloads/SPKDownloadJob.h"
#import "../Downloads/SPKDownloadService.h"
#import "../Downloads/SPKDownloadTypes.h"
#import "../Gallery/SPKGalleryFile.h"
#import "../Gallery/SPKGallerySaveMetadata.h"
#import "../Gallery/SPKGalleryViewController.h"
#import "../MediaDownload/SPKMediaQualityManager.h"
#import "../UI/SPKNotificationCenter.h"

NSString *const kSPKAutoSaveDestinationKey = @"downloads_autosave_destination";
NSString *const kSPKAutoSaveVideoQualityKey = @"downloads_autosave_video_quality";
NSString *const kSPKAutoSavePhotoQualityKey = @"downloads_autosave_photo_quality";
NSString *const kSPKAutoSaveKeepHistoryKey = @"downloads_autosave_keep_history";

static NSMutableSet<NSString *> *SPKAutoSaveNotificationIdentifiers(void) {
    static NSMutableSet<NSString *> *identifiers = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        identifiers = [NSMutableSet set];
    });
    return identifiers;
}

SPKDownloadDestination SPKAutoSaveDestination(void) {
    return [[SPKUtils getStringPref:kSPKAutoSaveDestinationKey] isEqualToString:@"photos"]
               ? SPKDownloadDestinationPhotos
               : SPKDownloadDestinationGallery;
}

void SPKAutoSaveRegisterNotificationIdentifier(NSString *identifier) {
    if (identifier.length == 0)
        return;
    [SPKAutoSaveNotificationIdentifiers() addObject:identifier];
}

#pragma mark - Session state

// One message at the first save, one at the end. Main thread only.
static NSUInteger SPKAutoSaveSessionSavedCount = 0;
static NSUInteger SPKAutoSaveSessionFailedCount = 0;
static NSUInteger SPKAutoSaveSessionPendingCount = 0;
static BOOL SPKAutoSaveSessionStarted = NO;
static BOOL SPKAutoSaveSessionEnded = NO;
// Changes at each new session, so an old time limit does nothing.
static NSUInteger SPKAutoSaveSessionGeneration = 0;
// Kept from the first save, even if the setting changes meanwhile.
static SPKDownloadDestination SPKAutoSaveSessionDestination = SPKDownloadDestinationGallery;

// A save can end without telling, so there is a limit.
static const NSTimeInterval kSPKAutoSaveDrainTimeout = 30.0;

static void SPKAutoSaveResetSession(void) {
    SPKAutoSaveSessionSavedCount = 0;
    SPKAutoSaveSessionFailedCount = 0;
    SPKAutoSaveSessionPendingCount = 0;
    SPKAutoSaveSessionStarted = NO;
    SPKAutoSaveSessionEnded = NO;
    SPKAutoSaveSessionDestination = SPKDownloadDestinationGallery;
    SPKAutoSaveSessionGeneration++;
}

static void SPKAutoSaveFlushSummaryIfDrained(void) {
    if (!SPKAutoSaveSessionEnded || SPKAutoSaveSessionPendingCount > 0)
        return;

    NSUInteger saved = SPKAutoSaveSessionSavedCount;
    NSUInteger failed = SPKAutoSaveSessionFailedCount;
    BOOL toPhotos = SPKAutoSaveSessionDestination == SPKDownloadDestinationPhotos;
    SPKAutoSaveResetSession();

    if (saved == 0 && failed == 0)
        return;

    NSString *title = saved == 1 ? @"Auto-saved 1 item"
                                 : [NSString stringWithFormat:@"Auto-saved %lu items", (unsigned long)saved];
    NSString *subtitle = toPhotos ? @"Tap to open Photos" : @"Tap to open Gallery";
    if (failed > 0) {
        subtitle = failed == 1 ? @"1 item failed" : [NSString stringWithFormat:@"%lu items failed", (unsigned long)failed];
        if (saved == 0)
            title = @"Could not auto-save";
    }

    // Nothing was saved, so a tap does nothing.
    void (^onTap)(void) = nil;
    if (saved > 0) {
        onTap = toPhotos ? ^{
            [SPKUtils openPhotosApp];
        }
                         : ^{
                               // Opens the Gallery, which asks for its lock itself.
                               [SPKGalleryViewController presentGallery];
                           };
    }

    SPKNotifyTappable(kSPKNotificationAutoSaveSummary, title, subtitle, toPhotos ? @"photo" : @"sparkle_gallery",
                      saved > 0 ? SPKNotificationToneSuccess : SPKNotificationToneError, onTap);
}

static void SPKAutoSaveNoteSubmission(NSString *notificationIdentifier, SPKDownloadDestination destination) {
    // The previous session is over: starts a new one.
    if (SPKAutoSaveSessionEnded)
        SPKAutoSaveResetSession();

    SPKAutoSaveSessionPendingCount++;
    if (SPKAutoSaveSessionStarted)
        return;
    SPKAutoSaveSessionStarted = YES;
    SPKAutoSaveSessionDestination = destination;

    SPKNotify(notificationIdentifier, @"Auto-save started",
              [NSString stringWithFormat:@"Saving to %@", SPKDownloadDestinationDisplayName(destination)],
              @"info_filled", SPKNotificationToneInfo);
}

#pragma mark - Submission

BOOL SPKAutoSaveSubmitMedia(id media,
                            SPKActionButtonSource source,
                            NSString *username,
                            NSString *notificationIdentifier) {
    if (!media)
        return NO;

    NSURL *photoURL = nil;
    NSURL *videoURL = nil;
    SPKGallerySaveMetadata *metadata = nil;
    if (!SPKResolveGalleryDownloadForMedia(media, source, username, &photoURL, &videoURL, &metadata))
        return NO;
    metadata.isAutoSave = YES;

    BOOL isVideo = (videoURL != nil);
    NSString *quality = [SPKUtils getStringPref:(isVideo ? kSPKAutoSaveVideoQualityKey : kSPKAutoSavePhotoQualityKey)];
    if (quality.length == 0)
        quality = isVideo ? @"high_ignore_dash" : @"high";

    SPKDownloadSourceSurface surface = [SPKDownloadHelpers sourceSurfaceForActionButtonSource:source];
    SPKDownloadDestination destination = SPKAutoSaveDestination();
    SPKAutoSaveNoteSubmission(notificationIdentifier, destination);

    // Joins the picture and the sound of a video when they are separate.
    if ([SPKMediaQualityManager handleDownloadDestination:destination
                                               identifier:notificationIdentifier
                                                presenter:nil
                                               sourceView:nil
                                              mediaObject:media
                                                 photoURL:photoURL
                                                 videoURL:videoURL
                                          galleryMetadata:metadata
                                             showProgress:NO
                                            sourceSurface:surface
                                          qualityOverride:quality]) {
        return YES;
    }

    // Otherwise, downloads the address as it is.
    NSURL *url = videoURL ?: photoURL;
    NSString *extension = url.pathExtension.length > 0 ? url.pathExtension : (isVideo ? @"mp4" : @"jpg");
    [SPKDownloadHelpers submitRemoteURL:url
                              extension:extension
                            destination:destination
                               metadata:metadata
                         notificationID:notificationIdentifier
                              presenter:nil
                             anchorView:nil
                          sourceSurface:surface
                           showProgress:NO];
    return YES;
}

#pragma mark - Job watcher

// A save can say several times that it is over, so it is counted once.
static NSMutableSet<NSString *> *SPKAutoSaveHandledJobIDs(void) {
    static NSMutableSet<NSString *> *jobIDs = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        jobIDs = [NSMutableSet set];
    });
    return jobIDs;
}

static void SPKAutoSaveHandleFinishedJob(SPKDownloadJob *job) {
    NSString *identifier = job.request.notificationIdentifier;
    if (identifier.length == 0 || ![SPKAutoSaveNotificationIdentifiers() containsObject:identifier])
        return;

    if (job.jobID.length == 0 || [SPKAutoSaveHandledJobIDs() containsObject:job.jobID])
        return;
    [SPKAutoSaveHandledJobIDs() addObject:job.jobID];

    // Over, joining included.
    if (SPKAutoSaveSessionPendingCount > 0)
        SPKAutoSaveSessionPendingCount--;

    if (job.state == SPKDownloadStateSucceeded) {
        SPKAutoSaveSessionSavedCount++;
        // Removed from the history, unless the option keeps them.
        if (![SPKUtils getBoolPref:kSPKAutoSaveKeepHistoryKey]) {
            [[SPKDownloadService shared] removeJobID:job.jobID];
        }
    } else {
        SPKAutoSaveSessionFailedCount++;
    }

    // Most often, the viewer has closed before the last save.
    SPKAutoSaveFlushSummaryIfDrained();
}

void SPKAutoSaveStartWatching(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        [[NSNotificationCenter defaultCenter] addObserverForName:SPKDownloadJobDidChangeNotification
                                                          object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:^(NSNotification *note) {
                                                          SPKDownloadJob *snapshot = note.userInfo[SPKDownloadNotificationSnapshotKey];
                                                          if (!snapshot || !SPKDownloadStateIsTerminal(snapshot.state))
                                                              return;
                                                          SPKAutoSaveHandleFinishedJob(snapshot);
                                                      }];
    });
}

void SPKAutoSaveSessionDidEnd(void) {
    if (!SPKAutoSaveSessionStarted || SPKAutoSaveSessionEnded)
        return;
    SPKAutoSaveSessionEnded = YES;

    if (SPKAutoSaveSessionPendingCount == 0) {
        SPKAutoSaveFlushSummaryIfDrained();
        return;
    }

    // Says that saves are still running, rather than nothing.
    NSUInteger pending = SPKAutoSaveSessionPendingCount;
    SPKNotify(kSPKNotificationAutoSavePending, @"Auto-save still working",
              pending == 1 ? @"1 item is being processed"
                           : [NSString stringWithFormat:@"%lu items are being processed", (unsigned long)pending],
              @"history", SPKNotificationToneInfo);

    // Only for a save that never tells it is over.
    NSUInteger generation = SPKAutoSaveSessionGeneration;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kSPKAutoSaveDrainTimeout * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
                       if (generation != SPKAutoSaveSessionGeneration)
                           return;
                       SPKAutoSaveSessionPendingCount = 0;
                       SPKAutoSaveFlushSummaryIfDrained();
                   });
}
