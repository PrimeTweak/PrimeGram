#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#import "../Gallery/SPKGalleryFile.h"

@class SPKTrimResult;
@class SPKNotificationPillView;
@class SPKGallerySaveMetadata;

NS_ASSUME_NONNULL_BEGIN

/// Saves the file, then says how it went.
typedef void (^SPKTrimStoreCompletion)(BOOL ok, NSString *_Nullable message);
typedef void (^SPKTrimStoreBlock)(NSURL *renderedURL, SPKTrimStoreCompletion done);

/// Saves the result in the Gallery. With `originFile`, asks to replace it or to make a copy, if
/// that option is on.
@interface SPKTrimSaveCoordinator : NSObject

+ (void)saveResult:(SPKTrimResult *)result
        originFile:(nullable SPKGalleryFile *)originFile
    fallbackSource:(SPKGallerySource)fallbackSource
        folderPath:(nullable NSString *)folderPath
         presenter:(nullable UIViewController *)presenter
        completion:(nullable void (^)(BOOL didChange))completion;

/// Same for a photo.
+ (void)saveEditedImage:(UIImage *)image
             originFile:(nullable SPKGalleryFile *)originFile
         fallbackSource:(SPKGallerySource)fallbackSource
             folderPath:(nullable NSString *)folderPath
              presenter:(nullable UIViewController *)presenter
             completion:(nullable void (^)(BOOL didChange))completion;

/// Saves a photo elsewhere: Photos, Gallery, share or copy.
+ (void)routeEditedImage:(UIImage *)image
           toDestination:(NSString *)destination
                metadata:(nullable SPKGallerySaveMetadata *)metadata
               presenter:(nullable UIViewController *)presenter
              completion:(nullable void (^)(BOOL ok))completion;

/// Makes the file with a progress message, then gives it to `store`. `existingPill` continues a
/// message; `onSuccessTap` is what a tap on it does at the end.
+ (void)renderResult:(SPKTrimResult *)result
       progressTitle:(nullable NSString *)progressTitle
        existingPill:(nullable SPKNotificationPillView *)existingPill
               store:(SPKTrimStoreBlock)store
        onSuccessTap:(nullable void (^)(void))onSuccessTap
          completion:(nullable void (^)(BOOL ok))completion;

/// Makes the file and saves it where it was asked. `metadata` gives its name. `presenter` is
/// needed to share.
+ (void)routeResult:(SPKTrimResult *)result
      toDestination:(NSString *)destination
           metadata:(nullable SPKGallerySaveMetadata *)metadata
          presenter:(nullable UIViewController *)presenter
       existingPill:(nullable SPKNotificationPillView *)existingPill
         completion:(nullable void (^)(BOOL ok))completion;

/// Asks before cancelling.
+ (void)confirmCancelThen:(void (^)(void))onConfirm;

@end

NS_ASSUME_NONNULL_END
