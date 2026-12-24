#import <UIKit/UIKit.h>

#import "SPKGalleryFile.h"
#import "SPKGallerySaveMetadata.h"

NS_ASSUME_NONNULL_BEGIN

/// Reads a backup of Regram, as a folder or a zip, to add its files to the Gallery.
@interface SPKRegramImporter : NSObject

/// The files of the backup, or nil when it is not one. Slow, so away from the screen.
+ (nullable NSArray<NSDictionary *> *)vaultRowsFromPickedURL:(NSURL *)url;

/// The file.
+ (nullable NSString *)filePathForRow:(NSDictionary *)row;

/// Its details.
+ (SPKGallerySaveMetadata *)metadataForRow:(NSDictionary *)row;

/// Photo, video or sound.
+ (SPKGalleryMediaType)mediaTypeForRow:(NSDictionary *)row;

/// YES when it was a favorite.
+ (BOOL)isFavoriteRow:(NSDictionary *)row;

@end

NS_ASSUME_NONNULL_END
