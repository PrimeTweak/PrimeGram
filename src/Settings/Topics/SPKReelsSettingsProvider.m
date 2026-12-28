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

    rows.header = SPKVisibleSwitchSetting(@"Reel header", @"reels", @"reels_hide_header", @"hide reels header top bar");
    rows.header.helpText = @"Shows the bar at the top of a reel. The back button stays.";
    // The reel on screen updates right away.
    rows.header.action = ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:SPKHideReelsHeaderDidChangeNotification object:nil];
    };

    rows.commentBar = SPKVisibleSwitchSetting(@"Comment bar", @"comment", @"reels_hide_viewer_comment_bar", @"hide comment bar viewer reels field");
    rows.commentBar.helpText = @"Shows the comment box at the bottom of a reel.";
    rows.commentBar.requiresRestart = YES;
    rows.visualSearch = SPKVisibleSwitchSetting(@"Visual search button", @"visual_search", @"reels_hide_visual_search_btn", @"hide visual search lens image button");
    rows.visualSearch.helpText = @"Shows the visual search button, which finds similar products and reels.";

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
    rows.repostDate.helpText = @"Shows when a reel was reposted, in the sheet that opens from the repost bubble.";
    SPKSettingApplyState(rows.repostDate, @"In the sheet of the repost bubble", nil);
    rows.repostDate.searchKeywords = @"repost date time reposted when";

    rows.holdSend = [SPKSetting switchCellWithTitle:@"Hold Send to copy link"
                                               icon:SPKSettingsIcon(@"link")
                                        defaultsKey:@"general_hold_send_copy_link"];
    rows.holdSend.helpText = @"Copies the link of a reel when you hold its send button.";
    SPKSettingApplyState(rows.holdSend, @"Hold Send on a reel", nil);
    rows.shoppingButton = SPKVisibleSwitchSetting(@"Shopping button", @"shopping_bag", @"general_hide_reels_shopping_cta", nil);
    rows.shoppingButton.helpText = @"Shows the shopping button Instagram adds to a reel.";
    rows.actionButton = SPKActionButtonSwitchSetting(kSPKReelsActionButtonEnabledKey);
    return rows;
}

+ (NSArray<SPKSetting *> *)playbackRows {
    SPKSetting *tapOnReel = [SPKSetting menuCellWithTitle:@"Tap on reel" icon:SPKSettingsIcon(@"hand_point") menu:SPKReelsTapControlMenu()];
    tapOnReel.helpText = @"Chooses what a tap on a reel does: pause it or mute it. Default follows Instagram.";
    tapOnReel.searchKeywords = @"tap action tap controls pause mute";

    SPKSetting *holdToPause = SPKSwitchSetting(@"Hold to pause", @"hand", @"reels_hold_to_pause");
    holdToPause.helpText = @"Pauses a reel when you hold it, instead of opening Instagram's menu. The sides still play at 2x.";
    holdToPause.holdPlace = @"A reel";
    holdToPause.searchKeywords = @"long press hold pause menu 2x";
    SPKSettingApplyState(holdToPause, @"Holding a reel pauses it", @"Holding a reel follows Instagram");

    SPKSetting *keepSpeed = [SPKSetting menuCellWithTitle:@"Keep speed for" icon:SPKSettingsIcon(@"clock") menu:SPKPlaybackSpeedScopeMenu(@"reels_playback_speed_scope")];
    keepSpeed.helpText = @"Chooses how long a new speed lasts: this video, until you leave Reels, or always.";
    keepSpeed.defaultsKey = @"reels_playback_speed_scope";
    keepSpeed.hiddenProvider = ^BOOL {
        return ![SPKUtils getBoolPref:@"reels_playback_controls"];
    };
    keepSpeed.requirementText = @"Turn on Playback controls";

    SPKSetting *playbackControls = SPKSwitchSetting(@"Playback controls", @"playback", @"reels_playback_controls");
    playbackControls.helpText = @"Opens speed, seeking and pause when you hold the ••• button of a reel.";
    playbackControls.searchKeywords = @"speed seek pause playback rate faster slower";
    playbackControls.holdPlace = @"The ••• button of a reel";
    SPKSettingApplyState(playbackControls, @"Hold the ••• button of a reel", nil);
    SPKSettingApplyPanel(playbackControls, @[ keepSpeed ], NO, ^NSArray * {
        return @[ SPKTopicSection(@"", @[ keepSpeed ], nil) ];
    });

    SPKSetting *startMuted = SPKSwitchSetting(@"Start muted", @"volume_off", @"reels_disable_auto_unmute");
    startMuted.helpText = @"Starts reels without sound until you unmute them.";
    startMuted.requiresRestart = YES;
    startMuted.searchKeywords = @"start reels muted keep muted sound volume mute";
    SPKSettingApplyState(startMuted, @"No sound until you unmute", @"The sound follows Instagram");

    return @[ tapOnReel, holdToPause, playbackControls, startMuted ];
}

