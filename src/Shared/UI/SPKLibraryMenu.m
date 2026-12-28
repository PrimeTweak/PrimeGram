#import "SPKLibraryMenu.h"

#import "../../AssetUtils.h"
#import "../../Features/Messages/DeletedMessagesLog/SPKDeletedMessagesViewController.h"
#import "../../Features/Profile/ProfileAnalyzer/SPKProfileAnalyzerViewController.h"
#import "../Downloads/SPKDownloadService.h"
#import "../Gallery/SPKGalleryViewController.h"

UIAction *SPKMenuAction(NSString *title, NSString *iconName, void (^handler)(void)) {
    return [UIAction actionWithTitle:title
                               image:[SPKAssetUtils menuIconNamed:iconName]
                          identifier:nil
                             handler:^(__unused UIAction *action) {
                                 handler();
                             }];
}

NSArray<UIAction *> *SPKLibraryMenuActions(void) {
    return @[
        SPKMenuAction(@"Gallery", @"sparkle_gallery", ^{
            [SPKGalleryViewController presentGallery];
        }),
        SPKMenuAction(@"Downloads", @"download", ^{
            [SPKDownloadService presentDownloadsHistorySheet];
        }),
        SPKMenuAction(@"Deleted messages", @"channels", ^{
            [SPKDeletedMessagesViewController presentFromViewController:nil];
        }),
        SPKMenuAction(@"Profile analyzer", @"profile_analyzer", ^{
            [SPKProfileAnalyzerViewController presentFromTop];
        }),
    ];
}
