#import "SPKGallerySettingsProvider.h"
#import "../SPKSetting.h"
#import "../SPKTopicSettingsSupport.h"

#import "../../Shared/Gallery/SPKGallerySettingsViewController.h"
#import "../../Shared/Gallery/SPKGalleryViewController.h"
#import "../../Utils.h"

@implementation SPKGallerySettingsProvider

+ (SPKSetting *)rootSetting {
    // The Gallery's own settings, with a row at the top to open it.
    SPKSetting *page = [SPKSetting navigationCellWithTitle:@"Gallery"
                                                  subtitle:nil
                                                      icon:SPKSettingsIcon(@"sparkle_gallery")
                                            viewController:[[SPKGallerySettingsViewController alloc] init]];
    page.searchSectionsProvider = ^NSArray * {
        return [SPKGallerySettingsViewController searchSections];
    };
    return page;
}

@end
