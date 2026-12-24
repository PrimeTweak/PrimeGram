#import "../../Shared/UI/SPKDialog.h"
#import "SPKDownloadDuplicatePolicy.h"

#import <Photos/Photos.h>

#import "../../Utils.h"
#import "../Gallery/SPKGalleryCoreDataStack.h"
#import "../Gallery/SPKGalleryFile.h"
#import "../Gallery/SPKGalleryHiddenSources.h"
#import "../Gallery/SPKGallerySaveMetadata.h"
#import "../UI/SPKIGAlertPresenter.h"

static NSString *const kSPKPhotosSaveLedgerKey = @"general_detect_duplicate_photos_ledger_v2";
static NSUInteger const kSPKPhotosSaveLedgerLimit = 2000;

// What to do with a duplicate
typedef NS_ENUM(NSInteger, SPKDownloadDuplicateDecision) {
    SPKDownloadDuplicateDecisionDownloadAgain = 1,
    SPKDownloadDuplicateDecisionDeleteExistingAndDownloadAgain = 2,
    SPKDownloadDuplicateDecisionCancel = 3,
};

typedef NS_ENUM(NSInteger, SPKDownloadBulkDuplicateDecision) {
    SPKDownloadBulkDuplicateDecisionSkipExisting = 1,
    SPKDownloadBulkDuplicateDecisionDownloadAllAnyway,
    SPKDownloadBulkDuplicateDecisionCancel,
};

static NSString *SPKNormalizedMediaURLString(NSString *string) {
    NSURLComponents *components = [NSURLComponents componentsWithString:string];
    if (!components)
        return string;
    components.query = nil;
    components.fragment = nil;
    return components.string ?: string;
}

static NSString *SPKDuplicateKey(SPKGallerySaveMetadata *metadata, NSInteger mediaType) {
    if (!metadata)
        return nil;
    NSString *identity = nil;
    if (metadata.sourceMediaPK.length > 0) {
        identity = [@"pk:" stringByAppendingString:metadata.sourceMediaPK];
        // The page of a carousel makes a difference.
        if (metadata.sourceMediaURLString.length > 0) {
            NSURLComponents *components = [NSURLComponents componentsWithString:metadata.sourceMediaURLString];
            for (NSURLQueryItem *item in components.queryItems) {
                if ([item.name isEqualToString:@"img_index"] && item.value.length > 0) {
                    identity = [identity stringByAppendingFormat:@"|idx:%@", item.value];
                    break;
                }
            }
        }
    } else if (metadata.sourceMediaURLString.length > 0) {
        identity = [@"url:" stringByAppendingString:SPKNormalizedMediaURLString(metadata.sourceMediaURLString)];
    }
    if (identity.length == 0)
        return nil;
    return [NSString stringWithFormat:@"%ld|%@", (long)mediaType, identity];
}

static NSString *SPKMediaTypeLabel(NSInteger mediaType) {
    switch (mediaType) {
    case SPKGalleryMediaTypeVideo:
        return @"video";
    case SPKGalleryMediaTypeAudio:
        return @"audio";
    case SPKGalleryMediaTypeImage:
    default:
        return @"photo";
    }
}

static NSString *SPKDestinationLabel(SPKDownloadDuplicateDestination destination) {
    return destination == SPKDownloadDuplicateDestinationPhotos ? @"Photos" : @"Gallery";
}