// Moving to the next reel, or staying on this one.
+ (NSArray<SPKSetting *> *)scrollingRows {
    SPKSetting *autoScroll = [SPKSetting menuCellWithTitle:@"Auto scroll" icon:SPKSettingsIcon(@"autoscroll") menu:SPKReelsAutoScrollDefaultMenu()];
    autoScroll.helpText = @"Chooses whether the next reel starts by itself. Default follows Instagram. The button in a reel can still change it until Instagram opens again.";
    autoScroll.searchKeywords = @"auto scroll autoscroll next reel launch";
    autoScroll.enabledProvider = ^BOOL {
        return ![SPKUtils getBoolPref:@"reels_disable_scrolling"];
    };
    autoScroll.requirementText = @"Turn on Reel swiping";

    SPKSetting *swiping = SPKVisibleSwitchSetting(@"Reel swiping", @"arrow_up", @"reels_disable_scrolling", @"disable reel swiping one reel at a time scrolling swipe");
    swiping.icon = SPKSettingsSystemIcon(@"arrow.up.arrow.down", SPKSettingsCellIconPointSize, UIImageSymbolWeightRegular);
    swiping.requiresRestart = YES;
    swiping.helpText = @"Moves to another reel when you swipe.";
    SPKSettingApplyState(swiping, @"Swipe to the next reel", @"You stay on the one you opened");

    SPKSetting *looping = SPKVisibleSwitchSetting(@"Reel looping", @"loop", @"reels_stop_looping", @"disable looping stop loop replay repeat end");
    looping.helpText = @"Plays a reel again when it ends.";
    looping.enabledProvider = ^BOOL {
        return ![SPKReelsAutoScrollEffectiveMode() isEqualToString:@"on"];
    };
    looping.requirementText = @"Set Auto scroll to Default or Off";
    SPKSettingApplyState(looping, @"Reels play again", @"Reels stop at the end");

    SPKSetting *perSession = [SPKSetting stepperCellWithTitle:@"Reels per session" icon:SPKSettingsIcon(@"reels_stack") defaultsKey:@"reels_doom_scroll_limit" min:1 max:100 step:1 unit:nil];
    perSession.helpText = @"Sets that number, from 1 to 100.";
    perSession.hiddenProvider = ^BOOL {
        return ![SPKUtils getBoolPref:@"reels_prevent_doom_scroll"];
    };
    perSession.requirementText = @"Turn on Limit reels per session";

    SPKSetting *limit = SPKSwitchSetting(@"Limit reels per session", @"timer", @"reels_prevent_doom_scroll");
    limit.helpText = @"Stops loading new reels once you reach the number you choose.";
    limit.searchKeywords = @"doom scrolling limit";
    SPKSettingApplyState(limit, @"Stops loading after the limit", @"No limit");
    SPKSettingApplyPanel(limit, @[ perSession ], NO, ^NSArray * {
        return @[ SPKTopicSection(@"", @[ perSession ], nil) ];
    });

    return @[ autoScroll, swiping, looping, limit ];
}

+ (SPKSetting *)rootSetting {
    SPKSetting *confirmations = SPKConfirmationsSetting(@[
        SPKSwitchSetting(@"Like", @"heart", @"reels_confirm_like"),
        SPKSwitchSetting(@"Double tap", @"hand_point", @"reels_confirm_double_tap_like"),
        SPKSwitchSetting(@"Refresh Reels", @"arrow_cw", @"reels_confirm_refresh"),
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
        SPKTopicSection(@"", @[ SPKActionButtonRowSetting(SPKActionButtonSourceReels), confirmations ], nil),
    ]);
}

@end
