#import <Foundation/Foundation.h>

@class SPKSetting;

/// The row that backs up the Gallery: the panel of Export backup, with only the Gallery checked.
FOUNDATION_EXPORT SPKSetting *SPKGalleryBackupSetting(void);

@interface SPKDataSettingsProvider : NSObject
+ (SPKSetting *)rootSetting;
@end
