#import <UIKit/UIKit.h>

@class SPKGalleryFile;

NS_ASSUME_NONNULL_BEGIN

/// The details of a file: name, username, date and account can be changed. The link is copied
/// by a tap.
@interface SPKGalleryFileDetailsViewController : UITableViewController

- (instancetype)initWithFile:(SPKGalleryFile *)file;

/// Called after a change.
@property (nonatomic, copy, nullable) void (^onSaved)(void);

@end

NS_ASSUME_NONNULL_END
