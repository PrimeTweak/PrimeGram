#import "SPKReelsSettingsProvider.h"

#import "../../Features/Reels/HideReelsHeader.h"
#import "../../Features/Reels/ReelsAutoScrollDefault.h"
#import "../../Shared/ActionButton/SPKActionButtonConfiguration.h"
#import "../../Utils.h"
#import "../SPKTopicSettingsSupport.h"
#import "SPKReelsPicture.h"

static NSString *const kSPKReelsActionButtonEnabledKey = @"reels_action_btn";

@implementation SPKReelsSettingsProvider

// The rows of the picture. Some belong to another page: they are the same switches.
+ (SPKReelsPictureRows *)pictureRows {
    SPKReelsPictureRows *rows = [SPKReelsPictureRows new];

    rows.header = SPKVisibleSwitchSetting(@"Header", @"reels", @"reels_hide_header", @"hide reels header top bar");
    rows.header.helpText = @"The bar at the top of the reels viewer.";
    // The reel on screen updates right away.
    rows.header.action = ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:SPKHideReelsHeaderDidChangeNotification object:nil];
    };

    rows.commentBar = SPKVisibleSwitchSetting(@"Comment bar", @"comment", @"reels_hide_viewer_comment_bar", @"hide comment bar viewer reels field");
    rows.commentBar.requiresRestart = YES;
    rows.commentBar.helpText = @"Off removes the comment field at the bottom of the reels viewer.";
    rows.visualSearch = SPKVisibleSwitchSetting(@"Visual search", @"visual_search", @"reels_hide_visual_search_btn", @"hide visual search lens image button");
    rows.visualSearch.helpText = @"Off removes the visual search button from reels.";

    NSString *countKeywords = @"hide like comment repost reshare save count metrics likes comments reposts shares saves";
    rows.likeCount = SPKVisibleSwitchSetting(@"Like count", @"heart", @"reels_hide_like_count", countKeywords);
    rows.commentCount = SPKVisibleSwitchSetting(@"Comment count", @"comment", @"reels_hide_comment_count", countKeywords);
    rows.repostCount = SPKVisibleSwitchSetting(@"Repost count", @"hashtag", @"reels_hide_repost_count", countKeywords);
    rows.shareCount = SPKVisibleSwitchSetting(@"Share count", @"shares", @"reels_hide_reshare_count", countKeywords);
    rows.saveCount = SPKVisibleSwitchSetting(@"Save count", @"save", @"reels_hide_save_count", countKeywords);

    rows.repostButton = SPKVisibleSwitchSetting(@"Repost button", @"repost", @"reels_hide_repost_btn", @"hide repost button");
    rows.repostButton.requiresRestart = YES;
    rows.repostDate = [SPKSetting switchCellWithTitle:@"Show repost date"
                                                 icon:SPKSettingsIcon(@"calendar")
                                          defaultsKey:@"reels_show_repost_date"];
    rows.repostDate.helpText = @"Shows when the reel was reposted, under the name in the sheet opened from the repost bubble.";
    rows.repostDate.searchKeywords = @"repost date time reposted when";

    rows.holdSend = [SPKSetting switchCellWithTitle:@"Hold Send to copy link"
                                               icon:SPKSettingsIcon(@"link")
                                        defaultsKey:@"general_hold_send_copy_link"];
    rows.holdSend.helpText = @"Hold the send or share button to copy the link of the reel.";
    rows.shoppingButton = SPKVisibleSwitchSetting(@"Shopping button", @"shopping_bag", @"general_hide_reels_shopping_cta", nil);
    rows.actionButton = SPKActionButtonSwitchSetting(kSPKReelsActionButtonEnabledKey);
    return rows;
}

+ (NSArray<SPKSetting *> *)playbackRows {
    SPKSetting *tapOnReel = [SPKSetting menuCellWithTitle:@"Tap on reel" icon:SPKSettingsIcon(@"hand_point") menu:SPKReelsTapControlMenu()];
    tapOnReel.searchKeywords = @"tap action tap controls pause mute";

    SPKSetting *holdToPause = SPKSwitchSetting(@"Hold to pause", @"hand", @"reels_hold_to_pause");
    holdToPause.helpText = @"Holding a reel pauses it, as it used to, instead of opening the playback menu Instagram is rolling out. Holding the sides still plays at 2x.";
    holdToPause.searchKeywords = @"long press hold pause menu 2x";
    SPKSettingApplyState(holdToPause, @"Instead of opening the menu", nil);

    SPKSetting *keepSpeed = [SPKSetting menuCellWithTitle:@"Keep speed for" icon:SPKSettingsIcon(@"clock") menu:SPKPlaybackSpeedScopeMenu(@"reels_playback_speed_scope")];
    keepSpeed.defaultsKey = @"reels_playback_speed_scope";
    keepSpeed.helpText = @"Whether a picked speed applies to that reel, until you leave Reels, or to every reel. The playback panel can change it too.";
    keepSpeed.hiddenProvider = ^BOOL {
        return ![SPKUtils getBoolPref:@"reels_playback_controls"];
    };
    keepSpeed.requirementText = @"Turn on Playback controls";

    SPKSetting *playbackControls = SPKSwitchSetting(@"Playback controls", @"playback", @"reels_playback_controls");
    playbackControls.helpText = @"Hold a reel's more button for speed, seeking and pause.";
    playbackControls.searchKeywords = @"speed seek pause playback rate faster slower";
    SPKSettingApplyState(playbackControls, @"Speed, seeking and pause", nil);
    SPKSettingApplyPanel(playbackControls, @[ keepSpeed ], NO, ^NSArray * {
        return @[ SPKTopicSection(@"", @[ keepSpeed ], nil) ];
    });

    SPKSetting *startMuted = SPKSwitchSetting(@"Start muted", @"volume_off", @"reels_disable_auto_unmute");
    startMuted.requiresRestart = YES;
    startMuted.helpText = @"Reels start without sound until you unmute them. Applies to every account.";
    startMuted.searchKeywords = @"start reels muted keep muted sound volume mute";
    SPKSettingApplyState(startMuted, @"No sound until you unmute", @"With sound, as Instagram decides");

    return @[ tapOnReel, holdToPause, playbackControls, startMuted ];
}

