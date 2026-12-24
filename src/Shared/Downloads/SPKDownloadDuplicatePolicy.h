#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#import "SPKDownloadRequest.h"
#import "SPKDownloadTypes.h"

NS_ASSUME_NONNULL_BEGIN

@class SPKGallerySaveMetadata;

typedef NS_ENUM(NSInteger, SPKDownloadDuplicateDestination) {
    SPKDownloadDuplicateDestinationGallery = 1,
    SPKDownloadDuplicateDestinationPhotos = 2,
};

typedef NS_ENUM(NSInteger, SPKDownloadPreflightResult) {
    SPKDownloadPreflightContinue = 0,
    SPKDownloadPreflightSkipSucceeded,
    SPKDownloadPreflightCancelled,
};

typedef void (^SPKDownloadPreflightCompletion)(SPKDownloadPreflightResult result);

@interface SPKDownloadDuplicatePolicy : NSObject

- (BOOL)duplicateDestinationFor:(SPKDownloadDestination)destination
                       outValue:(SPKDownloadDuplicateDestination *)outValue;
- (NSInteger)mediaTypeForKind:(SPKDownloadMediaKind)kind;

- (void)runPreflightForRequest:(SPKDownloadRequest *)request
                     presenter:(nullable UIViewController *)presenter
                    completion:(SPKDownloadPreflightCompletion)completion;

// Finds what was already saved.
+ (BOOL)hasDuplicateForDestination:(SPKDownloadDuplicateDestination)destination
                          metadata:(nullable SPKGallerySaveMetadata *)metadata
                         mediaType:(NSInteger)mediaType;

/// YES when it is already in the Gallery or in Photos, even with the duplicates option off.
/// Used by auto-save.
+ (BOOL)destinationContainsMediaForMetadata:(nullable SPKGallerySaveMetadata *)metadata
                                  mediaType:(NSInteger)mediaType
                                destination:(SPKDownloadDestination)destination;

+ (void)recordPhotosSaveWithMetadata:(nullable SPKGallerySaveMetadata *)metadata
                           mediaType:(NSInteger)mediaType
                assetLocalIdentifier:(nullable NSString *)assetLocalIdentifier;

@end

NS_ASSUME_NONNULL_END
