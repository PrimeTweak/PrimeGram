#import "SPKNotificationSettingsProvider.h"
#import "../../Shared/UI/SPKNotificationCenter.h"
#import "../../AssetUtils.h"
#import "../../Shared/Avatars/SPKAvatarCache.h"
#import "../../Utils.h"
#import "../SPKPreferences.h"
#import "../SPKTopicSettingsSupport.h"

@implementation SPKNotificationSettingsProvider

// One switch per group of notifications. `alone` picks those that have a row of their own.
+ (NSArray<SPKSetting *> *)spk_sectionRowsAlone:(BOOL)alone {
    NSDictionary<NSString *, NSString *> *icons = @{
        @"Action Buttons" : @"action",
        @"Auto-Save" : @"download",
        @"Stories" : @"story",
        @"Messages" : @"messages",
        @"Instants" : @"instants",
        @"Profile" : @"user_circle",
        @"Comments" : @"comment",
        @"Media" : @"zoom",
        @"Gallery" : @"sparkle_gallery",
        @"Settings & Tools" : @"settings",
        @"Setting changes" : @"sliders",
    };
    // Only the label changes: the setting is named after the original title.
    NSDictionary<NSString *, NSString *> *displayTitles = @{
        @"Action Buttons" : @"Action buttons",
        @"Auto-Save" : @"Auto-save",
        @"Media" : @"Full screen",
        @"Settings & Tools" : @"Settings & tools",
    };

    NSDictionary<NSString *, NSString *> *helpTexts = @{
        @"Action Buttons" : @"Shows a banner for downloads and copies.",
        @"Media" : @"Shows a banner for what you do full screen, trims and photo edits included.",
        @"Setting changes" : @"Shows what a switch does each time you change it.",
    };

    NSMutableArray<SPKSetting *> *rows = [NSMutableArray array];
    for (NSDictionary *section in SPKNotificationPreferenceSections()) {
        if ([section[@"alone"] boolValue] != alone)
            continue;
        NSString *title = section[@"title"] ?: @"";
        NSString *sentenceCased = title.length > 1
            ? [[[title substringToIndex:1] uppercaseString]
                  stringByAppendingString:[[title substringFromIndex:1] lowercaseString]]
            : title;

        SPKSetting *row = [SPKSetting switchCellWithTitle:displayTitles[title] ?: sentenceCased
                                                 subtitle:@""
                                                     icon:SPKSettingsIcon(icons[title] ?: @"notification")
                                              defaultsKey:SPKPrefNotificationSectionKey(SPKNotificationSectionIdentifier(title))];
        row.userInfo = @{@"defaultValue" : @YES};
        row.searchKeywords = displayTitles[title] ? title.lowercaseString : nil;
        row.helpText = helpTexts[title];
        [rows addObject:row];
    }
    return [rows copy];
}

static UIImage *SPKNotificationPreviewPicture(void) {
    CGRect frame = CGRectMake(0.0, 0.0, 36.0, 36.0);
    return [[[UIGraphicsImageRenderer alloc] initWithSize:frame.size] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [[SPKUtils SPKColor_InstagramSecondaryBackground] setFill];
        [context fillRect:frame];
        [[SPKAssetUtils instagramIconNamed:@"photo" pointSize:20.0] drawInRect:CGRectInset(frame, 8.0, 8.0)];
    }];
}

// Shows each kind of banner in turn, whatever is turned off above.
+ (void)spk_showNextNotificationPreview {
    static NSUInteger kind = 0;
    void (^nothing)(void) = ^{
    };
    SPKNotificationPillView *(^message)(NSString *, NSString *, NSString *) = ^(NSString *title, NSString *subtitle, NSString *icon) {
        return [SPKNotificationPillView messagePillWithTitle:title subtitle:subtitle icon:SPKNotificationIconNamed(icon)];
    };

    SPKNotificationPillView *pill = nil;
    switch (kind++ % 5) {
    case 0:
        pill = message(@"Copied link", nil, @"link");
        break;
    case 1:
        pill = message(@"Home tab refresh off", @"Tapping Home only scrolls up", @"arrow_cw");
        break;
    case 2:
        pill = message(@"Could not download", @"The connection was lost.", @"error");
        [pill setActionTitle:@"Retry" handler:nothing];
        break;
    case 3:
        pill = message(@"Saved to Photos", nil, @"photo");
        [pill setPicture:SPKNotificationPreviewPicture() round:NO];
        [pill setActionTitle:@"View" handler:nothing];
        break;
    default: {
        NSString *pk = [SPKUtils currentUserPK];
        pill = message(@"Someone is online", nil, @"user");
        [pill setPicture:pk ? [[SPKAvatarCache shared] cachedImageForPK:pk] : nil round:YES];
        [pill setActionTitle:@"Open" handler:nothing];
        break;
    }
    }
    [[SPKNotificationCenter shared] showPill:pill];
}