// Moving to the next reel, or staying on this one.
+ (NSArray<SPKSetting *> *)scrollingRows {
    SPKSetting *autoScroll = [SPKSetting menuCellWithTitle:@"Auto scroll" icon:SPKSettingsIcon(@"autoscroll") menu:SPKReelsAutoScrollDefaultMenu()];
    autoScroll.helpText = @"Turns Reels auto scroll on or off at each launch; Default keeps Instagram's choice. The switch in Reels still works until the next launch, on accounts where Instagram offers it.";
    autoScroll.searchKeywords = @"auto scroll autoscroll next reel launch";
    autoScroll.enabledProvider = ^BOOL {
        return ![SPKUtils getBoolPref:@"reels_disable_scrolling"];
    };
    autoScroll.requirementText = @"Turn on Reel swiping";

    SPKSetting *swiping = SPKVisibleSwitchSetting(@"Reel swiping", @"arrow_up", @"reels_disable_scrolling", @"disable reel swiping one reel at a time scrolling swipe");
    swiping.icon = SPKSettingsSystemIcon(@"arrow.up.arrow.down", SPKSettingsCellIconPointSize, UIImageSymbolWeightRegular);
    swiping.requiresRestart = YES;
    swiping.helpText = @"Off, you stay on the reel you opened: swiping to other reels and auto scroll are both turned off.";
    SPKSettingApplyState(swiping, @"Swipe to the next reel", @"You stay on the one you opened");

    SPKSetting *looping = SPKVisibleSwitchSetting(@"Looping", @"loop", @"reels_stop_looping", @"disable looping stop loop replay repeat end");
    looping.helpText = @"Off, reels stop on their last frame instead of looping; tap play to watch again. Does nothing while Auto scroll is On.";
    looping.enabledProvider = ^BOOL {
        return ![SPKReelsAutoScrollEffectiveMode() isEqualToString:@"on"];
    };
    looping.requirementText = @"Set Auto scroll to Default or Off";
    SPKSettingApplyState(looping, @"Reels play again", @"Reels stop at the end");

    SPKSetting *tabRefresh = SPKVisibleSwitchSetting(@"Reels tab refresh", @"arrow_cw", @"reels_disable_tab_refresh", @"disable reels tab refresh");
    tabRefresh.helpText = @"Off, tapping the Reels tab again no longer reloads it.";
    SPKSettingApplyState(tabRefresh, @"Tapping Reels loads new ones", @"Tapping Reels changes nothing");

    SPKSetting *perSession = [SPKSetting stepperCellWithTitle:@"Reels per session" icon:SPKSettingsIcon(@"reels_stack") defaultsKey:@"reels_doom_scroll_limit" min:1 max:100 step:1 unit:nil];
    perSession.hiddenProvider = ^BOOL {
        return ![SPKUtils getBoolPref:@"reels_prevent_doom_scroll"];
    };
    perSession.requirementText = @"Turn on Limit Reels per session";

    SPKSetting *limit = SPKSwitchSetting(@"Limit Reels per session", @"timer", @"reels_prevent_doom_scroll");
    limit.helpText = @"Stops loading new reels once the limit is reached.";
    limit.searchKeywords = @"doom scrolling limit";
    SPKSettingApplyState(limit, @"Stops loading after the limit", nil);
    SPKSettingApplyPanel(limit, @[ perSession ], NO, ^NSArray * {
        return @[ SPKTopicSection(@"", @[ perSession ], nil) ];
    });

    return @[ autoScroll, swiping, looping, tabRefresh, limit ];
}

+ (SPKSetting *)rootSetting {
    SPKSetting *confirmations = SPKConfirmationsSetting(@[
        SPKSwitchSetting(@"Like", @"heart", @"reels_confirm_like"),
        SPKSwitchSetting(@"Double tap", @"hand_point", @"reels_confirm_double_tap_like"),
        SPKSwitchSetting(@"Reel refresh", @"arrow_cw", @"reels_confirm_refresh"),
        SPKSwitchSetting(@"Repost", @"repost", @"reels_confirm_repost")
    ]);

    SPKReelsPictureRows *rows = [self pictureRows];
    return SPKTopicNavigationSetting(@"Reels", @"reels", 24.0, @[
        SPKTopicPictureSection(@[
            rows.header, rows.commentBar, rows.repostButton, rows.visualSearch, rows.repostDate, rows.likeCount, rows.commentCount, rows.repostCount,
            rows.shareCount, rows.saveCount, rows.actionButton
        ],
                               @[ rows.holdSend, rows.shoppingButton ],
                               ^SPKSettingsPictureView * {
                                   return [[SPKReelsPicture alloc] initWithRows:rows];
                               }),
        SPKTopicSection(@"Playback", [self playbackRows], nil),
        SPKTopicSection(@"Scrolling", [self scrollingRows], nil),
        SPKTopicSection(@"", @[ SPKActionButtonRowSetting(SPKActionButtonSourceReels, @[ rows.actionButton ]), confirmations ], nil),
    ]);
}

@end
