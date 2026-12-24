#import <Foundation/Foundation.h>

@class SPKSetting;

/// Turns parts of the tweak off for the next launch, to find the one that causes a problem.
/// Test builds only.
@interface SPKHookBisectSettingsProvider : NSObject
+ (SPKSetting *)rootSetting;
@end
