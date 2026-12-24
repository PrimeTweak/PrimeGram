#import "SPKFeedSettingsProvider.h"

#import "../../Shared/ActionButton/SPKActionButtonConfiguration.h"
#import "../../Shared/Stories/SPKStoryContext.h"
#import "../../Utils.h"
#import "../SPKTopicSettingsSupport.h"
#import "SPKFeedPicture.h"

static NSString *const kSPKFeedActionButtonEnabledKey = @"feed_action_btn";

@implementation SPKFeedSettingsProvider

// The rows of the picture. Some belong to another page: they are the same switches, and the
// search shows them there.
+ (SPKFeedPictureRows *)pictureRows {
    SPKFeedPictureRows *rows = [SPKFeedPictureRows new];

    rows.defaultFeed = SPKSettingApplySelectedMenuIcon([SPKSetting menuCellWithTitle:@"Default feed" icon:SPKSettingsIcon(@"feed") menu:SPKMainFeedModeMenu()],
                                                       SPKSettingsIcon(@"feed"));
    rows.defaultFeed.helpText = @"Following shows the accounts you follow, newest first, and comes first in the menu of the Instagram logo. Instagram still calls the tab \"For you\".";
    rows.defaultFeed.searchKeywords = @"following chronological algorithm for you main feed";

    rows.storiesTray = SPKVisibleSwitchSetting(@"Stories tray", @"story", @"feed_hide_stories_tray", @"hide feed elements stories tray bar top");
    rows.storiesTray.helpText = @"Off removes the row of stories at the top of the feed.";
    rows.grayWatched = [SPKSetting switchCellWithTitle:@"Gray out watched stories"
                                                  icon:SPKSettingsIcon(@"circle")
                                           defaultsKey:@"stories_manual_seen_keep_local"];
    rows.grayWatched.helpText = @"Watched stories turn gray and move to the end of the tray without sending a seen receipt. The eye button still marks them seen.";
    // Does nothing while stories are marked seen as usual.
    rows.grayWatched.hiddenProvider = ^BOOL {
        return !SPKStoryManualSeenEnabled();
    };

    rows.posts = SPKVisibleSwitchSetting(@"Posts", @"feed", @"feed_hide_entire_feed", @"hide entire feed posts");
    rows.posts.helpText = @"Off hides every post and leaves only the feed header.";
    rows.tapToPlay = [SPKSetting switchCellWithTitle:@"Tap to play videos"
                                                icon:SPKSettingsIcon(@"autoplay_off")
                                         defaultsKey:@"feed_disable_autoplay"
                                     requiresRestart:YES];
    rows.tapToPlay.helpText = @"Videos wait for a tap instead of starting on their own. Takes effect after a restart.";
    rows.holdFullScreen = [SPKSetting switchCellWithTitle:@"Hold to open full screen"
                                                     icon:SPKSettingsIcon(@"expand")
                                              defaultsKey:@"feed_long_press_expand"];
    rows.holdFullScreen.helpText = @"Hold any feed photo or video to open it full screen.";
    rows.holdFullScreen.searchKeywords = @"long press to expand full screen viewer";

    NSString *countKeywords = @"hide like comment repost reshare count metrics likes comments reposts shares";
    rows.likeCount = SPKVisibleSwitchSetting(@"Like count", @"heart", @"feed_hide_like_count", countKeywords);
    rows.commentCount = SPKVisibleSwitchSetting(@"Comment count", @"comment", @"feed_hide_comment_count", countKeywords);
    rows.repostCount = SPKVisibleSwitchSetting(@"Repost count", @"hashtag", @"feed_hide_repost_count", countKeywords);
    rows.shareCount = SPKVisibleSwitchSetting(@"Share count", @"shares", @"feed_hide_reshare_count", countKeywords);
    rows.repostButton = SPKVisibleSwitchSetting(@"Repost button", @"repost", @"feed_hide_repost_btn", @"hide repost button");
    rows.repostButton.requiresRestart = YES;
    rows.holdSend = [SPKSetting switchCellWithTitle:@"Hold Send to copy link"
                                               icon:SPKSettingsIcon(@"link")
                                        defaultsKey:@"general_hold_send_copy_link"];
    rows.holdSend.helpText = @"Hold the send or share button to copy the link of the post.";

    rows.actionButton = SPKActionButtonPictureSetting(kSPKFeedActionButtonEnabledKey);

    rows.ads = SPKVisibleSwitchSetting(@"Ads", @"ads", @"general_hide_ads_feed", nil);
    rows.suggestedAccounts = SPKVisibleSwitchSetting(@"Suggested accounts", @"users", @"general_hide_suggested_users_feed", nil);
    return rows;
}

+ (SPKSetting *)rootSetting {
    SPKSetting *homeRefresh = SPKVisibleSwitchSetting(@"Home tab refresh", @"arrow_cw", @"feed_disable_home_refresh", @"disable home tab refresh");
    homeRefresh.helpText = @"Off, tapping the Home tab again goes back to the top without loading the feed again.";
    SPKSettingApplyState(homeRefresh, @"Tapping Home loads new posts", @"Tapping Home only scrolls up");

    SPKSetting *keepFeed = SPKSwitchSetting(@"Keep feed when reopening", @"pin", @"feed_disable_bg_refresh");
    keepFeed.helpText = @"When you come back to Instagram, the feed no longer reloads by itself.";
    keepFeed.searchKeywords = @"disable background refresh reload return resume";
    SPKSettingApplyState(keepFeed, @"Stays where you left it", @"Reloads when you come back");

    SPKSetting *saveOnLike = SPKSwitchSetting(@"Save liked posts", @"save", @"feed_save_on_like");
    saveOnLike.helpText = @"Liking a post in the feed also adds it to your saved posts. Unliking it doesn't remove it from there.";
    saveOnLike.searchKeywords = @"auto save on like bookmark collection";
    SPKSettingApplyState(saveOnLike, @"A like also saves the post", nil);

    SPKSetting *confirmations = SPKConfirmationsSetting(@[
        SPKSwitchSetting(@"Like", @"heart", @"feed_confirm_post_like"),
        SPKSwitchSetting(@"Double tap", @"hand_point", @"feed_confirm_double_tap_like"),
        SPKSwitchSetting(@"Repost", @"repost", @"feed_confirm_repost")
    ]);

    SPKFeedPictureRows *rows = [self pictureRows];
    return SPKTopicNavigationSetting(@"Feed", @"feed", 24.0, @[
        SPKTopicPictureSection(@[
            rows.defaultFeed, rows.storiesTray, rows.posts, rows.tapToPlay, rows.holdFullScreen, rows.likeCount,
            rows.commentCount, rows.repostButton, rows.repostCount, rows.shareCount
        ],
                               @[ rows.grayWatched, rows.holdSend, rows.ads, rows.suggestedAccounts ],
                               ^SPKSettingsPictureView * {
                                   return [[SPKFeedPicture alloc] initWithRows:rows];
                               }),
        SPKTopicSection(@"Behavior", @[ homeRefresh, keepFeed, saveOnLike ], nil),
        SPKTopicSection(@"", @[ SPKActionButtonRowSetting(SPKActionButtonSourceFeed, kSPKFeedActionButtonEnabledKey, @"Feed", nil), confirmations ], nil),
    ]);
}

@end
