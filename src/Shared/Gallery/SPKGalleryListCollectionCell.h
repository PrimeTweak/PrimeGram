#import <UIKit/UIKit.h>

@class SPKGalleryFile;

NS_ASSUME_NONNULL_BEGIN

/// A row of the list.
@interface SPKGalleryListCollectionCell : UICollectionViewCell

- (void)configureWithGalleryFile:(SPKGalleryFile *)file
                   selectionMode:(BOOL)selectionMode
                        selected:(BOOL)selected;

- (void)setSelectionMode:(BOOL)selectionMode selected:(BOOL)selected animated:(BOOL)animated;

/// Shows the folder, for a search in every folder. nil hides it.
- (void)setFolderContextName:(nullable NSString *)folderName;

/// The menu of the row. nil removes it.
- (void)setMoreActionsMenu:(nullable UIMenu *)menu;

@end

NS_ASSUME_NONNULL_END
