#import <UIKit/UIKit.h>

#import "../../Settings/SPKSettingsViewController.h"

NS_ASSUME_NONNULL_BEGIN

/// The settings of the Gallery: display, lock, import, delete and space used.
@interface SPKGallerySettingsViewController : SPKSettingsViewController

/// The folder of the imports.
@property (nonatomic, copy, nullable) NSString *importDestinationFolderPath;

+ (NSArray *)searchSections;

@end

NS_ASSUME_NONNULL_END
