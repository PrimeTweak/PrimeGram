#import <Foundation/Foundation.h>

@class SPKSetting;
@class UIViewController;

/// Export backup with only the Gallery checked, for the Gallery page's Back up Gallery row.
/// The other items stay available to check.
FOUNDATION_EXPORT UIViewController *SPKDataGalleryExportViewController(void);

@interface SPKDataSettingsProvider : NSObject
+ (SPKSetting *)rootSetting;
@end
