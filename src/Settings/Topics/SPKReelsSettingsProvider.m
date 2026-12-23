#import "SPKReelsSettingsProvider.h"

#import "../../Features/Reels/HideReelsHeader.h"
#import "../../Features/Reels/ReelsAutoScrollDefault.h"
#import "../../Shared/ActionButton/SPKActionButtonConfiguration.h"
#import "../../Utils.h"
#import "../SPKToggleMenu.h"
#import "../SPKTopicSettingsSupport.h"
#import "SPKReelsPicture.h"

static NSString *const kSPKReelsActionButtonEnabledKey = @"reels_action_btn";

@implementation SPKReelsSettingsProvider

// The rows drawn by the picture. The shopping button (Ads & suggestions), Hold Send (Sharing &
// links) and the action button are a second way to a switch of another page.
+ (SPKReelsPictureRows *)pictureRows {
    SPKReelsPictureRows *rows = [SPKReelsPictureRows new];

    rows.header = SPKVisibleSwitchSetting(@"Header", @"reels", @"reels_hide_header", @"hide reels header top bar");
    rows.header.helpText = @"The bar at the top of the reels viewer.";
    // The viewer builds its bar once per session, so a change has to reach the one on screen.
    rows.header.action = ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:SPKHideReelsHeaderDidChangeNotification object:nil];
    };

    rows.commentBar = SPKVisibleSwitchSetting(@"Comment bar", @"comment", @"reels_hide_viewer_comment_bar", @"hide comment bar viewer reels field");
    rows.commentBar.requiresRestart = YES;
    rows.commentBar.helpText = @"Off removes the comment field at the bottom of the reels viewer.";
    rows.visualSearch = SPKVisibleSwitchSetting(@"Visual search", @"visual_search", @"reels_hide_visual_search_btn", @"hide visual search lens image button");
    rows.visualSearch.helpText = @"Off removes the visual search button from reels.";

    NSString *countKeywords = @"hide like comment repost reshare save count metrics likes comments reposts shares saves";
    rows.likeCount = SPKVisibleSwitchSetting(@"Like count", @"poll", @"reels_hide_like_count", countKeywords);
    rows.commentCount = SPKVisibleSwitchSetting(@"Comment count", @"comment", @"reels_hide_comment_count", countKeywords);
    rows.repostCount = SPKVisibleSwitchSetting(@"Repost count", @"poll", @"reels_hide_repost_count", countKeywords);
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
    rows.holdSend.helpText = @"Long-press the send or share button to get the post link.";
    rows.shoppingButton = SPKVisibleSwitchSetting(@"Shopping button", @"shopping_bag", @"general_hide_reels_shopping_cta", nil);
    rows.actionButton = SPKActionButtonPictureSetting(kSPKReelsActionButtonEnabledKey);
    return rows;
}

