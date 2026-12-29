#import "SPKAdsSettingsProvider.h"

#import "../../Utils.h"
#import "../SPKTopicSettingsSupport.h"

// Ads, suggestions, Meta AI and Muse, on every screen.
@implementation SPKAdsSettingsProvider

+ (SPKSetting *)adsSetting {
    SPKSetting *metaPromotions = SPKVisibleSwitchSetting(@"Meta promotions", @"ads", @"feed_hide_meta_promotions", @"verified facebook");
    metaPromotions.helpText = @"Shows the ads for Meta's own products.";
    SPKSetting *shoppingButton = SPKVisibleSwitchSetting(@"Shopping button", @"shopping_bag", @"general_hide_reels_shopping_cta", @"reels cta shop");
    shoppingButton.helpText = @"Shows the shopping button Instagram adds to a reel.";
    SPKSetting *ads = SPKGroupSetting(@"Ads", @"ads", SPKGroupWordingThings, @[
        SPKVisibleSwitchSetting(@"Feed", @"feed", @"general_hide_ads_feed", nil),
        SPKVisibleSwitchSetting(@"Stories", @"story", @"general_hide_ads_stories", nil),
        SPKVisibleSwitchSetting(@"Reels", @"reels", @"general_hide_ads_reels", nil),
        SPKVisibleSwitchSetting(@"Explore", @"explore_grid", @"general_hide_ads_explore", nil),
        metaPromotions,
        shoppingButton
    ]);
    ads.helpText = @"Shows ads in these places.";
    ads.searchKeywords = @"hide ads advertising sponsored promoted";
    return ads;
}

+ (SPKSetting *)suggestedAccountsSetting {
    SPKSetting *stories = SPKVisibleSwitchSetting(@"Stories", @"story", @"stories_hide_suggested_accounts", nil);
    stories.helpText = @"Shows suggested accounts in the tray and after the last story.";
    SPKSetting *accounts = SPKGroupSetting(@"Suggested accounts", @"users", SPKGroupWordingPlaces, @[
        SPKVisibleSwitchSetting(@"Feed", @"feed", @"general_hide_suggested_users_feed", nil),
        stories,
        SPKVisibleSwitchSetting(@"Reels", @"reels", @"general_hide_suggested_users_reels", nil),
        SPKVisibleSwitchSetting(@"Messages", @"messages", @"general_hide_suggested_users_msgs", nil),
        SPKVisibleSwitchSetting(@"Search", @"search", @"general_hide_suggested_users_search", nil),
        SPKVisibleSwitchSetting(@"Profile", @"user_circle", @"general_hide_suggested_users_profile", nil),
        SPKVisibleSwitchSetting(@"Activity", @"heart", @"general_hide_suggested_users_activity", @"notifications"),
        SPKVisibleSwitchSetting(@"Followers & following", @"users", @"general_hide_suggested_users_follow_lists", @"follow lists"),
        SPKVisibleSwitchSetting(@"Subscriptions", @"star", @"general_hide_suggested_users_subscriptions", nil)
    ]);
    accounts.helpText = @"Shows the accounts Instagram suggests you follow.";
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
    content.helpText = @"Shows what Instagram suggests: posts, reels and threads in the feed, chats in Messages.";
    content.searchKeywords = @"hide suggested posts reels threads chats channels feed inbox recommendations";
    return content;
}

+ (SPKSetting *)metaAISetting {
    SPKSetting *messages = SPKVisibleSwitchSetting(@"Messages", @"messages", @"general_hide_meta_ai_msgs", nil);
    messages.helpText = @"Shows Meta AI in the inbox, the message box and the menus.";
    SPKSetting *otherScreens = SPKVisibleSwitchSetting(@"Other screens", @"app", @"general_hide_meta_ai_global", @"everywhere else global");
    otherScreens.helpText = @"Shows the Meta AI buttons everywhere else.";
    SPKSetting *metaAI = SPKGroupSetting(@"Meta AI", @"meta_ai", SPKGroupWordingPlaces, @[
        messages,
        SPKVisibleSwitchSetting(@"Explore & search", @"search", @"general_hide_meta_ai_explore", nil),
        SPKVisibleSwitchSetting(@"Comments", @"comment", @"general_hide_meta_ai_comments", nil),
        SPKVisibleSwitchSetting(@"Creation tools", @"camera", @"general_hide_meta_ai_creation", nil),
        otherScreens
    ]);
    metaAI.helpText = @"Shows Meta AI, Instagram's assistant.";
    metaAI.searchKeywords = @"hide ai assistant llama global direct";
    return metaAI;
}

+ (SPKSetting *)museSetting {
    SPKSetting *muse = SPKGroupSetting(@"Muse", @"muse", SPKGroupWordingThings, @[
        SPKVisibleSwitchSetting(@"Share sheet", @"share", @"general_hide_muse_share_sheet", nil),
        SPKVisibleSwitchSetting(@"Profile button", @"user_circle", @"general_hide_muse_profile_button", nil)
    ]);
    muse.helpText = @"Shows the buttons that lead to Muse, Instagram's AI app.";
    muse.searchKeywords = @"hide hatch ai app";
    return muse;
}

+ (SPKSetting *)rootSetting {
    return SPKTopicNavigationSetting(@"Ads & suggestions", @"ads", 24.0, @[
        SPKTopicSection(@"", @[ [self adsSetting], [self suggestedAccountsSetting], [self suggestedContentSetting], [self metaAISetting], [self museSetting] ], nil),
    ]);
}

@end