+ (SPKSetting *)instagramBannersSetting {
    SPKSetting *senderName = SPKVisibleSwitchSetting(@"Sender name", @"user", @"notifs_ig_hide_sender", @"hide sender name picture message notification privacy");
    senderName.helpText = @"Shows who wrote, with their picture.";

    SPKSetting *messageText = SPKVisibleSwitchSetting(@"Message text", @"comment", @"notifs_ig_hide_text", @"hide message text preview notification privacy");
    messageText.helpText = @"Shows what the message says.";

    SPKSetting *sound = SPKVisibleSwitchSetting(@"Sound", @"volume", @"notifs_ig_mute_sound", @"mute sound silent in-app notification");
    sound.helpText = @"Plays a sound with Instagram's banners.";

    SPKSetting *banners = SPKGroupSetting(@"Instagram banners", @"app", SPKGroupWordingThings, @[ senderName, messageText, sound ]);
    banners.helpText = @"Sets the banners you get inside Instagram. The lock screen doesn't change.";
    banners.searchKeywords = @"from instagram notifications";
    return banners;
}

+ (NSArray *)sections {
    SPKSetting *primeGramBanners = SPKGroupSetting(@"PrimeGram banners", @"notification", SPKGroupWordingBanners, [self spk_sectionRowsAlone:NO]);
    primeGramBanners.helpText = @"Chooses which PrimeGram banners you see.";
    primeGramBanners.searchKeywords = @"show for notifications toast";

    SPKSetting *settingChanges = [self spk_sectionRowsAlone:YES].firstObject;
    settingChanges.searchKeywords = @"toggle switch pop-up popup message on off";
    SPKSettingApplyState(settingChanges, @"Like this one, after each switch", nil);

    SPKSetting *position = [SPKSetting menuCellWithTitle:@"Position" icon:SPKSettingsIcon(@"pin") menu:SPKNotificationPillPositionMenu()];
    position.helpText = @"Chooses where PrimeGram's banners appear: top or bottom.";
    position.searchKeywords = @"banner style position top bottom toast";
    // The arrow shows where the banner comes from.
    SPKSettingApplySelectedMenuIcon(position, SPKSettingsIcon(@"arrow_down"));

    SPKSetting *duration = [SPKSetting stepperCellWithTitle:@"Duration" icon:SPKSettingsIcon(@"clock") defaultsKey:kSPKNotificationPillDurationKey min:0.5 max:5.0 step:0.25 unit:@" s"];
    duration.helpText = @"Chooses how long a banner stays on screen.";
    duration.searchKeywords = @"dismiss after seconds banner";

    SPKSetting *progress = [SPKSetting menuCellWithTitle:@"Progress details" icon:SPKSettingsIcon(@"download") menu:SPKNotificationProgressSubtitleStyleMenu()];
    progress.helpText = @"Chooses what shows under a download: the percentage, the size, or both.";
    progress.searchKeywords = @"download progress percent bytes size";

    SPKSetting *haptics = SPKSwitchSetting(@"Haptics with banners", @"haptics", kSPKNotificationHapticsEnabledKey);
    haptics.helpText = @"Vibrates when a banner shows. Needs Haptics, in Interface.";
    haptics.icon = SPKSettingsHapticsIcon();
    haptics.searchKeywords = @"vibration vibrate feedback";
    SPKSettingApplyState(haptics, @"A vibration with each banner", @"Banners never vibrate");

    SPKSetting *test = [SPKSetting buttonCellWithTitle:@"Test banner"
                                              subtitle:nil
                                                  icon:SPKSettingsIcon(@"beaker")
                                                action:^{
                                                    [self spk_showNextNotificationPreview];
                                                }];
    test.searchKeywords = @"test notification preview";

    return @[
        SPKTopicSection(@"Show", @[ primeGramBanners, [self instagramBannersSetting], settingChanges ], nil),
        SPKTopicSection(@"Appearance", @[ position, duration, progress, haptics ], nil),
        SPKTopicSection(@"", @[ test ], nil)
    ];
}

@end
