#import "SPKAdsSettingsProvider.h"

#import "../../Utils.h"
#import "../SPKTopicSettingsSupport.h"

// Ads, suggestions, Meta AI and Muse, on every screen.
@implementation SPKAdsSettingsProvider

+ (SPKSetting *)adsSetting {
    SPKSetting *ads = SPKGroupSetting(@"Ads", @"ads", SPKGroupWordingThings, @[
        SPKVisibleSwitchSetting(@"Feed", @"feed", @"general_hide_ads_feed", nil),
        SPKVisibleSwitchSetting(@"Stories", @"story", @"general_hide_ads_stories", nil),
        SPKVisibleSwitchSetting(@"Reels", @"reels", @"general_hide_ads_reels", nil),
        SPKVisibleSwitchSetting(@"Explore", @"explore_grid", @"general_hide_ads_explore", nil),
        SPKVisibleSwitchSetting(@"Meta promotions", @"ads", @"feed_hide_meta_promotions", @"verified facebook"),
        SPKVisibleSwitchSetting(@"Reels shopping button", @"shopping_bag", @"general_hide_reels_shopping_cta", @"cta shop")
    ]);
    ads.helpText = @"Meta promotions are Meta's ads for its own products in the feed, such as Meta Verified offers and suggested Facebook pages.";
    ads.searchKeywords = @"hide ads advertising sponsored promoted";
    return ads;
}

+ (SPKSetting *)suggestedAccountsSetting {
    SPKSetting *accounts = SPKGroupSetting(@"Suggested accounts", @"users", SPKGroupWordingPlaces, @[
        SPKVisibleSwitchSetting(@"Feed", @"feed", @"general_hide_suggested_users_feed", nil),
        SPKVisibleSwitchSetting(@"Stories", @"story", @"stories_hide_suggested_accounts", nil),
        SPKVisibleSwitchSetting(@"Reels", @"reels", @"general_hide_suggested_users_reels", nil),
        SPKVisibleSwitchSetting(@"Messages", @"messages", @"general_hide_suggested_users_msgs", nil),
        SPKVisibleSwitchSetting(@"Search", @"search", @"general_hide_suggested_users_search", nil),
        SPKVisibleSwitchSetting(@"Profile", @"user_circle", @"general_hide_suggested_users_profile", nil),
        SPKVisibleSwitchSetting(@"Activity", @"heart", @"general_hide_suggested_users_activity", @"notifications"),
        SPKVisibleSwitchSetting(@"Followers & following", @"users", @"general_hide_suggested_users_follow_lists", @"follow lists"),
        SPKVisibleSwitchSetting(@"Subscriptions", @"star", @"general_hide_suggested_users_subscriptions", nil)
    ]);
    accounts.helpText = @"Stories removes suggested accounts from the tray, and from playing past the last story.";
    accounts.searchKeywords = @"hide suggested users suggestions recommended accounts";
    return accounts;
}

+ (SPKSetting *)suggestedContentSetting {
    SPKSetting *content = SPKGroupSetting(@"Suggested content", @"carousel", SPKGroupWordingThings, @[
        SPKVisibleSwitchSetting(@"Posts", @"photo", @"feed_hide_suggested_posts", nil),
        SPKVisibleSwitchSetting(@"Reels", @"reels", @"feed_hide_suggested_reels", nil),
        SPKVisibleSwitchSetting(@"Threads", @"threads", @"feed_hide_suggested_threads", nil),
        SPKVisibleSwitchSetting(@"Chats", @"messages", @"msgs_hide_suggested_chats", nil)
    ]);
    content.helpText = @"Posts, Reels and Threads are the suggestions mixed into the feed. Chats are the chats Instagram suggests in Messages.";
    content.searchKeywords = @"hide suggested posts reels threads chats feed inbox recommendations";
    return content;
}

+ (SPKSetting *)metaAISetting {
    SPKSetting *metaAI = SPKGroupSetting(@"Meta AI", @"meta_ai", SPKGroupWordingPlaces, @[
        SPKVisibleSwitchSetting(@"Messages", @"messages", @"general_hide_meta_ai_msgs", nil),
        SPKVisibleSwitchSetting(@"Explore & search", @"search", @"general_hide_meta_ai_explore", nil),
        SPKVisibleSwitchSetting(@"Comments", @"comment", @"general_hide_meta_ai_comments", nil),
        SPKVisibleSwitchSetting(@"Creation tools", @"camera", @"general_hide_meta_ai_creation", nil),
        SPKVisibleSwitchSetting(@"Other screens", @"app", @"general_hide_meta_ai_global", @"everywhere else global")
    ]);
    metaAI.helpText = @"Messages covers the inbox, the message box, recipients, themes and message menus. Other screens covers the Meta AI buttons and texts found anywhere else.";
    metaAI.searchKeywords = @"hide ai assistant llama global direct";
    return metaAI;
}

+ (SPKSetting *)museSetting {
    SPKSetting *muse = SPKGroupSetting(@"Muse", @"muse", SPKGroupWordingThings, @[
        SPKVisibleSwitchSetting(@"Share sheet", @"share", @"general_hide_muse_share_sheet", nil),
        SPKVisibleSwitchSetting(@"Profile button", @"user_circle", @"general_hide_muse_profile_button", nil)
    ]);
    muse.helpText = @"Share sheet is the Muse destination; without it, the options after it move back into view. Profile button is the Muse button next to your profile's menu.";
    muse.searchKeywords = @"hide hatch ai app";
    return muse;
}

+ (SPKSetting *)rootSetting {
    return SPKTopicNavigationSetting(@"Ads & suggestions", @"ads", 24.0, @[
        SPKTopicSection(@"", @[ [self adsSetting], [self suggestedAccountsSetting], [self suggestedContentSetting], [self metaAISetting], [self museSetting] ], nil),
    ]);
}

@end
