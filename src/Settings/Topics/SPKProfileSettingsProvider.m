#import "SPKProfileSettingsProvider.h"

#import "../../App/SPKStartupHooks.h"
#import "../../AssetUtils.h"
#import "../../Features/Profile/FollowIndicator.h"
#import "../../Features/Profile/FollowListVisibility.h"
#import "../../Shared/ActionButton/SPKActionButtonConfiguration.h"
#import "../../Shared/UI/SPKDialog.h"
#import "../../Utils.h"
#import "../SPKToggleMenu.h"
#import "../SPKTopicSettingsSupport.h"
#import "SPKProfilePicture.h"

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

static void SPKSetFollowIndicatorMode(NSString *mode) {
    SPKPreferenceSetObject(mode, kSPKFollowIndicatorModeKey);
    SPKInstallEnabledFeatureHooks();
    [[NSNotificationCenter defaultCenter] postNotificationName:SPKFollowIndicatorDidChangeNotification object:nil];
}

// One half of the badge as a switch. Neither half shown is the badge turned off.
static SPKSetting *SPKFollowIndicatorPartSetting(NSString *title, NSString *iconName, NSString *part, NSString *otherPart) {
    SPKSetting *row = [SPKSetting switchCellWithTitle:title icon:SPKSettingsIcon(iconName) defaultsKey:kSPKFollowIndicatorModeKey];
    row.switchValueProvider = ^BOOL {
        NSString *mode = SPKFollowIndicatorEffectiveMode();
        return [mode isEqualToString:part] || [mode isEqualToString:kSPKFollowIndicatorModeIconText];
    };
    row.switchChangeHandler = ^(BOOL isOn) {
        NSString *mode = SPKFollowIndicatorEffectiveMode();
        BOOL other = [mode isEqualToString:otherPart] || [mode isEqualToString:kSPKFollowIndicatorModeIconText];
        SPKSetFollowIndicatorMode(isOn ? (other ? kSPKFollowIndicatorModeIconText : part) : (other ? otherPart : kSPKFollowIndicatorModeOff));
    };
    row.hiddenProvider = ^BOOL {
        return [SPKFollowIndicatorEffectiveMode() isEqualToString:kSPKFollowIndicatorModeOff];
    };
    return row;
}

// A setting of the Instagram account, not of the app: the switch asks Instagram for it.
static SPKSetting *SPKFollowListsSetting(void) {
    SPKSetting *row = [SPKSetting switchCellWithTitle:@"Follower lists" icon:SPKSettingsIcon(@"users") defaultsKey:@""];
    row.helpText = @"Off, nobody else can open the lists of who follows you and who you follow. Instagram applies it to your account, so it holds even without PrimeGram.";
    row.searchKeywords = @"hide followers following list private";
    row.switchValueProvider = ^BOOL {
        return !SPKFollowListsAreHidden();
    };
    row.switchChangeHandler = ^(BOOL isOn) {
        SPKFollowListsSetHidden(!isOn, ^{
            UIViewController *presenter = SPKSettingsTopPresenter();
            SPKSettingsReloadPresenter(presenter);
            [SPKDialog presentFromController:presenter
                                       title:@"Nothing changed"
                                     message:@"Instagram refused to change who can see your follower lists."
                                     actions:@[ [SPKDialogAction actionWithTitle:@"OK" style:SPKDialogActionStyleCancel handler:nil] ]];
        });
    };
    return row;
}

@implementation SPKProfileSettingsProvider

// The switches the picture makes of the badge menu: shown or not, and each of its halves.
+ (void)addBadgeSwitchesTo:(SPKProfilePictureRows *)rows {
    rows.followsBadge = [SPKSetting switchCellWithTitle:@"Follows you badge" icon:SPKSettingsIcon(@"user_check") defaultsKey:kSPKFollowIndicatorModeKey];
    rows.followsBadge.helpText = @"Marks profiles that already follow you, as an icon, a label, or both.";
    rows.followsBadge.switchValueProvider = ^BOOL {
        return ![SPKFollowIndicatorEffectiveMode() isEqualToString:kSPKFollowIndicatorModeOff];
    };
    rows.followsBadge.switchChangeHandler = ^(BOOL isOn) {
        SPKSetFollowIndicatorMode(isOn ? kSPKFollowIndicatorModeIconText : kSPKFollowIndicatorModeOff);
    };
    rows.badgeIcon = SPKFollowIndicatorPartSetting(@"Icon", @"user_check", kSPKFollowIndicatorModeIcon, kSPKFollowIndicatorModeText);
    rows.badgeText = SPKFollowIndicatorPartSetting(@"Text", @"text", kSPKFollowIndicatorModeText, kSPKFollowIndicatorModeIcon);
}

