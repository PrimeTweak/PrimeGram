#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// The list of usernames for the filters, with a search and letters on the side. Several can be
/// chosen.
@interface SPKGalleryUserPickerViewController : UITableViewController

- (instancetype)initWithUsernames:(NSArray<NSString *> *)usernames
                         selected:(nullable NSSet<NSString *> *)selected;

/// Called at each change.
@property (nonatomic, copy, nullable) void (^selectionChanged)(NSSet<NSString *> *selected);

@end

NS_ASSUME_NONNULL_END
