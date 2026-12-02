#import "SPKFeedSettingsProvider.h"

#import "../../Features/Feed/HeaderActionButton.h"
#import "../../Shared/ActionButton/SPKActionButtonConfiguration.h"
#import "../../Utils.h"
#import "../SPKToggleMenu.h"
#import "../SPKTopicSettingsSupport.h"

static NSString *const kSPKFeedActionButtonEnabledKey = @"feed_action_btn";

@implementation SPKFeedSettingsProvider

+ (SPKSetting *)rootSetting {
    // ---- Action Button -------------------------------------------------

    SPKSetting *masterActionButton = [SPKSetting switchCellWithTitle:@"Show action button"
                                                                icon:SPKSettingsIcon(@"action")
                                                         defaultsKey:kSPKFeedActionButtonEnabledKey];
    // Same wording as the Messages master toggle — the six action-button pages
    // share one gesture template, so the sheets must read identically everywhere.
    masterActionButton.helpText = @"Tap runs the default action. Long-press opens the full action menu.";

    // ---- Layout --------------------------------------------------------

    SPKSetting *mainFeedMode = SPKSettingApplySelectedMenuIcon(({
                                                                   SPKSetting *row = [SPKSetting menuCellWithTitle:@"Default feed" icon:SPKSettingsIcon(@"feed") menu:SPKMainFeedModeMenu()];
                                                                   row.searchKeywords = @"main feed";
                                                                   row;
                                                               }), SPKSettingsIcon(@"feed"));
    mainFeedMode.helpText = @"Following is the chronological feed of accounts you follow — Instagram keeps labelling the tab \"For you\".";
    mainFeedMode.searchKeywords = @"following chronological algorithm for you";

    SPKSetting *hideEntireFeed = [SPKSetting switchCellWithTitle:@"Hide entire feed"
                                                            icon:SPKSettingsIcon(@"feed")
                                                     defaultsKey:@"feed_hide_entire_feed"];
    hideEntireFeed.helpText = @"Hides every post and leaves only the feed header.";

    SPKSetting *hideStoriesTray = [SPKSetting switchCellWithTitle:@"Hide stories tray"
                                                             icon:SPKSettingsIcon(@"story")
                                                      defaultsKey:@"feed_hide_stories_tray"];
    hideStoriesTray.helpText = @"Removes the row of stories at the top of the feed.";
    hideStoriesTray.searchKeywords = @"hide feed elements stories tray bar top";

    // ---- Media ---------------------------------------------------------

    SPKSetting *longPressExpand = [SPKSetting switchCellWithTitle:@"Hold to open full screen"
                                                             icon:SPKSettingsIcon(@"expand")
                                                      defaultsKey:@"feed_long_press_expand"];
    longPressExpand.helpText = @"Long-press any feed photo or video to open it full screen.";
    longPressExpand.searchKeywords = @"long press to expand full screen viewer";

    // ---- Refresh -------------------------------------------------------

    SPKSetting *disableHomeRefresh = [SPKSetting switchCellWithTitle:@"Disable Home tab refresh"
                                                                icon:SPKSettingsIcon(@"home")
                                                         defaultsKey:@"feed_disable_home_refresh"];
    disableHomeRefresh.helpText = @"Re-tapping the Home tab scrolls back to top without reloading the feed.";

    return SPKTopicNavigationSetting(@"Feed", @"feed", 24.0, @[
        SPKTopicSection(@"Layout", @[
            mainFeedMode,
            hideEntireFeed,
            hideStoriesTray,
            // Stays a full row: requiresRestart disqualifies it from a gate
            // (doctrine R4) — the restart prompt needs the regular switch path.
            [SPKSetting switchCellWithTitle:@"Hide repost button"
                                       icon:SPKSettingsIcon(@"repost")
                                defaultsKey:@"feed_hide_repost_btn"
                            requiresRestart:YES],
            ({
                SPKSetting *g = SPKToggleMenuRowSetting(@"Hide counts", @"heart", @[
                    [SPKToggleMenuItem itemWithTitle:@"Likes"
                                            iconName:@"poll"
                                         defaultsKey:@"feed_hide_like_count"],
                    [SPKToggleMenuItem itemWithTitle:@"Comments"
                                            iconName:@"comment"
                                         defaultsKey:@"feed_hide_comment_count"],
                    [SPKToggleMenuItem itemWithTitle:@"Reposts"
                                            iconName:@"repost"
                                         defaultsKey:@"feed_hide_repost_count"],
                    [SPKToggleMenuItem itemWithTitle:@"Shares"
                                            iconName:@"shares"
                                         defaultsKey:@"feed_hide_reshare_count"],
                ]);
                g.searchKeywords = @"hide like comment repost reshare count metrics";
                g;
            }),
        ],
                        nil),
        SPKTopicSection(@"Playback & refresh", @[
            longPressExpand,
            ({
                SPKSetting *row = [SPKSetting switchCellWithTitle:@"Tap to play videos"
                                       icon:SPKSettingsIcon(@"autoplay_off")
                                defaultsKey:@"feed_disable_autoplay"
                            requiresRestart:YES];
                row.helpText = @"Videos wait for a tap instead of starting on their own. Takes effect after a restart.";
                row;
            }),
            disableHomeRefresh,
            ({
                SPKSetting *row = [SPKSetting switchCellWithTitle:@"Keep feed when reopening"
                                                             icon:SPKSettingsIcon(@"arrow_cw")
                                                      defaultsKey:@"feed_disable_bg_refresh"];
                row.helpText = @"When you come back to Instagram, the feed no longer reloads by itself.";
                row.searchKeywords = @"disable background refresh reload return resume";
                row;
            })
        ],
                        nil),
        SPKTopicSection(@"", @[
            SPKActionButtonRowSetting(kSPKFeedActionButtonEnabledKey,
                                      @[
                masterActionButton,
                SPKActionButtonDefaultActionNavigationSetting(SPKActionButtonSourceFeed),
                SPKActionButtonConfigurationNavigationSetting(SPKActionButtonSourceFeed, @"Feed", SPKActionButtonSupportedActionsForSource(SPKActionButtonSourceFeed), SPKActionButtonDefaultSectionsForSource(SPKActionButtonSourceFeed))
                                      ]),
            SPKToggleMenuRowSetting(@"Confirmations", @"circle_check", @[
                [SPKToggleMenuItem itemWithTitle:@"Like"
                                        iconName:@"heart"
                                     defaultsKey:@"feed_confirm_post_like"],
                [SPKToggleMenuItem itemWithTitle:@"Double tap"
                                        iconName:@"heart"
                                     defaultsKey:@"feed_confirm_double_tap_like"],
                [SPKToggleMenuItem itemWithTitle:@"Repost"
                                        iconName:@"repost"
                                     defaultsKey:@"feed_confirm_repost"],
            ])
        ],
                        nil)
    ]);
}

@end
