#import "SPKProfileSettingsProvider.h"

#import "../../App/SPKStartupHooks.h"
#import "../../AssetUtils.h"
#import "../../Features/Profile/FollowIndicator.h"
#import "../../Features/Profile/FollowListVisibility.h"
#import "../../Shared/UI/SPKDialog.h"
#import "../../Utils.h"
#import "../SPKTopicSettingsSupport.h"
#import "SPKProfilePicture.h"

static NSString *const kSPKFollowIndicatorModeKey = @"profile_follow_indicator_mode";
static NSString *const kSPKFollowIndicatorModeOff = @"off";
static NSString *const kSPKFollowIndicatorModeText = @"text";
static NSString *const kSPKFollowIndicatorModeIcon = @"icon";
static NSString *const kSPKFollowIndicatorModeIconText = @"icontext";

// No value yet: follows the older on/off setting, as FollowIndicator.x does.
static NSString *SPKFollowIndicatorEffectiveMode(void) {
    NSString *mode = [SPKUtils getStringPref:kSPKFollowIndicatorModeKey];
    if (mode.length > 0)
        return mode;
    return [SPKUtils getBoolPref:@"profile_follow_indicator"] ? kSPKFollowIndicatorModeText
                                                              : kSPKFollowIndicatorModeOff;
}

static NSString *const kSPKFollowIndicatorColorfulKey = @"profile_follow_indicator_colorful";

// No value yet: follows the older on/off setting, as FollowIndicator.x does.
static BOOL SPKFollowIndicatorColorfulEnabled(void) {
    id value = SPKPreferenceObjectForKey(kSPKFollowIndicatorColorfulKey);
    if (value == nil)
        return [SPKUtils getBoolPref:@"profile_follow_indicator"];
    return [value boolValue];
}

static UIMenu *SPKFollowIndicatorModeMenu(void) {
    return [UIMenu menuWithChildren:@[
        SPKChoiceCommand(@"Off", nil, kSPKFollowIndicatorModeKey, kSPKFollowIndicatorModeOff, NO),
        SPKChoiceCommand(@"Icon", nil, kSPKFollowIndicatorModeKey, kSPKFollowIndicatorModeIcon, NO),
        SPKChoiceCommand(@"Text", nil, kSPKFollowIndicatorModeKey, kSPKFollowIndicatorModeText, NO),
        SPKChoiceCommand(@"Icon + text", nil, kSPKFollowIndicatorModeKey, kSPKFollowIndicatorModeIconText, NO)
    ]];
}

static void SPKSetFollowIndicatorMode(NSString *mode) {
    SPKPreferenceSetObject(mode, kSPKFollowIndicatorModeKey);
    SPKInstallEnabledFeatureHooks();
    [[NSNotificationCenter defaultCenter] postNotificationName:SPKFollowIndicatorDidChangeNotification object:nil];
}

// Half of the badge, as a switch. With neither half, the badge is off.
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

// A setting of the Instagram account: the switch asks Instagram for it.
static SPKSetting *SPKFollowListsSetting(void) {
    SPKSetting *row = [SPKSetting switchCellWithTitle:@"Follower and following lists" icon:SPKSettingsIcon(@"users") defaultsKey:@""];
    row.helpText = @"Lets other people see who you follow and who follows you. This changes your Instagram account.";
    row.searchKeywords = @"hide followers following list private";
    row.invertsSwitchValue = YES;
    SPKSettingApplyState(row, @"Others can open them", @"Nobody else can open them");
    row.switchValueProvider = ^BOOL {
        return !SPKFollowListsAreHidden();
    };
    row.switchChangeHandler = ^(BOOL isOn) {
        SPKFollowListsSetHidden(!isOn, ^{
            SPKSettingsRefreshOpenPages();
            [SPKDialog presentFromController:SPKSettingsTopPresenter()
                                       title:@"Nothing changed"
                                     message:@"Instagram refused to change who can see your follower and following lists."
                                     actions:@[ [SPKDialogAction actionWithTitle:@"OK" style:SPKDialogActionStyleCancel handler:nil] ]];
        });
    };
    return row;
}

@implementation SPKProfileSettingsProvider

