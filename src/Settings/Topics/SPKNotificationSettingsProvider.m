#import "SPKNotificationSettingsProvider.h"
#import "../../Shared/UI/SPKNotificationCenter.h"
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
        @"Action Buttons" : @"Downloads and copies.",
        @"Setting changes" : @"Says what a switch of these settings does now.",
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

+ (void)spk_showNextNotificationPreview {
    static NSUInteger toneIndex = 0;

    NSArray<NSDictionary *> *configs = @[
        @{
            @"title" : @"Saved to Gallery",
            @"subtitle" : @"Banner preview: success tone.",
            @"iconResource" : @"circle_check_filled",
            @"tone" : @(SPKNotificationToneSuccess)
        },
        @{
            @"title" : @"Something went wrong",
            @"subtitle" : @"Banner preview: error tone.",
            @"iconResource" : @"error_filled",
            @"tone" : @(SPKNotificationToneError)
        },
        @{
            @"title" : @"Heads up",
            @"subtitle" : @"Banner preview: info tone.",
            @"iconResource" : @"info_filled",
            @"tone" : @(SPKNotificationToneInfo)
        }
    ];

    NSDictionary *config = configs[toneIndex % configs.count];
    toneIndex++;

    SPKNotify(kSPKNotificationSettingsClearCache,
              config[@"title"],
              config[@"subtitle"],
              config[@"iconResource"],
              [config[@"tone"] unsignedIntegerValue]);
}

+ (SPKSetting *)styleSetting {
    BOOL (^usesPill)(void) = ^BOOL {
        return !SPKNotificationUsesInstagramStyle();
    };
    // One setting for both looks: a glow on the tweak's banner, a tint on Instagram's.
    SPKSetting *glow = SPKSwitchSetting(@"Glow effect", @"aura", kSPKNotificationPillGlowEnabledKey);
    glow.searchKeywords = @"halo banner";
    SPKSetting *liquidGlass = SPKSwitchSetting(@"Glass material", @"mirror", kSPKNotificationPillLiquidGlassEnabledKey);
    liquidGlass.searchKeywords = @"liquid glass ios 26";
    SPKSettingsApplyCondition(@[ glow, liquidGlass ], @"Set Style to PrimeGram pill", usesPill);

    SPKSetting *tint = SPKSwitchSetting(@"Tint by result", @"aura", kSPKNotificationPillGlowEnabledKey);
    tint.helpText = @"Green for success, red for errors.";
    SPKSettingApplyState(tint, @"Green or red", @"No color");
    SPKSettingsApplyCondition(@[ tint ], @"Set Style to Instagram", ^BOOL {
        return !usesPill();
    });

    SPKSetting *style = [SPKSetting menuCellWithTitle:@"Style" icon:SPKSettingsIcon(@"palette") menu:SPKNotificationStyleMenu()];
    style.searchKeywords = @"toast pill banner instagram style";
    return SPKSettingApplyPanel(style, nil, NO, ^NSArray * {
        return @[ SPKTopicSection(@"", @[ glow, liquidGlass, tint ], nil) ];
    });
}

+ (SPKSetting *)instagramBannersSetting {
    SPKSetting *senderName = SPKVisibleSwitchSetting(@"Sender name", @"user", @"notifs_ig_hide_sender", @"hide sender name picture message notification privacy");
    senderName.helpText = @"Off, it says Instagram, without a picture.";

    SPKSetting *messageText = SPKVisibleSwitchSetting(@"Message text", @"comment", @"notifs_ig_hide_text", @"hide message text preview notification privacy");
    messageText.helpText = @"Off, it says New message.";

    SPKSetting *sound = SPKVisibleSwitchSetting(@"Sound", @"volume", @"notifs_ig_mute_sound", @"mute sound silent in-app notification");

    SPKSetting *banners = SPKGroupSetting(@"Instagram banners", @"app", SPKGroupWordingThings, @[ senderName, messageText, sound ]);
    banners.helpText = @"Only inside Instagram. The lock screen doesn't change.";
    banners.searchKeywords = @"from instagram notifications";
    return banners;
}

+ (NSArray *)sections {
    SPKSetting *primeGramBanners = SPKGroupSetting(@"PrimeGram banners", @"notification", SPKGroupWordingBanners, [self spk_sectionRowsAlone:NO]);
    primeGramBanners.searchKeywords = @"show for notifications toast";

    SPKSetting *settingChanges = [self spk_sectionRowsAlone:YES].firstObject;
    settingChanges.searchKeywords = @"toggle switch pop-up popup message on off";
    SPKSettingApplyState(settingChanges, @"Like this one, after each switch", nil);

    SPKSetting *position = [SPKSetting menuCellWithTitle:@"Position" icon:SPKSettingsIcon(@"pin") menu:SPKNotificationPillPositionMenu()];
    position.searchKeywords = @"banner position top bottom";
    // The arrow shows where the banner comes from.
    SPKSettingApplySelectedMenuIcon(position, SPKSettingsIcon(@"arrow_up"));

    SPKSetting *duration = [SPKSetting stepperCellWithTitle:@"Duration" icon:SPKSettingsIcon(@"clock") defaultsKey:kSPKNotificationPillDurationKey min:0.5 max:5.0 step:0.25 unit:@" s"];
    duration.searchKeywords = @"dismiss after seconds banner";

    SPKSetting *progress = [SPKSetting menuCellWithTitle:@"Progress details" icon:SPKSettingsIcon(@"download") menu:SPKNotificationProgressSubtitleStyleMenu()];
    progress.helpText = @"What shows under a download.";
    progress.searchKeywords = @"download progress percent bytes size";

    SPKSetting *haptics = SPKSwitchSetting(@"Haptics with banners", @"haptics", kSPKNotificationHapticsEnabledKey);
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
        SPKTopicSection(@"Appearance", @[ [self styleSetting], position, duration, progress, haptics ], nil),
        SPKTopicSection(@"", @[ test ], nil)
    ];
}

@end