+ (SPKSetting *)rootSetting {
    SPKReelsPictureRows *rows = [self pictureRows];
    return SPKTopicNavigationSetting(@"Reels", @"reels", 24.0, @[
        SPKTopicPictureSection(@[
            rows.header, rows.commentBar, rows.repostButton, rows.visualSearch, rows.repostDate, rows.likeCount, rows.commentCount, rows.repostCount,
            rows.shareCount, rows.saveCount
        ],
                               @[ rows.holdSend, rows.shoppingButton ],
                               ^SPKSettingsPictureView * {
                                   return [[SPKReelsPicture alloc] initWithRows:rows];
                               }),
        SPKTopicSection(@"Playback", @[
            ({
                SPKSetting *row = [SPKSetting menuCellWithTitle:@"Tap on reel"
                                                           icon:SPKSettingsIcon(@"play")
                                                           menu:SPKReelsTapControlMenu()];
                row.searchKeywords = @"tap action tap controls pause mute";
                row;
            }),
            ({
                SPKSetting *row = [SPKSetting switchCellWithTitle:@"Hold to pause"
                                                             icon:SPKSettingsIcon(@"pause")
                                                      defaultsKey:@"reels_hold_to_pause"];
                row.helpText = @"Holding a reel pauses it, as it used to, instead of opening the playback menu Instagram is rolling out. Holding the sides still plays at 2x.";
                row.searchKeywords = @"long press hold pause menu 2x";
                row;
            }),
            ({
                SPKSetting *row = [SPKSetting switchCellWithTitle:@"Playback controls"
                                                             icon:SPKSettingsIcon(@"playback")
                                                      defaultsKey:@"reels_playback_controls"];
                row.helpText = @"Long press a reel's more button for speed, seeking and pause controls. Turning this on reveals Keep speed for.";
                row.searchKeywords = @"speed seek pause playback rate faster slower";
                row.reloadsTableOnSwitchChange = YES;
                row;
            }),
            ({
                SPKSetting *row = [SPKSetting menuCellWithTitle:@"Keep speed for"
                                                           icon:SPKSettingsIcon(@"clock")
                                                           menu:SPKPlaybackSpeedScopeMenu(@"reels_playback_speed_scope")];
                row.defaultsKey = @"reels_playback_speed_scope";
                row.helpText = @"Whether a picked speed applies to that reel, until you leave Reels, or to every reel. The playback panel can change it too.";
                row.hiddenProvider = ^BOOL {
                    return ![SPKUtils getBoolPref:@"reels_playback_controls"];
                };
                row.requirementText = @"Turn on Playback controls";
                row;
            }),
            ({
                SPKSetting *row = [SPKSetting switchCellWithTitle:@"Start muted"
                                       icon:SPKSettingsIcon(@"volume_off")
                                defaultsKey:@"reels_disable_auto_unmute"
                            requiresRestart:YES];
                row.helpText = @"Reels start without sound until you unmute them. Applies to every account.";
                row.searchKeywords = @"start reels muted keep muted sound volume mute";
                row;
            }),
        ],
                        nil),
        // Everything that moves you on to the next reel, or keeps you from it.
        SPKTopicSection(@"Scrolling", @[
            ({
                SPKSetting *row = [SPKSetting menuCellWithTitle:@"Auto scroll"
                                                           icon:SPKSettingsIcon(@"autoscroll")
                                                           menu:SPKReelsAutoScrollDefaultMenu()];
                row.helpText = @"Turns Reels auto scroll on or off at each launch; Default keeps Instagram's choice. The switch in Reels still works until the next launch, on accounts where Instagram offers it.";
                row.searchKeywords = @"auto scroll autoscroll next reel launch";
                row.enabledProvider = ^BOOL {
                    return ![SPKUtils getBoolPref:@"reels_disable_scrolling"];
                };
                row.requirementText = @"Turn on Reel swiping";
                row;
            }),
            ({
                SPKSetting *row = SPKVisibleSwitchSetting(@"Reel swiping", @"reels", @"reels_disable_scrolling", @"disable reel swiping one reel at a time scrolling swipe");
                row.icon = SPKSettingsSystemIcon(@"arrow.up.arrow.down", SPKSettingsCellIconPointSize, UIImageSymbolWeightRegular);
                row.requiresRestart = YES;
                row.helpText = @"Off, you stay on the reel you opened: swiping to other reels and auto scroll are both turned off.";
                // Greys Auto scroll and Looping out in place.
                row.reloadsTableOnSwitchChange = YES;
                row;
            }),
            ({
                SPKSetting *row = SPKVisibleSwitchSetting(@"Looping", @"loop", @"reels_stop_looping", @"disable looping stop loop replay repeat end");
                row.helpText = @"Off, reels stop on their last frame instead of looping; tap play to watch again. Does nothing while Auto scroll is On.";
                row.enabledProvider = ^BOOL {
                    return ![SPKReelsAutoScrollEffectiveMode() isEqualToString:@"on"];
                };
                row.requirementText = @"Set Auto scroll to Default or Off";
                row;
            }),
            ({
                SPKSetting *row = SPKVisibleSwitchSetting(@"Reels tab refresh", @"arrow_cw", @"reels_disable_tab_refresh", @"disable reels tab refresh");
                row.helpText = @"Off, re-tapping the Reels tab no longer reloads it.";
                row;
            }),
            ({
                SPKSetting *s = [SPKSetting switchCellWithTitle:@"Limit Reels per session"
                                                           icon:SPKSettingsIcon(@"arrow_down")
                                                    defaultsKey:@"reels_prevent_doom_scroll"];
                s.helpText = @"Stops loading new reels once the limit is hit. Turning this on reveals the per-session counter.";
                s.searchKeywords = @"doom scrolling doom scrolling limit";
                s.reloadsTableOnSwitchChange = YES;
                s;
            }),
            ({
                SPKSetting *s = [SPKSetting stepperCellWithTitle:@"Reels per session"
                                    subtitle:@"Only loads %@ %@"
                            icon:SPKSettingsIcon(@"chest")
                                 defaultsKey:@"reels_doom_scroll_limit"
                                         min:1
                                         max:100
                                        step:1
                                       label:@"reels"
                               singularLabel:@"reel"];
                s.hiddenProvider = ^BOOL {
                    return ![SPKUtils getBoolPref:@"reels_prevent_doom_scroll"];
                };
                s.requirementText = @"Turn on Limit Reels per session";
                s;
            }),
        ],
                        nil),
        // "Reel refresh" keeps its qualifier: the page also has Reels tab refresh.
        SPKTopicSection(@"", @[
            SPKActionButtonRowSetting(kSPKReelsActionButtonEnabledKey,
                                      @[
                [SPKSetting switchCellWithTitle:@"Show action button"
                                           icon:SPKSettingsIcon(@"action")
                                    defaultsKey:kSPKReelsActionButtonEnabledKey],
                SPKActionButtonDefaultActionNavigationSetting(SPKActionButtonSourceReels),
                SPKActionButtonConfigurationNavigationSetting(SPKActionButtonSourceReels, @"Reels", SPKActionButtonSupportedActionsForSource(SPKActionButtonSourceReels), SPKActionButtonDefaultSectionsForSource(SPKActionButtonSourceReels))
                                      ]),
            SPKToggleMenuRowSetting(@"Confirmations", @"circle_check", @[
                [SPKToggleMenuItem itemWithTitle:@"Like"
                                        iconName:@"heart"
                                     defaultsKey:@"reels_confirm_like"],
                [SPKToggleMenuItem itemWithTitle:@"Double tap"
                                        iconName:@"heart"
                                     defaultsKey:@"reels_confirm_double_tap_like"],
                [SPKToggleMenuItem itemWithTitle:@"Reel refresh"
                                        iconName:@"arrow_cw"
                                     defaultsKey:@"reels_confirm_refresh"],
                [SPKToggleMenuItem itemWithTitle:@"Repost"
                                        iconName:@"repost"
                                     defaultsKey:@"reels_confirm_repost"],
            ])
        ],
                        nil)
    ]);
}

@end