+ (SPKSetting *)rootSetting {
    SPKSetting *fullRes = [SPKSetting switchCellWithTitle:@"Full-resolution photo"
                                                     icon:SPKSettingsIcon(@"hd")
                                              defaultsKey:@"profile_full_res_photo"
                                          requiresRestart:YES];
    fullRes.helpText = @"Loads the original profile picture in the header instead of the small square Instagram serves.";
    fullRes.searchKeywords = @"profile picture resolution hd avatar";

    SPKSetting *enlarge = [SPKSetting switchCellWithTitle:@"Hold photo to enlarge"
                                                     icon:SPKSettingsIcon(@"expand")
                                              defaultsKey:@"profile_photo_zoom"];
    enlarge.helpText = @"Long-press the profile picture on a profile page to open it full screen. With a story ring and Preview without being seen on, the story preview comes first.";
    enlarge.searchKeywords = @"expand photo profile picture zoom";

    // Search shows the badge as this menu; the picture splits it into switches.
    SPKSetting *badgeMenu = [SPKSetting menuCellWithTitle:@"Follows you badge"
                                                     icon:SPKSettingsIcon(@"user_check")
                                                     menu:SPKFollowIndicatorModeMenu()];
    badgeMenu.helpText = @"Marks profiles that already follow you, as an icon, a label, or both.";
    badgeMenu.searchKeywords = @"following indicator follows back";
    badgeMenu.accessoryTextProvider = ^NSString * {
        NSString *value = SPKFollowIndicatorEffectiveMode();
        if ([value isEqualToString:kSPKFollowIndicatorModeText])
            return @"Text";
        if ([value isEqualToString:kSPKFollowIndicatorModeIcon])
            return @"Icon";
        if ([value isEqualToString:kSPKFollowIndicatorModeIconText])
            return @"Icon + text";
        return @"Off";
    };

    SPKProfilePictureRows *shown = [SPKProfilePictureRows new];
    [self addBadgeSwitchesTo:shown];

    // Off (default) = Instagram's native gray for both states, so it doesn't stand out as
    // modded. The value provider reflects the legacy fallback: users who had the indicator
    // on before the menu existed keep it colored.
    shown.coloredBadge = [SPKSetting switchCellWithTitle:@"Colored badge"
                                                    icon:SPKSettingsIcon(@"palette")
                                             defaultsKey:kSPKFollowIndicatorColorfulKey];
    shown.coloredBadge.helpText = @"Shows that badge in green or red instead of gray.";
    shown.coloredBadge.searchKeywords = @"colorful indicator green red";
    shown.coloredBadge.switchValueProvider = ^BOOL {
        return SPKFollowIndicatorColorfulEnabled();
    };
    shown.coloredBadge.switchChangeHandler = ^(BOOL isOn) {
        SPKPreferenceSetObject(@(isOn), kSPKFollowIndicatorColorfulKey);
        [[NSNotificationCenter defaultCenter] postNotificationName:SPKFollowIndicatorDidChangeNotification object:nil];
    };
    shown.coloredBadge.hiddenProvider = ^BOOL {
        return [SPKFollowIndicatorEffectiveMode() isEqualToString:kSPKFollowIndicatorModeOff];
    };
    shown.coloredBadge.requirementText = @"Turn on Follows you badge";

    shown.notesBubble = SPKVisibleSwitchSetting(@"Notes bubble", @"notes", @"profile_hide_notes_bubble", @"hide notes bubble");
    shown.notesBubble.helpText = @"Off removes the note bubble above your own profile picture.";
    shown.threadsBadge = SPKVisibleSwitchSetting(@"Threads badge", @"threads", @"profile_hide_threads_btn", @"hide threads badge button");
    shown.threadsBadge.helpText = @"Off removes the Threads badge from the profile header.";
    // A second way to a switch of Ads & suggestions.
    shown.suggestedAccounts = SPKVisibleSwitchSetting(@"Suggested accounts", @"users", @"general_hide_suggested_users_profile", nil);
    shown.actionButton = SPKActionButtonPictureSetting(@"profile_action_btn");

    shown.exactFollowers = [SPKSetting switchCellWithTitle:@"Exact follower count"
                                                      icon:SPKSettingsIcon(@"hashtag")
                                               defaultsKey:@"profile_exact_follower_count"];
    shown.exactFollowers.helpText = @"Shows the full follower count in the profile header, in your device's number format.";
    shown.exactFollowers.searchKeywords = @"followers number count full exact";
    shown.squareGrid = [SPKSetting switchCellWithTitle:@"Square grid"
                                                  icon:SPKSettingsIcon(@"grid_square")
                                           defaultsKey:@"profile_square_grid"];
    shown.squareGrid.helpText = @"Shows the posts and tagged grids as squares instead of the taller 3:4 layout, with a square grid tab icon. Reopen a profile to apply.";
    shown.squareGrid.searchKeywords = @"square grid tiles posts tagged 3:4 ratio";

    return SPKTopicNavigationSetting(@"Profile", @"user_circle", 24.0, @[
        SPKTopicPictureSection(@[ badgeMenu, shown.coloredBadge, shown.notesBubble, shown.threadsBadge ], @[ shown.suggestedAccounts ],
                               ^SPKSettingsPictureView * {
                                   return [[SPKProfilePicture alloc] initWithRows:shown];
                               }),
        SPKTopicSection(@"Photo", @[ enlarge, fullRes ], nil),
        SPKTopicSection(@"Layout", @[ shown.exactFollowers, shown.squareGrid ], nil),
        SPKTopicSection(@"Your profile", @[ SPKFollowListsSetting() ], nil),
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