// The badge as switches: shown or not, and each half.
+ (void)addBadgeSwitchesTo:(SPKProfilePictureRows *)rows {
    rows.followsBadge = [SPKSetting switchCellWithTitle:@"Follows you badge" icon:SPKSettingsIcon(@"user_check") defaultsKey:kSPKFollowIndicatorModeKey];
    rows.followsBadge.helpText = @"Shows on a profile whether that person follows you, with an icon, a text, or both.";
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
    SPKSetting *enlarge = [SPKSetting switchCellWithTitle:@"Hold photo to enlarge"
                                                     icon:SPKSettingsIcon(@"expand")
                                              defaultsKey:@"profile_photo_zoom"];
    enlarge.helpText = @"Opens a profile photo full screen when you hold it. If a story preview opens instead, the photo is in its menu.";
    enlarge.holdPlace = @"The photo of a profile";
    enlarge.searchKeywords = @"expand photo profile picture zoom";
    SPKSettingApplyState(enlarge, @"Hold the photo of any profile", nil);

    // The search shows one menu; the picture shows switches.
    SPKSetting *badgeMenu = [SPKSetting menuCellWithTitle:@"Follows you badge"
                                                     icon:SPKSettingsIcon(@"user_check")
                                                     menu:SPKFollowIndicatorModeMenu()];
    badgeMenu.helpText = @"Shows on a profile whether that person follows you, with an icon, a text, or both.";
    badgeMenu.searchKeywords = @"following indicator follows back";
    badgeMenu.menuValueProvider = ^NSString * {
        return SPKFollowIndicatorEffectiveMode();
    };
    badgeMenu.menuChangeHandler = ^(NSString *value) {
        SPKSetFollowIndicatorMode(value);
    };
    SPKProfilePictureRows *shown = [SPKProfilePictureRows new];
    [self addBadgeSwitchesTo:shown];

    shown.fullResolution = [SPKSetting switchCellWithTitle:@"Full-resolution photo"
                                                      icon:SPKSettingsIcon(@"hd")
                                               defaultsKey:@"profile_full_res_photo"
                                           requiresRestart:YES];
    shown.fullResolution.helpText = @"Shows the original photo of a profile instead of Instagram's small one.";
    shown.fullResolution.searchKeywords = @"profile picture resolution hd avatar";
    SPKSettingApplyState(shown.fullResolution, @"The original photo", @"Instagram's small photo");

    // Off keeps Instagram's gray.
    shown.coloredBadge = [SPKSetting switchCellWithTitle:@"Colored badge"
                                                    icon:SPKSettingsIcon(@"palette")
                                             defaultsKey:kSPKFollowIndicatorColorfulKey];
    shown.coloredBadge.helpText = @"Colors the badge: green when they follow you, red when they don't.";
    SPKSettingApplyState(shown.coloredBadge, @"Green or red", @"Gray");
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
    shown.notesBubble.helpText = @"Shows the note above a profile photo.";
    shown.threadsBadge = SPKVisibleSwitchSetting(@"Threads badge", @"threads", @"profile_hide_threads_btn", @"hide threads badge button");
    shown.threadsBadge.helpText = @"Shows the Threads badge at the top of a profile.";
    // The same switch as on Ads & suggestions.
    shown.suggestedAccounts = SPKVisibleSwitchSetting(@"Suggested accounts", @"users", @"general_hide_suggested_users_profile", nil);
    shown.suggestedAccounts.helpText = @"Shows the accounts Instagram suggests on a profile.";
    shown.actionButton = SPKActionButtonSwitchSetting(@"profile_action_btn");

    shown.exactFollowers = [SPKSetting switchCellWithTitle:@"Exact follower count"
                                                      icon:SPKSettingsIcon(@"hashtag")
                                               defaultsKey:@"profile_exact_follower_count"];
    shown.exactFollowers.helpText = @"Shows the exact number of followers instead of a rounded one.";
    SPKSettingApplyState(shown.exactFollowers, @"The whole number", @"Rounded, as Instagram does");
    shown.exactFollowers.searchKeywords = @"followers number count full exact";
    shown.squareGrid = [SPKSetting switchCellWithTitle:@"Square grid"
                                                  icon:SPKSettingsIcon(@"grid_square")
                                           defaultsKey:@"profile_square_grid"];
    shown.squareGrid.helpText = @"Shows square posts instead of tall ones. Reopen a profile to see it.";
    SPKSettingApplyState(shown.squareGrid, @"Reopen a profile to see it", @"Reopen a profile to see it");
    shown.squareGrid.searchKeywords = @"square grid tiles posts tagged 3:4 ratio";

    SPKSetting *confirmations = SPKConfirmationsSetting(@[
        SPKSwitchSetting(@"Follow", @"user_follow", @"profile_confirm_follow"),
        SPKSwitchSetting(@"Unfollow", @"user_unfollow", @"profile_confirm_unfollow"),
        SPKSwitchSetting(@"Follow requests", @"user_request", @"msgs_confirm_follow_request")
    ]);

    return SPKTopicNavigationSetting(@"Profile", @"user_circle", 24.0, @[
        SPKTopicPictureSection(@[
            badgeMenu, shown.coloredBadge, shown.notesBubble, shown.threadsBadge, shown.actionButton, shown.fullResolution, shown.exactFollowers, shown.squareGrid
        ],
                               @[ shown.suggestedAccounts ],
                               ^SPKSettingsPictureView * {
                                   return [[SPKProfilePicture alloc] initWithRows:shown];
                               }),
        SPKTopicSection(@"Behavior", @[ enlarge, SPKFollowListsSetting() ], nil),
        SPKTopicSection(@"", @[ SPKActionButtonRowSetting(SPKActionButtonSourceProfile), confirmations ], nil),
    ]);
}

@end