static SPKGalleryFile *SPKExistingGalleryFile(SPKGallerySaveMetadata *metadata, NSInteger mediaType) {
    NSString *key = SPKDuplicateKey(metadata, mediaType);
    if (key.length == 0)
        return nil;
    __block SPKGalleryFile *match = nil;
    NSManagedObjectContext *context = [SPKGalleryCoreDataStack shared].viewContext;
    [context performBlockAndWait:^{
        NSFetchRequest *request = [[NSFetchRequest alloc] initWithEntityName:@"SPKGalleryFile"];
        // Looks only at the same post, since reading the whole Gallery would slow the stories
        // down.
        NSPredicate *predicate = nil;
        if (metadata.sourceMediaPK.length > 0) {
            predicate = [NSPredicate predicateWithFormat:@"mediaType == %d AND sourceMediaPK == %@",
                                                         (int)mediaType, metadata.sourceMediaPK];
        } else {
            predicate = [NSPredicate predicateWithFormat:@"mediaType == %d", (int)mediaType];
        }
        // Only what this account can see in the Gallery.
        NSPredicate *accountScope = SPKGalleryAccountScopePredicate();
        if (accountScope)
            predicate = [NSCompoundPredicate andPredicateWithSubpredicates:@[ predicate, accountScope ]];
        request.predicate = predicate;
        NSArray<SPKGalleryFile *> *files = [context executeFetchRequest:request error:nil] ?: @[];
        for (SPKGalleryFile *file in files) {
            SPKGallerySaveMetadata *stored = [[SPKGallerySaveMetadata alloc] init];
            stored.sourceMediaPK = file.sourceMediaPK;
            stored.sourceMediaURLString = file.sourceMediaURLString;
            if ([SPKDuplicateKey(stored, mediaType) isEqualToString:key] && [file fileExists]) {
                match = file;
                break;
            }
        }
    }];
    return match;
}

static NSMutableDictionary<NSString *, NSString *> *SPKPhotosSaveLedger(void) {
    NSDictionary *saved = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kSPKPhotosSaveLedgerKey];
    return [saved isKindOfClass:NSDictionary.class] ? [saved mutableCopy] : [NSMutableDictionary dictionary];
}

static void SPKPhotosSaveLedgerRemoveKey(NSString *key) {
    if (key.length == 0)
        return;
    @synchronized([SPKDownloadDuplicatePolicy class]) {
        NSMutableDictionary<NSString *, NSString *> *ledger = SPKPhotosSaveLedger();
        if (!ledger[key])
            return;
        [ledger removeObjectForKey:key];
        [[NSUserDefaults standardUserDefaults] setObject:ledger forKey:kSPKPhotosSaveLedgerKey];
    }
}

// A photo deleted from Photos can be saved again.
static BOOL SPKPhotosLedgerEntryIsLive(NSString *key, NSString *localIdentifier) {
    if (localIdentifier.length == 0)
        return NO;
    // Without permission to read Photos, the photo cannot be checked, so it counts as saved.
    if ([PHPhotoLibrary authorizationStatusForAccessLevel:PHAccessLevelReadWrite] != PHAuthorizationStatusAuthorized)
        return YES;

    if ([PHAsset fetchAssetsWithLocalIdentifiers:@[ localIdentifier ] options:nil].count > 0)
        return YES;

    SPKPhotosSaveLedgerRemoveKey(key);
    return NO;
}

static BOOL SPKHasDuplicate(SPKDownloadDuplicateDestination destination, SPKGallerySaveMetadata *metadata, NSInteger mediaType) {
    NSString *key = SPKDuplicateKey(metadata, mediaType);
    if (key.length == 0)
        return NO;
    if (destination == SPKDownloadDuplicateDestinationPhotos) {
        return SPKPhotosLedgerEntryIsLive(key, SPKPhotosSaveLedger()[key]);
    }
    return SPKExistingGalleryFile(metadata, mediaType) != nil;
}

