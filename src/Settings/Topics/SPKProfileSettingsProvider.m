#import "SPKProfileSettingsProvider.h"

#import "../../AssetUtils.h"
#import "../../Features/Profile/FollowIndicator.h"
#import "../../Shared/ActionButton/SPKActionButtonConfiguration.h"
#import "../../Utils.h"
#import "../SPKToggleMenu.h"
#import "../SPKTopicSettingsSupport.h"

static NSString *const kSPKProfileDefaultCopyInfoKey = @"profile_action_btn_default_copy_info_action";
static NSString *const kSPKProfileCopyInfoID = @"id";
static NSString *const kSPKProfileCopyInfoUsername = @"username";
static NSString *const kSPKProfileCopyInfoName = @"name";
static NSString *const kSPKProfileCopyInfoBio = @"bio";
static NSString *const kSPKProfileCopyInfoLink = @"link";
static CGFloat const kSPKProfileSettingsMenuIconPointSize = 22.0;

static UIImage *SPKProfileSettingsMenuIcon(NSString *resourceName) {
    return [SPKAssetUtils instagramIconNamed:resourceName pointSize:kSPKProfileSettingsMenuIconPointSize];
}

static UICommand *SPKProfileDefaultCopyInfoCommand(NSString *title, NSString *resourceName, NSString *value) {
    UIImage *image = SPKProfileSettingsMenuIcon(resourceName);
    return [UICommand commandWithTitle:title
                                 image:image
                                action:@selector(menuChanged:)
                          propertyList:@{
                              @"defaultsKey" : kSPKProfileDefaultCopyInfoKey,
                              @"value" : value,
                              @"iconName" : resourceName
                          }];
}

static UIMenu *SPKProfileDefaultCopyInfoMenu(void) {
    return [UIMenu menuWithChildren:@[
        SPKProfileDefaultCopyInfoCommand(@"ID", @"key", kSPKProfileCopyInfoID),
        SPKProfileDefaultCopyInfoCommand(@"Username", @"username", kSPKProfileCopyInfoUsername),
        SPKProfileDefaultCopyInfoCommand(@"Name", @"text", kSPKProfileCopyInfoName),
        SPKProfileDefaultCopyInfoCommand(@"Bio", @"caption", kSPKProfileCopyInfoBio),
        SPKProfileDefaultCopyInfoCommand(@"Profile link", @"link", kSPKProfileCopyInfoLink)
    ]];
}

static NSString *const kSPKFollowIndicatorModeKey = @"profile_follow_indicator_mode";
static NSString *const kSPKFollowIndicatorModeOff = @"off";
static NSString *const kSPKFollowIndicatorModeText = @"text";
static NSString *const kSPKFollowIndicatorModeIcon = @"icon";
static NSString *const kSPKFollowIndicatorModeIconText = @"icontext";

// Mirrors FollowIndicator.x: no default is registered for the mode key, so an
// empty value means "use the legacy on/off bool" for pre-mode-menu users.
static NSString *SPKFollowIndicatorEffectiveMode(void) {
    NSString *mode = [SPKUtils getStringPref:kSPKFollowIndicatorModeKey];
    if (mode.length > 0)
        return mode;
    return [SPKUtils getBoolPref:@"profile_follow_indicator"] ? kSPKFollowIndicatorModeText
                                                              : kSPKFollowIndicatorModeOff;
}

static NSString *const kSPKFollowIndicatorColorfulKey = @"profile_follow_indicator_colorful";

// Mirrors FollowIndicator.x: no default is registered, so a never-set value
// falls back to the legacy bool (pre-menu enabled users keep colored).
static BOOL SPKFollowIndicatorColorfulEnabled(void) {
    id value = SPKPreferenceObjectForKey(kSPKFollowIndicatorColorfulKey);
    if (value == nil)
        return [SPKUtils getBoolPref:@"profile_follow_indicator"];
    return [value boolValue];
}

