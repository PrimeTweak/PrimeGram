#import "SPKExploreSettingsProvider.h"

#import "../../Utils.h"
#import "../SPKTopicSettingsSupport.h"
#import "SPKExplorePicture.h"

@implementation SPKExploreSettingsProvider

+ (SPKSetting *)rootSetting {
    SPKSetting *postsGrid = SPKVisibleSwitchSetting(@"Posts grid", @"explore_grid", @"interface_hide_explore_grid", @"hide posts grid explore suggested");
    postsGrid.helpText = @"Shows the grid of posts and reels in Explore.";
    // The open grid updates right away.
    postsGrid.action = ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:SPKHideExploreGridPreferenceDidChangeNotification object:nil];
    };

    SPKSetting *squareGrid = [SPKSetting switchCellWithTitle:@"Square grid"
                                                        icon:SPKSettingsIcon(@"grid_square")
                                                 defaultsKey:@"interface_explore_square_grid"];
    squareGrid.helpText = @"Shows square tiles instead of tall ones. Reopen Explore to see it.";
    SPKSettingApplyState(squareGrid, @"Reopen Explore to see it", @"Reopen Explore to see it");
    squareGrid.searchKeywords = @"square grid tiles explore 3:4 ratio";

    SPKSetting *trendingSearches = SPKVisibleSwitchSetting(@"Trending searches", @"trending", @"interface_hide_trending_searches", @"hide trending searches");
    trendingSearches.helpText = @"Shows the row of suggestions at the top of Explore.";
    trendingSearches.requiresRestart = YES;

    SPKSetting *recentSearches = SPKVisibleSwitchSetting(@"Recent searches", @"search", @"general_no_recent_searches", @"turn off hide recent searches no history log recent");
    recentSearches.helpText = @"Keeps your searches and shows them in search.";

    SPKExplorePictureRows *shown = [SPKExplorePictureRows new];
    shown.postsGrid = postsGrid;
    shown.squareGrid = squareGrid;
    shown.trendingSearches = trendingSearches;
    shown.recentSearches = recentSearches;
    // The same switch as on Ads & suggestions.
    shown.metaAI = SPKVisibleSwitchSetting(@"Meta AI", @"meta_ai", @"general_hide_meta_ai_explore", nil);
    shown.metaAI.helpText = @"Shows Meta AI in Explore and search.";

    return SPKTopicNavigationSetting(@"Explore", @"compass", 24.0, @[
        SPKTopicPictureSection(@[ postsGrid, squareGrid, trendingSearches, recentSearches ], @[ shown.metaAI ],
                               ^SPKSettingsPictureView * {
                                   return [[SPKExplorePicture alloc] initWithRows:shown];
                               }),
    ]);
}

@end
