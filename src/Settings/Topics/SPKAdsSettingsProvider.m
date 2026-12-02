#import "SPKAdsSettingsProvider.h"

#import "../../Features/General/HideMuse.h"
#import "../../Utils.h"
#import "../SPKToggleMenu.h"
#import "../SPKTopicSettingsSupport.h"

// Whatever says ads, suggested, Meta AI or Muse lives here, whichever screen shows it.
@implementation SPKAdsSettingsProvider

+ (SPKSetting *)rootSetting {
    SPKSetting *hideAds = SPKToggleMenuRowSetting(@"Hide ads", @"ads", @[
        [SPKToggleMenuItem itemWithTitle:@"Feed"
                                iconName:@"feed"
                             defaultsKey:@"general_hide_ads_feed"],
        [SPKToggleMenuItem itemWithTitle:@"Stories"
                                iconName:@"story"
                             defaultsKey:@"general_hide_ads_stories"],
        [SPKToggleMenuItem itemWithTitle:@"Reels"
                                iconName:@"reels"
                             defaultsKey:@"general_hide_ads_reels"],
        [SPKToggleMenuItem itemWithTitle:@"Explore"
                                iconName:@"explore_grid"
                             defaultsKey:@"general_hide_ads_explore"],
        [SPKToggleMenuItem itemWithTitle:@"Meta promotions"
                                iconName:@"ads"
                             defaultsKey:@"feed_hide_meta_promotions"],
        [SPKToggleMenuItem itemWithTitle:@"Reels shopping button"
                                iconName:@"shopping_bag"
                             defaultsKey:@"general_hide_reels_shopping_cta"],
    ]);
    hideAds.helpText = @"Meta promotions are Meta's ads for its own products in the feed, such as Meta Verified offers and suggested Facebook pages.";
    hideAds.searchKeywords = @"ads advertising sponsored promoted cta meta promotions verified facebook";

    SPKSetting *hideSuggestedAccounts = SPKToggleMenuRowSetting(@"Hide suggested accounts", @"users", @[
        [SPKToggleMenuItem itemWithTitle:@"Feed"
                                iconName:@"feed"
                             defaultsKey:@"general_hide_suggested_users_feed"],
        [SPKToggleMenuItem itemWithTitle:@"Stories"
                                iconName:@"story"
                             defaultsKey:@"stories_hide_suggested_accounts"],
        [SPKToggleMenuItem itemWithTitle:@"Reels"
                                iconName:@"reels"
                             defaultsKey:@"general_hide_suggested_users_reels"],
        [SPKToggleMenuItem itemWithTitle:@"Messages"
                                iconName:@"messages"
                             defaultsKey:@"general_hide_suggested_users_msgs"],
        [SPKToggleMenuItem itemWithTitle:@"Search"
                                iconName:@"search"
                             defaultsKey:@"general_hide_suggested_users_search"],
        [SPKToggleMenuItem itemWithTitle:@"Profile"
                                iconName:@"user_circle"
                             defaultsKey:@"general_hide_suggested_users_profile"],
        [SPKToggleMenuItem itemWithTitle:@"Activity"
                                iconName:@"notification"
                             defaultsKey:@"general_hide_suggested_users_activity"],
        [SPKToggleMenuItem itemWithTitle:@"Followers & following"
                                iconName:@"users"
                             defaultsKey:@"general_hide_suggested_users_follow_lists"],
        [SPKToggleMenuItem itemWithTitle:@"Subscriptions"
                                iconName:@"users"
                             defaultsKey:@"general_hide_suggested_users_subscriptions"],
    ]);
    hideSuggestedAccounts.helpText = @"Stories removes suggested accounts from the tray, and from playing past the last story.";
    hideSuggestedAccounts.searchKeywords = @"hide suggested users suggestions recommended accounts follow lists";

    SPKSetting *hideSuggestedContent = SPKToggleMenuRowSetting(@"Hide suggested content", @"carousel", @[
        [SPKToggleMenuItem itemWithTitle:@"Posts"
                                iconName:@"carousel"
                             defaultsKey:@"feed_hide_suggested_posts"],
        [SPKToggleMenuItem itemWithTitle:@"Reels"
                                iconName:@"reels"
                             defaultsKey:@"feed_hide_suggested_reels"],
        [SPKToggleMenuItem itemWithTitle:@"Threads"
                                iconName:@"threads"
                             defaultsKey:@"feed_hide_suggested_threads"],
        [SPKToggleMenuItem itemWithTitle:@"Chats"
                                iconName:@"messages"
                             defaultsKey:@"msgs_hide_suggested_chats"],
    ]);
    hideSuggestedContent.helpText = @"Posts, Reels and Threads are the suggestions mixed into the feed. Chats are the chats Instagram suggests in Messages.";
    hideSuggestedContent.searchKeywords = @"suggested posts reels threads chats feed inbox recommendations";

    SPKSetting *hideMetaAI = SPKToggleMenuRowSetting(@"Hide Meta AI", @"meta_ai", @[
        [SPKToggleMenuItem itemWithTitle:@"Messages"
                                iconName:@"messages"
                             defaultsKey:@"general_hide_meta_ai_msgs"],
        [SPKToggleMenuItem itemWithTitle:@"Explore & search"
                                iconName:@"search"
                             defaultsKey:@"general_hide_meta_ai_explore"],
        [SPKToggleMenuItem itemWithTitle:@"Comments"
                                iconName:@"comment"
                             defaultsKey:@"general_hide_meta_ai_comments"],
        [SPKToggleMenuItem itemWithTitle:@"Creation tools"
                                iconName:@"photo"
                             defaultsKey:@"general_hide_meta_ai_creation"],
        [SPKToggleMenuItem itemWithTitle:@"Everywhere else"
                                iconName:@"app"
                             defaultsKey:@"general_hide_meta_ai_global"],
    ]);
    hideMetaAI.helpText = @"Messages covers the inbox, composer, recipients, themes and message menus. "
                          @"Everywhere else removes generic Meta AI buttons, placeholders and branded entry points.";
    hideMetaAI.searchKeywords = @"ai assistant llama global ai chrome direct";

    // Muse is regional and absent from older builds: each item, and the row, hide
    // where Instagram does not have it.
    SPKToggleMenuItem *museShareSheet = [SPKToggleMenuItem itemWithTitle:@"Share sheet"
                                                                iconName:@"share"
                                                             defaultsKey:@"general_hide_muse_share_sheet"];
    museShareSheet.hiddenProvider = ^BOOL {
        return !SPKHideMuseShareSheetIsAvailable();
    };
    SPKToggleMenuItem *museProfileButton = [SPKToggleMenuItem itemWithTitle:@"Profile button"
                                                                   iconName:@"user_circle"
                                                                defaultsKey:@"general_hide_muse_profile_button"];
    museProfileButton.hiddenProvider = ^BOOL {
        return !SPKHideMuseProfileButtonIsAvailable();
    };
    SPKSetting *hideMuse = SPKToggleMenuRowSetting(@"Hide Muse", @"muse", @[ museShareSheet, museProfileButton ]);
    hideMuse.helpText = @"Share sheet removes the Muse destination, so the options after it move back into view. Profile button removes the Muse button next to your profile's menu.";
    hideMuse.searchKeywords = @"muse hatch ai app share sheet profile button";
    hideMuse.hiddenProvider = ^BOOL {
        return !SPKHideMuseShareSheetIsAvailable() && !SPKHideMuseProfileButtonIsAvailable();
    };

    return SPKTopicNavigationSetting(@"Ads & suggestions", @"ads", 24.0, @[
        SPKTopicSection(@"", @[ hideAds, hideSuggestedAccounts, hideSuggestedContent, hideMetaAI, hideMuse ], nil),
    ]);
}

@end
