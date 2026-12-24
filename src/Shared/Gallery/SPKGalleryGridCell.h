#import <UIKit/UIKit.h>

@class SPKGalleryFile;

NS_ASSUME_NONNULL_BEGIN

@interface SPKGalleryGridCell : UICollectionViewCell

- (void)configureWithGalleryFile:(SPKGalleryFile *)file
                   selectionMode:(BOOL)selectionMode
                        selected:(BOOL)selected;

/// Shows the source at the top and the username at the bottom. The username needs large tiles.
- (void)configureWithGalleryFile:(SPKGalleryFile *)file
                   selectionMode:(BOOL)selectionMode
                        selected:(BOOL)selected
                     showsSource:(BOOL)showsSource
                   showsUsername:(BOOL)showsUsername;

- (void)configureWithGalleryFile:(SPKGalleryFile *)file
                   selectionMode:(BOOL)selectionMode
                        selected:(BOOL)selected
                     showsSource:(BOOL)showsSource
                   showsUsername:(BOOL)showsUsername
                      folderName:(nullable NSString *)folderName;

- (void)setSelectionMode:(BOOL)selectionMode selected:(BOOL)selected animated:(BOOL)animated;

@end

NS_ASSUME_NONNULL_END