static BOOL SPKPresentSingleDuplicateAlert(SPKDownloadDuplicateDestination destination,
                                           SPKGallerySaveMetadata *metadata,
                                           NSInteger mediaType,
                                           UIViewController *presenter,
                                           void (^continuation)(SPKDownloadDuplicateDecision)) {
    if (!SPKHasDuplicate(destination, metadata, mediaType))
        return NO;
    NSString *message = [NSString stringWithFormat:@"This %@ has previously been downloaded to %@.",
                                                   SPKMediaTypeLabel(mediaType),
                                                   SPKDestinationLabel(destination)];
    [SPKDialog presentFromController:presenter
                                                  title:@"Already downloaded"
                                                message:message
                                                actions:@[
                                                    [SPKDialogAction actionWithTitle:@"Download anyway"
                                                                                style:SPKDialogActionStyleDefault
                                                                              handler:^{
                                                                                  if (continuation)
                                                                                      continuation(SPKDownloadDuplicateDecisionDownloadAgain);
                                                                              }],
                                                    [SPKDialogAction actionWithTitle:@"Replace it"
                                                                                style:SPKDialogActionStyleDestructive
                                                                              handler:^{
                                                                                  if (continuation)
                                                                                      continuation(SPKDownloadDuplicateDecisionDeleteExistingAndDownloadAgain);
                                                                              }],
                                                    [SPKDialogAction actionWithTitle:@"Cancel"
                                                                                style:SPKDialogActionStyleCancel
                                                                              handler:^{
                                                                                  if (continuation)
                                                                                      continuation(SPKDownloadDuplicateDecisionCancel);
                                                                              }],
                                                ]];
    return YES;
}

static BOOL SPKPresentBulkDuplicateAlert(NSUInteger duplicateCount,
                                         NSUInteger totalCount,
                                         UIViewController *presenter,
                                         void (^continuation)(SPKDownloadBulkDuplicateDecision)) {
    if (duplicateCount == 0 || !continuation)
        return NO;
    NSString *message = [NSString stringWithFormat:@"%lu of %lu items were already downloaded.",
                                                   (unsigned long)duplicateCount, (unsigned long)totalCount];
    [SPKDialog presentFromController:presenter ?: topMostController()
                                                  title:@"Duplicate downloads"
                                                message:message
                                                actions:@[
                                                    [SPKDialogAction actionWithTitle:@"Skip existing"
                                                                                style:SPKDialogActionStyleDefault
                                                                              handler:^{
                                                                                  continuation(SPKDownloadBulkDuplicateDecisionSkipExisting);
                                                                              }],
                                                    [SPKDialogAction actionWithTitle:@"Download all anyway"
                                                                                style:SPKDialogActionStyleDefault
                                                                              handler:^{
                                                                                  continuation(SPKDownloadBulkDuplicateDecisionDownloadAllAnyway);
                                                                              }],
                                                    [SPKDialogAction actionWithTitle:@"Cancel"
                                                                                style:SPKDialogActionStyleCancel
                                                                              handler:^{
                                                                                  continuation(SPKDownloadBulkDuplicateDecisionCancel);
                                                                              }],
                                                ]];
    return YES;
}

static void SPKDeleteExistingDuplicate(SPKDownloadDuplicateDestination destination,
                                       SPKGallerySaveMetadata *metadata,
                                       NSInteger mediaType,
                                       void (^completion)(BOOL, NSError *)) {
    if (destination == SPKDownloadDuplicateDestinationGallery) {
        SPKGalleryFile *file = SPKExistingGalleryFile(metadata, mediaType);
        NSError *error = nil;
        BOOL success = !file || [file removeWithError:&error];
        if (completion)
            completion(success, error);
        return;
    }
    NSString *key = SPKDuplicateKey(metadata, mediaType);
    NSMutableDictionary<NSString *, NSString *> *ledger = SPKPhotosSaveLedger();
    NSString *localIdentifier = ledger[key];
    PHFetchResult<PHAsset *> *assets = localIdentifier.length > 0
                                           ? [PHAsset fetchAssetsWithLocalIdentifiers:@[ localIdentifier ] options:nil]
                                           : nil;
    if (assets.count == 0) {
        [ledger removeObjectForKey:key];
        [[NSUserDefaults standardUserDefaults] setObject:ledger forKey:kSPKPhotosSaveLedgerKey];
        if (completion)
            completion(YES, nil);
        return;
    }
    [[PHPhotoLibrary sharedPhotoLibrary]
        performChanges:^{
            [PHAssetChangeRequest deleteAssets:assets];
        }
        completionHandler:^(BOOL success, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (success) {
                    NSMutableDictionary<NSString *, NSString *> *updatedLedger = SPKPhotosSaveLedger();
                    [updatedLedger removeObjectForKey:key];
                    [[NSUserDefaults standardUserDefaults] setObject:updatedLedger forKey:kSPKPhotosSaveLedgerKey];
                }
                if (completion)
                    completion(success, error);
            });
        }];
}
@implementation SPKDownloadDuplicatePolicy

