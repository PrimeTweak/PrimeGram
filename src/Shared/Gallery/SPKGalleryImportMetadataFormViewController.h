#import <UIKit/UIKit.h>

#import "SPKGalleryFile.h"  // for the types

@class SPKGallerySaveMetadata;

NS_ASSUME_NONNULL_BEGIN

/// The details of an imported file. Changes the given object.
@interface SPKGalleryImportMetadataFormViewController : UITableViewController

@property (nonatomic, strong) SPKGallerySaveMetadata *metadata;
@property (nonatomic, copy, nullable) NSString *footerStemExplanation;

/// The preview at the top; none for the shared details.
@property (nonatomic, strong, nullable) UIImage *previewThumbnail;
@property (nonatomic, copy, nullable) NSString *previewFilename;
@property (nonatomic, copy, nullable) NSString *previewSubtitle;
/// The file, to show it larger.
@property (nonatomic, strong, nullable) NSURL *previewFileURL;
/// Given by the caller, since the extension can be wrong for a sound.
@property (nonatomic) SPKGalleryMediaType previewMediaType;

/// YES once something was changed: the shared details no longer apply.
@property (nonatomic, readonly) BOOL didModifyMetadata;

@end

NS_ASSUME_NONNULL_END
