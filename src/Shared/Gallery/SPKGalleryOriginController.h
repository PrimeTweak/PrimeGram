#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@class SPKGalleryFile;
@class SPKGallerySaveMetadata;

NS_ASSUME_NONNULL_BEGIN

@interface SPKGalleryOriginController : NSObject

+ (void)populateMetadata:(SPKGallerySaveMetadata *)metadata fromMedia:(id _Nullable)media;
+ (void)populateProfileMetadata:(SPKGallerySaveMetadata *)metadata username:(nullable NSString *)username user:(id _Nullable)user;
// Opens the post over the Gallery, so closing it comes back here. `legacyFallback` runs when
// that is not possible.
/// `onDismiss` runs when the post is closed.
+ (BOOL)openOriginalPostForGalleryFile:(SPKGalleryFile *)file
                    fromViewController:(nullable UIViewController *)presentingVC
                        legacyFallback:(nullable void (^)(void))legacyFallback
                             onDismiss:(nullable void (^)(void))onDismiss;
// Opens the profile, then says how it went. The account may have to be looked for first.
// `didLink` is YES when it was just added to the file, which shows its own message.
+ (void)openProfileForGalleryFile:(SPKGalleryFile *)file
               fromViewController:(nullable UIViewController *)presentingVC
                       completion:(nullable void (^)(BOOL success, BOOL didLink))completion;

@end

NS_ASSUME_NONNULL_END
