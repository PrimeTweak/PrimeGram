#import "SPKFeedSettingsProvider.h"

#import "../../Shared/ActionButton/SPKActionButtonConfiguration.h"
#import "../../Shared/Stories/SPKStoryContext.h"
#import "../../Utils.h"
#import "../SPKToggleMenu.h"
#import "../SPKTopicSettingsSupport.h"
#import "SPKFeedPicture.h"

static NSString *const kSPKFeedActionButtonEnabledKey = @"feed_action_btn";

// A switch named after what it shows, over a preference that hides it. The old wording
// stays in the keywords, so a search for "hide" still finds it.
static SPKSetting *SPKFeedVisibleSwitch(NSString *title, NSString *iconName, NSString *hidingKey, NSString *keywords) {
    SPKSetting *row = [SPKSetting switchCellWithTitle:title icon:SPKSettingsIcon(iconName) defaultsKey:hidingKey];
    row.invertsSwitchValue = YES;
    row.searchKeywords = keywords;
    return row;
}

@implementation SPKFeedSettingsProvider

// The rows drawn by the picture. Those of another page (Ads & suggestions, Sharing & links,
// Privacy) are a second way to the same preference; search and counts leave them to that page.
+ (SPKFeedPictureRows *)pictureRowsWithActionButton:(SPKSetting *)actionButtonPage {
    SPKFeedPictureRows *rows = [SPKFeedPictureRows new];

    rows.defaultFeed = SPKSettingApplySelectedMenuIcon([SPKSetting menuCellWithTitle:@"Default feed" icon:SPKSettingsIcon(@"feed") menu:SPKMainFeedModeMenu()],
                                                       SPKSettingsIcon(@"feed"));
    rows.defaultFeed.helpText = @"Following is the chronological feed of accounts you follow — Instagram keeps labelling the tab \"For you\".";
    rows.defaultFeed.searchKeywords = @"following chronological algorithm for you main feed";

    rows.storiesTray = SPKFeedVisibleSwitch(@"Stories tray", @"story", @"feed_hide_stories_tray", @"hide feed elements stories tray bar top");
    rows.storiesTray.helpText = @"Off removes the row of stories at the top of the feed.";
    rows.grayWatched = [SPKSetting switchCellWithTitle:@"Gray out watched stories"
                                                  icon:SPKSettingsIcon(@"circle")
                                           defaultsKey:@"stories_manual_seen_keep_local"];
    rows.grayWatched.helpText = @"Watched stories turn gray and move to the end of the tray without sending a seen receipt. The eye button still marks them seen.";
    // Does nothing while stories are marked seen as usual.
    rows.grayWatched.hiddenProvider = ^BOOL {
        return !SPKStoryManualSeenEnabled();
    };

    rows.posts = SPKFeedVisibleSwitch(@"Posts", @"feed", @"feed_hide_entire_feed", @"hide entire feed posts");
    rows.posts.helpText = @"Off hides every post and leaves only the feed header.";
    rows.tapToPlay = [SPKSetting switchCellWithTitle:@"Tap to play videos"
                                                icon:SPKSettingsIcon(@"autoplay_off")
                                         defaultsKey:@"feed_disable_autoplay"
                                     requiresRestart:YES];
    rows.tapToPlay.helpText = @"Videos wait for a tap instead of starting on their own. Takes effect after a restart.";
    rows.holdFullScreen = [SPKSetting switchCellWithTitle:@"Hold to open full screen"
                                                     icon:SPKSettingsIcon(@"expand")
                                              defaultsKey:@"feed_long_press_expand"];
    rows.holdFullScreen.helpText = @"Long-press any feed photo or video to open it full screen.";
    rows.holdFullScreen.searchKeywords = @"long press to expand full screen viewer";

    NSString *countKeywords = @"hide like comment repost reshare count metrics likes comments reposts shares";
    rows.likeCount = SPKFeedVisibleSwitch(@"Like count", @"poll", @"feed_hide_like_count", countKeywords);
    rows.commentCount = SPKFeedVisibleSwitch(@"Comment count", @"comment", @"feed_hide_comment_count", countKeywords);
    rows.repostCount = SPKFeedVisibleSwitch(@"Repost count", @"poll", @"feed_hide_repost_count", countKeywords);
    rows.shareCount = SPKFeedVisibleSwitch(@"Share count", @"shares", @"feed_hide_reshare_count", countKeywords);
    rows.repostButton = SPKFeedVisibleSwitch(@"Repost button", @"repost", @"feed_hide_repost_btn", @"hide repost button");
    rows.repostButton.requiresRestart = YES;
    rows.holdSend = [SPKSetting switchCellWithTitle:@"Hold Send to copy link"
                                               icon:SPKSettingsIcon(@"link")
                                        defaultsKey:@"general_hold_send_copy_link"];
    rows.holdSend.helpText = @"Long-press the send or share button to get the post link.";

    rows.actionButton = [SPKSetting switchCellWithTitle:@"Action button"
                                                   icon:SPKSettingsIcon(@"action")
                                            defaultsKey:kSPKFeedActionButtonEnabledKey];
    rows.actionButton.helpText = @"Tap runs the default action. Long-press opens the full action menu.";
    rows.actionButtonSettings = [SPKSetting navigationCellWithTitle:@"Settings"
                                                           subtitle:nil
                                                               icon:SPKSettingsIcon(@"slider")
                                                        navSections:actionButtonPage.navSections];
    rows.actionButtonSettings.userInfo = @{@"pageTitle" : actionButtonPage.title};

    rows.ads = SPKFeedVisibleSwitch(@"Ads", @"ads", @"general_hide_ads_feed", nil);
    rows.suggestedAccounts = SPKFeedVisibleSwitch(@"Suggested accounts", @"users", @"general_hide_suggested_users_feed", nil);
    return rows;
}