- (BOOL)duplicateDetectionEnabled {
    if (![[NSUserDefaults standardUserDefaults] boolForKey:kSPKDownloadDetectDuplicatesKey])
        return NO;
    return YES;
}

- (BOOL)duplicateDestinationFor:(SPKDownloadDestination)destination outValue:(SPKDownloadDuplicateDestination *)outValue {
    switch (destination) {
    case SPKDownloadDestinationPhotos:
        if (outValue)
            *outValue = SPKDownloadDuplicateDestinationPhotos;
        return YES;
    case SPKDownloadDestinationGallery:
        if (outValue)
            *outValue = SPKDownloadDuplicateDestinationGallery;
        return YES;
    default:
        return NO;
    }
}

- (NSInteger)mediaTypeForKind:(SPKDownloadMediaKind)kind {
    switch (kind) {
    case SPKDownloadMediaKindVideo:
        return SPKGalleryMediaTypeVideo;
    case SPKDownloadMediaKindAudio:
        return SPKGalleryMediaTypeAudio;
    case SPKDownloadMediaKindImage:
        return SPKGalleryMediaTypeImage;
    default:
        return SPKGalleryMediaTypeImage;
    }
}

- (NSUInteger)duplicateCountForRequest:(SPKDownloadRequest *)request destination:(SPKDownloadDuplicateDestination)dest {
    NSUInteger duplicateCount = 0;
    for (SPKDownloadItemRequest *item in request.items) {
        SPKGallerySaveMetadata *metadata = item.metadata ?: request.metadata;
        if (SPKHasDuplicate(dest, metadata, [self mediaTypeForKind:item.mediaKind])) {
            duplicateCount++;
        }
    }
    return duplicateCount;
}

