#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Imports files into the Gallery: chooses them, fills their details, then adds them to a
/// folder, or to none with nil.
@interface SPKGalleryImportViewController : UITableViewController

- (instancetype)initWithDestinationFolderPath:(nullable NSString *)folderPath NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithStyle:(UITableViewStyle)style NS_UNAVAILABLE;
- (instancetype)initWithNibName:(nullable NSString *)nibNameOrNil bundle:(nullable NSBundle *)nibBundleOrNil NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

@end

NS_ASSUME_NONNULL_END
