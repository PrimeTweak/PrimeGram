#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SPKGalleryViewController : UIViewController

+ (void)presentGallery;

/// A Gallery that opens with filters, which can still be changed. Empty means everything.
/// `title` replaces "Gallery"; nil keeps it.
+ (instancetype)galleryFilteredToSources:(nullable NSSet<NSNumber *> *)sources
                               usernames:(nullable NSSet<NSString *> *)usernames
                                   title:(nullable NSString *)title;

/// Opens a folder, or none with nil.
- (instancetype)initWithFolderPath:(nullable NSString *)folderPath;

@end

NS_ASSUME_NONNULL_END
