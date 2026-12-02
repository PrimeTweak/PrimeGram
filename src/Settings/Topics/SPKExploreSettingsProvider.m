#import "SPKExploreSettingsProvider.h"

#import "../../Utils.h"
#import "../SPKTopicSettingsSupport.h"

@implementation SPKExploreSettingsProvider

+ (SPKSetting *)rootSetting {
    SPKSetting *hidePostsGrid = [SPKSetting switchCellWithTitle:@"Hide posts grid"
                                                           icon:SPKSettingsIcon(@"explore_grid")
                                                    defaultsKey:@"interface_hide_explore_grid"];
    hidePostsGrid.switchChangeHandler = ^(BOOL isOn) {
        SPKPreferenceSetObject(@(isOn), @"interface_hide_explore_grid");
        [[NSNotificationCenter defaultCenter] postNotificationName:SPKHideExploreGridPreferenceDidChangeNotification object:nil];
    };
    hidePostsGrid.searchKeywords = @"explore suggested grid";

    SPKSetting *squareGrid = [SPKSetting switchCellWithTitle:@"Square grid"
                                                        icon:SPKSettingsIcon(@"grid_square")
                                                 defaultsKey:@"interface_explore_square_grid"];
    squareGrid.helpText = @"Shows Explore tiles as squares instead of the taller 3:4 layout. Reopen Explore to apply.";
    squareGrid.searchKeywords = @"square grid tiles explore 3:4 ratio";

    SPKSetting *hideTrending = [SPKSetting switchCellWithTitle:@"Hide trending searches"
                                                          icon:SPKSettingsIcon(@"trending")
                                                   defaultsKey:@"interface_hide_trending_searches"
                                               requiresRestart:YES];

    SPKSetting *noRecentSearches = [SPKSetting switchCellWithTitle:@"Turn off recent searches"
                                                              icon:SPKSettingsIcon(@"search")
                                                       defaultsKey:@"general_no_recent_searches"];
    noRecentSearches.helpText = @"Hides your recent searches and stops saving new ones.";
    noRecentSearches.searchKeywords = @"hide recent searches no history log recent";

    SPKSetting *openLink = [SPKSetting switchCellWithTitle:@"Open copied link"
                                                      icon:SPKSettingsIcon(@"link")
                                               defaultsKey:@"interface_open_clipboard_link"];
    openLink.helpText = @"Long-press the Explore tab to open the Instagram link in your clipboard. Turning this on reveals Open copied username.";
    openLink.searchKeywords = @"open clipboard link url paste long press";
    openLink.reloadsTableOnSwitchChange = YES;

    SPKSetting *openUsername = [SPKSetting switchCellWithTitle:@"Open copied username"
                                                          icon:SPKSettingsIcon(@"mention")
                                                   defaultsKey:@"interface_open_clipboard_username"];
    openUsername.helpText = @"Long-press the Explore tab with a copied username, with or without the @, to open that profile. If no account matches, search opens instead.";
    openUsername.searchKeywords = @"open clipboard username handle profile paste long press";
    openUsername.hiddenProvider = ^BOOL {
        return ![SPKUtils getBoolPref:@"interface_open_clipboard_link"];
    };
    openUsername.requirementText = @"Turn on Open copied link";

    return SPKTopicNavigationSetting(@"Explore", @"compass", 24.0, @[
        SPKTopicSection(@"Grid", @[ hidePostsGrid, squareGrid ], nil),
        SPKTopicSection(@"Search", @[ hideTrending, noRecentSearches, openLink, openUsername ], nil),
    ]);
}

@end
