#import "SPKExploreSettingsProvider.h"

#import "../../Utils.h"
#import "../SPKTopicSettingsSupport.h"
#import "SPKExplorePicture.h"

@implementation SPKExploreSettingsProvider

+ (SPKSetting *)rootSetting {
    SPKSetting *postsGrid = SPKVisibleSwitchSetting(@"Posts grid", @"explore_grid", @"interface_hide_explore_grid", @"hide posts grid explore suggested");
    // The grid already on screen follows.
    postsGrid.action = ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:SPKHideExploreGridPreferenceDidChangeNotification object:nil];
    };

    SPKSetting *squareGrid = [SPKSetting switchCellWithTitle:@"Square grid"
                                                        icon:SPKSettingsIcon(@"grid_square")
                                                 defaultsKey:@"interface_explore_square_grid"];
    squareGrid.helpText = @"Shows Explore tiles as squares instead of the taller 3:4 layout. Reopen Explore to apply.";
    squareGrid.searchKeywords = @"square grid tiles explore 3:4 ratio";

    SPKSetting *trendingSearches = SPKVisibleSwitchSetting(@"Trending searches", @"trending", @"interface_hide_trending_searches", @"hide trending searches");
    trendingSearches.requiresRestart = YES;

    SPKSetting *recentSearches = SPKVisibleSwitchSetting(@"Recent searches", @"search", @"general_no_recent_searches", @"turn off hide recent searches no history log recent");
    recentSearches.helpText = @"Off hides your recent searches and stops saving new ones.";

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

    SPKExplorePictureRows *shown = [SPKExplorePictureRows new];
    shown.postsGrid = postsGrid;
    shown.squareGrid = squareGrid;
    shown.trendingSearches = trendingSearches;
    shown.recentSearches = recentSearches;
    // A second way to a switch of Ads & suggestions.
    shown.metaAI = SPKVisibleSwitchSetting(@"Meta AI", @"meta_ai", @"general_hide_meta_ai_explore", nil);
    shown.metaAI.helpText = @"Off removes Meta AI from Explore and search.";

    return SPKTopicNavigationSetting(@"Explore", @"compass", 24.0, @[
        SPKTopicPictureSection(@[ postsGrid, squareGrid, trendingSearches, recentSearches ], @[ shown.metaAI ],
                               ^SPKSettingsPictureView * {
                                   return [[SPKExplorePicture alloc] initWithRows:shown];
                               }),
        SPKTopicSection(@"Copied links", @[ openLink, openUsername ], nil),
    ]);
}

@end
