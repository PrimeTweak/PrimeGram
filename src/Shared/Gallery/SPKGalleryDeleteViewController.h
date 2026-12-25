#import "../../Settings/SPKSettingsViewController.h"

NS_ASSUME_NONNULL_BEGIN

/// Deletes the files of one type, one source or one person, or every file. A row shows how many
/// files it has and their size, and asks before it deletes them.
@interface SPKGalleryDeleteViewController : SPKSettingsViewController

@property (nonatomic, copy, nullable) void (^onDidDelete)(void);

@end

NS_ASSUME_NONNULL_END
