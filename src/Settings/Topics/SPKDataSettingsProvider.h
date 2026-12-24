#import <Foundation/Foundation.h>

@class SPKSetting;
@class UIViewController;

/// The backup page with only the Gallery checked.
FOUNDATION_EXPORT UIViewController *SPKDataGalleryExportViewController(void);

@interface SPKDataSettingsProvider : NSObject
+ (SPKSetting *)rootSetting;
@end