+ (SPKSetting *)rootSetting {
    SPKSetting *showActionButton = [SPKSetting switchCellWithTitle:@"Show action button"
                                                              icon:SPKSettingsIcon(@"action")
                                                       defaultsKey:kSPKFeedActionButtonEnabledKey];
    // Same wording as the Messages master toggle — the six action-button pages
    // share one gesture template, so the sheets must read identically everywhere.
    showActionButton.helpText = @"Tap runs the default action. Long-press opens the full action menu.";
    SPKSetting *actionButton = SPKActionButtonRowSetting(kSPKFeedActionButtonEnabledKey, @[
        showActionButton,
        SPKActionButtonDefaultActionNavigationSetting(SPKActionButtonSourceFeed),
        SPKActionButtonConfigurationNavigationSetting(SPKActionButtonSourceFeed, @"Feed", SPKActionButtonSupportedActionsForSource(SPKActionButtonSourceFeed), SPKActionButtonDefaultSectionsForSource(SPKActionButtonSourceFeed)),
    ]);

    SPKSetting *confirmations = SPKToggleMenuRowSetting(@"Confirmations", @"circle_check", @[
        [SPKToggleMenuItem itemWithTitle:@"Like"
                                iconName:@"heart"
                             defaultsKey:@"feed_confirm_post_like"],
        [SPKToggleMenuItem itemWithTitle:@"Double tap"
                                iconName:@"heart"
                             defaultsKey:@"feed_confirm_double_tap_like"],
        [SPKToggleMenuItem itemWithTitle:@"Repost"
                                iconName:@"repost"
                             defaultsKey:@"feed_confirm_repost"],
    ]);

    SPKSetting *homeRefresh = SPKFeedVisibleSwitch(@"Home tab refresh", @"home", @"feed_disable_home_refresh", @"disable home tab refresh");
    homeRefresh.helpText = @"Off: re-tapping the Home tab scrolls back to top without reloading the feed.";

    SPKSetting *keepFeed = [SPKSetting switchCellWithTitle:@"Keep feed when reopening"
                                                      icon:SPKSettingsIcon(@"arrow_cw")
                                               defaultsKey:@"feed_disable_bg_refresh"];
    keepFeed.helpText = @"When you come back to Instagram, the feed no longer reloads by itself.";
    keepFeed.searchKeywords = @"disable background refresh reload return resume";

    SPKFeedPictureRows *rows = [self pictureRowsWithActionButton:actionButton];
    return SPKTopicNavigationSetting(@"Feed", @"feed", 24.0, @[
        SPKTopicPictureSection(@[
            rows.defaultFeed, rows.storiesTray, rows.posts, rows.tapToPlay, rows.holdFullScreen, rows.likeCount,
            rows.commentCount, rows.repostButton, rows.repostCount, rows.shareCount
        ],
                               ^SPKSettingsPictureView * {
                                   return [[SPKFeedPicture alloc] initWithRows:rows];
                               }),
        SPKTopicSection(@"Behavior", @[ homeRefresh, keepFeed ], nil),
        SPKTopicSection(@"", @[ actionButton, confirmations ], nil),
    ]);
}

@end
