#import "SPKProfileAnalyzerSettingsProvider.h"
#import <UIKit/UIKit.h>

#import "../../Features/Profile/ProfileAnalyzer/SPKProfileAnalyzerViewController.h"
#import "../../Utils.h"
#import "../SPKSetting.h"
#import "../SPKTopicSettingsSupport.h"

@implementation SPKProfileAnalyzerSettingsProvider

+ (SPKSetting *)rootSetting {
    // Opens the analyzer directly. Its settings are inside.
    SPKSetting *setting = [SPKSetting navigationCellWithTitle:@"Profile analyzer"
                                                     subtitle:nil
                                                         icon:SPKSettingsIcon(@"profile_analyzer")
                                               viewController:[SPKProfileAnalyzerViewController new]];
    setting.searchKeywords = @"profile analyzer followers following mutual unfollow tracker visited stalkers";
    return SPKSettingApplyIconTint(setting, [SPKUtils SPKColor_InstagramPrimaryText]);
}

@end