// No per-item icons: the menu is a plain title list. The cell keeps a static
// leading icon instead of reflecting the selection.
static UICommand *SPKFollowIndicatorModeCommand(NSString *title, NSString *value, NSString *iconName) {
    return [UICommand commandWithTitle:title
                                 image:nil
                                action:@selector(menuChanged:)
                          propertyList:@{
                              @"defaultsKey" : kSPKFollowIndicatorModeKey,
                              @"value" : value,
                              @"iconName" : iconName
                          }];
}

static UIMenu *SPKFollowIndicatorModeMenu(void) {
    return [UIMenu menuWithChildren:@[
        SPKFollowIndicatorModeCommand(@"Off", kSPKFollowIndicatorModeOff, @"circle_off"),
        SPKFollowIndicatorModeCommand(@"Icon", kSPKFollowIndicatorModeIcon, @"user_check"),
        SPKFollowIndicatorModeCommand(@"Text", kSPKFollowIndicatorModeText, @"text"),
        SPKFollowIndicatorModeCommand(@"Icon + text", kSPKFollowIndicatorModeIconText, @"users")
    ]];
}

@implementation SPKProfileSettingsProvider

+ (SPKSetting *)rootSetting {
    return SPKTopicNavigationSetting(@"Profile", @"user_circle", 24.0, @[
        SPKTopicSection(@"Header", @[
            ({
                SPKSetting *fullRes = [SPKSetting switchCellWithTitle:@"Full-resolution photo"
                                                                 icon:SPKSettingsIcon(@"hd")
                                                          defaultsKey:@"profile_full_res_photo"
                                                      requiresRestart:YES];
                fullRes.helpText = @"Loads the original profile picture in the header instead of the small square Instagram serves.";
                fullRes.searchKeywords = @"profile picture resolution hd avatar";
                fullRes;
            }),
            ({
                SPKSetting *row = [SPKSetting switchCellWithTitle:@"Hold photo to enlarge"
                                       icon:SPKSettingsIcon(@"expand")
                                defaultsKey:@"profile_photo_zoom"];
                row.helpText = @"Long-press the profile picture on a profile page to open it full screen. With a story ring and Preview without being seen on, the story preview comes first.";
                row.searchKeywords = @"expand photo profile picture zoom";
                row;
            }),
            ({
                SPKSetting *row = [SPKSetting switchCellWithTitle:@"Exact follower count"
                                                             icon:SPKSettingsIcon(@"hashtag")
                                                      defaultsKey:@"profile_exact_follower_count"];
                row.helpText = @"Shows the full follower count in the profile header, in your device's number format.";
                row.searchKeywords = @"followers number count full exact";
                row;
            }),
            ({
                SPKSetting *mode = [SPKSetting menuCellWithTitle:@"Follows you badge"
                                                            icon:SPKSettingsIcon(@"user_check")
                                                            menu:SPKFollowIndicatorModeMenu()];
                mode.helpText = @"Marks profiles that already follow you, as an icon, a label, or both.";
                mode.searchKeywords = @"following indicator follows back";
                mode.accessoryTextProvider = ^NSString * {
                    NSString *value = SPKFollowIndicatorEffectiveMode();
                    if ([value isEqualToString:kSPKFollowIndicatorModeText])
                        return @"Text";
                    if ([value isEqualToString:kSPKFollowIndicatorModeIcon])
                        return @"Icon";
                    if ([value isEqualToString:kSPKFollowIndicatorModeIconText])
                        return @"Icon + text";
                    return @"Off";
                };
                mode;
            }),
            ({
                // Off (default) = Instagram's native gray for both states, so it
                // doesn't stand out as modded. On = the colored green/red. Uses a
                // custom value provider so the legacy fallback (pre-menu users who
                // had the indicator on keep colored) is reflected accurately.
                SPKSetting *colorful = [SPKSetting switchCellWithTitle:@"Colored badge"
                                                                  icon:SPKSettingsIcon(@"palette")
                                                           defaultsKey:kSPKFollowIndicatorColorfulKey];
                colorful.helpText = @"Shows that badge in green or red instead of gray.";
                colorful.searchKeywords = @"colorful indicator green red";
                colorful.switchValueProvider = ^BOOL {
                    return SPKFollowIndicatorColorfulEnabled();
                };
                colorful.switchChangeHandler = ^(BOOL isOn) {
                    SPKPreferenceSetObject(@(isOn), kSPKFollowIndicatorColorfulKey);
                    [[NSNotificationCenter defaultCenter] postNotificationName:SPKFollowIndicatorDidChangeNotification object:nil];
                };
                colorful.hiddenProvider = ^BOOL {
                    return [SPKFollowIndicatorEffectiveMode() isEqualToString:kSPKFollowIndicatorModeOff];
                };
                colorful.requirementText = @"Turn on Follows you badge";
                colorful;
            })],
                        @"Hold photo to enlarge opens a profile picture full screen. Follows you badge shows, under the stats, "
                        @"whether a profile follows you; it stays Instagram's gray unless Colored badge is on."),
        SPKTopicSection(@"Layout", @[
            ({
                SPKSetting *row = [SPKSetting switchCellWithTitle:@"Hide Notes bubble"
                                       icon:SPKSettingsIcon(@"notes")
                                defaultsKey:@"profile_hide_notes_bubble"];
                row.helpText = @"Removes the note bubble above your own profile picture.";
                row;
            }),
            ({
                SPKSetting *row = [SPKSetting switchCellWithTitle:@"Hide Threads badge"
                                       icon:SPKSettingsIcon(@"threads")
                                defaultsKey:@"profile_hide_threads_btn"];
                row.helpText = @"Removes the Threads badge from the profile header.";
                row.searchKeywords = @"hide threads button";
                row;
            }),
            ({
                SPKSetting *row = [SPKSetting switchCellWithTitle:@"Square grid"
                                                             icon:SPKSettingsIcon(@"grid_square")
                                                      defaultsKey:@"profile_square_grid"];
                row.helpText = @"Shows the posts and tagged grids as squares instead of the taller 3:4 layout, with a square grid tab icon. Reopen a profile to apply.";
                row.searchKeywords = @"square grid tiles posts tagged 3:4 ratio";
                row;
            })
        ],
                        nil),
        // Convention v1.2 gate row — see SPKToggleMenu.h.
        SPKTopicSection(@"", @[
            SPKActionButtonRowSetting(@"profile_action_btn",
                                      @[
                [SPKSetting switchCellWithTitle:@"Show action button"
                                           icon:SPKSettingsIcon(@"action")
                                    defaultsKey:@"profile_action_btn"],
                SPKActionButtonDefaultActionNavigationSetting(SPKActionButtonSourceProfile),
                SPKActionButtonConfigurationNavigationSetting(SPKActionButtonSourceProfile, @"Profile", SPKActionButtonSupportedActionsForSource(SPKActionButtonSourceProfile), SPKActionButtonDefaultSectionsForSource(SPKActionButtonSourceProfile)),
                ({
                    SPKSetting *copyInfo = SPKSettingApplySelectedMenuIcon([SPKSetting menuCellWithTitle:@"Copy info default" icon:SPKSettingsIcon(@"copy") menu:SPKProfileDefaultCopyInfoMenu()], SPKSettingsIcon(@"copy"));
                    copyInfo.helpText = @"What the Copy info action copies.";
                    copyInfo.searchKeywords = @"what copy info copies username name bio link id";
                    copyInfo;
                })
        
                                      ]),
            SPKToggleMenuRowSetting(@"Confirmations", @"circle_check", @[
                [SPKToggleMenuItem itemWithTitle:@"Follow"
                                        iconName:@"user_follow"
                                     defaultsKey:@"profile_confirm_follow"],
                [SPKToggleMenuItem itemWithTitle:@"Unfollow"
                                        iconName:@"user_unfollow"
                                     defaultsKey:@"profile_confirm_unfollow"],
                [SPKToggleMenuItem itemWithTitle:@"Follow requests"
                                        iconName:@"user_request"
                                     defaultsKey:@"msgs_confirm_follow_request"],
            ])
        ],
                        nil)
    ]);
}

@end