- (void)runPreflightForRequest:(SPKDownloadRequest *)request
                     presenter:(UIViewController *)presenter
                    completion:(SPKDownloadPreflightCompletion)completion {
    if (![self duplicateDetectionEnabled]) {
        completion(SPKDownloadPreflightContinue);
        return;
    }
    if (request.destination != SPKDownloadDestinationPhotos && request.destination != SPKDownloadDestinationGallery) {
        completion(SPKDownloadPreflightContinue);
        return;
    }
    if (request.duplicatePolicy == SPKDownloadDuplicatePolicyAlwaysDownload) {
        completion(SPKDownloadPreflightContinue);
        return;
    }
    if (request.duplicatePolicy == SPKDownloadDuplicatePolicySkipExisting) {
        completion(SPKDownloadPreflightSkipSucceeded);
        return;
    }

    SPKDownloadDuplicateDestination dest = SPKDownloadDuplicateDestinationGallery;
    if (![self duplicateDestinationFor:request.destination outValue:&dest]) {
        completion(SPKDownloadPreflightContinue);
        return;
    }
    if (request.items.count == 1) {
        SPKDownloadItemRequest *item = request.items.firstObject;
        SPKGallerySaveMetadata *metadata = item.metadata ?: request.metadata;
        BOOL presented = SPKPresentSingleDuplicateAlert(dest, metadata, [self mediaTypeForKind:item.mediaKind],
                                                        presenter ?: topMostController(),
                                                        ^(SPKDownloadDuplicateDecision decision) {
                                                            if (decision == SPKDownloadDuplicateDecisionCancel) {
                                                                completion(SPKDownloadPreflightCancelled);
                                                                return;
                                                            }
                                                            if (decision == SPKDownloadDuplicateDecisionDeleteExistingAndDownloadAgain) {
                                                                SPKDeleteExistingDuplicate(dest, metadata, [self mediaTypeForKind:item.mediaKind],
                                                                                           ^(BOOL success, NSError *error) {
                                                                                               if (success)
                                                                                                   completion(SPKDownloadPreflightContinue);
                                                                                               else
                                                                                                   completion(SPKDownloadPreflightCancelled);
                                                                                           });
                                                            } else {
                                                                completion(SPKDownloadPreflightContinue);
                                                            }
                                                        });
        if (!presented)
            completion(SPKDownloadPreflightContinue);
        return;
    }

    NSUInteger duplicateCount = [self duplicateCountForRequest:request destination:dest];
    if (duplicateCount == 0) {
        completion(SPKDownloadPreflightContinue);
        return;
    }

    BOOL presented = SPKPresentBulkDuplicateAlert(duplicateCount, request.items.count,
                                                  presenter ?: topMostController(),
                                                  ^(SPKDownloadBulkDuplicateDecision decision) {
                                                      switch (decision) {
                                                      case SPKDownloadBulkDuplicateDecisionSkipExisting:
                                                          completion(SPKDownloadPreflightSkipSucceeded);
                                                          break;
                                                      case SPKDownloadBulkDuplicateDecisionDownloadAllAnyway:
                                                          completion(SPKDownloadPreflightContinue);
                                                          break;
                                                      case SPKDownloadBulkDuplicateDecisionCancel:
                                                      default:
                                                          completion(SPKDownloadPreflightCancelled);
                                                          break;
                                                      }
                                                  });
    if (!presented)
        completion(SPKDownloadPreflightContinue);
}

#pragma mark - Public Utilities

+ (BOOL)hasDuplicateForDestination:(SPKDownloadDuplicateDestination)destination
                          metadata:(SPKGallerySaveMetadata *)metadata
                         mediaType:(NSInteger)mediaType {
    if (![[NSUserDefaults standardUserDefaults] boolForKey:kSPKDownloadDetectDuplicatesKey])
        return NO;
    return SPKHasDuplicate(destination, metadata, mediaType);
}

+ (BOOL)destinationContainsMediaForMetadata:(SPKGallerySaveMetadata *)metadata
                                  mediaType:(NSInteger)mediaType
                                destination:(SPKDownloadDestination)destination {
    switch (destination) {
    case SPKDownloadDestinationPhotos:
        return SPKHasDuplicate(SPKDownloadDuplicateDestinationPhotos, metadata, mediaType);
    case SPKDownloadDestinationGallery:
        return SPKHasDuplicate(SPKDownloadDuplicateDestinationGallery, metadata, mediaType);
    default:
        return NO;
    }
}

+ (void)recordPhotosSaveWithMetadata:(SPKGallerySaveMetadata *)metadata
                           mediaType:(NSInteger)mediaType
                assetLocalIdentifier:(NSString *)assetLocalIdentifier {
    NSString *key = SPKDuplicateKey(metadata, mediaType);
    if (key.length == 0 || assetLocalIdentifier.length == 0)
        return;
    @synchronized(self) {
        NSMutableDictionary<NSString *, NSString *> *ledger = SPKPhotosSaveLedger();
        ledger[key] = assetLocalIdentifier;
        if (ledger.count > kSPKPhotosSaveLedgerLimit) {
            NSArray<NSString *> *keys = ledger.allKeys;
            NSUInteger removeCount = ledger.count - kSPKPhotosSaveLedgerLimit;
            [ledger removeObjectsForKeys:[keys subarrayWithRange:NSMakeRange(0, removeCount)]];
        }
        [[NSUserDefaults standardUserDefaults] setObject:ledger forKey:kSPKPhotosSaveLedgerKey];
    }
}

@end
