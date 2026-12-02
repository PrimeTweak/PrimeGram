#import "SPKDownloadsSettingsProvider.h"
#import <UIKit/UIKit.h>

#import "../../Shared/Downloads/SPKDownloadsSettingsViewController.h"
#import "../../Utils.h"
#import "../SPKSetting.h"
#import "../SPKTopicSettingsSupport.h"

@implementation SPKDownloadsSettingsProvider

+ (SPKSetting *)rootSetting {
    // Opens its settings, like Gallery; the history is the first row.
    SPKSetting *setting = [SPKSetting navigationCellWithTitle:@"Downloads"
                                                     subtitle:nil
                                                         icon:SPKSettingsIcon(@"download")
                                               viewController:[SPKDownloadsSettingsViewController new]];
    setting.searchKeywords = @"downloads history queue retry cancel duplicate parallel concurrent quality encoding ffmpeg audio resolution";
    setting.searchSectionsProvider = ^NSArray * {
        return [SPKDownloadsSettingsViewController searchSections];
    };
    return SPKSettingApplyIconTint(setting, [SPKUtils SPKColor_InstagramPrimaryText]);
}

@end
