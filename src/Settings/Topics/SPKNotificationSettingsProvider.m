#import "SPKNotificationSettingsProvider.h"
#import "../../Shared/UI/SPKNotificationCenter.h"
#import "../../Utils.h"
#import "../SPKPreferenceAvailability.h"
#import "../SPKPreferences.h"
#import "../SPKTopicSettingsSupport.h"

@implementation SPKNotificationSettingsProvider

// One switch per section.
//
// The screen used to build sixty-five switches from this table, then build them
// a second time for haptics on a twin screen. A section covers every banner of
// its kind, and the haptic master in Appearance covers all of them at once.
+ (NSArray<SPKSetting *> *)spk_sectionRows {
    NSDictionary<NSString *, NSString *> *icons = @{
        @"Action Buttons" : @"action",
        @"Auto-Save" : @"download",
        @"Stories" : @"story",
        @"Messages" : @"messages",
        @"Instants" : @"instants_burst",
        @"Profile" : @"user_circle",
        @"Comments" : @"comment",
        @"Media" : @"photo_gallery",
        @"Gallery" : @"sparkle_gallery",
        @"Settings & Tools" : @"settings",
    };
    // The preference key comes from the table's title, so only the label changes.
    NSDictionary<NSString *, NSString *> *displayTitles = @{
        @"Action Buttons" : @"Action buttons",
        @"Auto-Save" : @"Auto-save",
        @"Media" : @"Full screen",
        @"Settings & Tools" : @"Settings & tools",
    };

    NSMutableArray<SPKSetting *> *rows = [NSMutableArray array];
    for (NSDictionary *section in SPKNotificationPreferenceSections()) {
        NSString *title = section[@"title"] ?: @"";
        // Nothing in settings turns presence tracking on, so its banners never appear.
        if (title.length == 0 || [title isEqualToString:@"Presence"])
            continue;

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

+ (NSArray *)sections {
    SPKSetting *style = [SPKSetting menuCellWithTitle:@"Style"
                                                 icon:SPKSettingsIcon(@"palette")
                                                 menu:SPKNotificationStyleMenu()];
    style.helpText = @"PrimeGram pill is PrimeGram's own banner; Instagram uses the toast Instagram shows for its own confirmations. Both appear over every screen.";
    style.searchKeywords = @"toast pill banner instagram style";

    // Glow and Tint by result are one preference: the pill shows the result's
    // color as a glow, the Instagram toast as a tint.
    SPKSetting *glow = [SPKSetting switchCellWithTitle:@"Glow effect"
                                              subtitle:@""
                                                  icon:SPKSettingsIcon(@"aura")
                                           defaultsKey:kSPKNotificationPillGlowEnabledKey];
    glow.hiddenProvider = ^BOOL {
        return SPKNotificationUsesInstagramStyle();
    };
    glow.requirementText = @"Set Style to PrimeGram pill";
    SPKSetting *tint = [SPKSetting switchCellWithTitle:@"Tint by result"
                                              subtitle:@""
                                                  icon:SPKSettingsIcon(@"aura")
                                           defaultsKey:kSPKNotificationPillGlowEnabledKey];
    tint.helpText = @"Tints the toast in the result's color: green for success, red for errors, blue otherwise.";
    tint.hiddenProvider = ^BOOL {
        return !SPKNotificationUsesInstagramStyle();
    };
    tint.requirementText = @"Set Style to Instagram";
    SPKSetting *liquidGlass = [SPKSetting switchCellWithTitle:@"Glass material"
                                                     subtitle:@""
                                                         icon:SPKSettingsIcon(@"mirror")
                                                  defaultsKey:kSPKNotificationPillLiquidGlassEnabledKey];
    liquidGlass.helpText = @"Renders the pill in the iOS 26 Liquid Glass material.";
    liquidGlass.searchKeywords = @"liquid glass ios 26";
    liquidGlass.hiddenProvider = ^BOOL {
        return SPKNotificationUsesInstagramStyle();
    };
    liquidGlass.requirementText = @"Set Style to PrimeGram pill";

    SPKSetting *progress = [SPKSetting menuCellWithTitle:@"Progress details"
                                                    icon:SPKSettingsIcon(@"download")
                                                    menu:SPKNotificationProgressSubtitleStyleMenu()];
    progress.helpText = @"What a download banner shows under its title: the percentage, the size downloaded, or both. Off keeps the banner without them.";
    progress.searchKeywords = @"download progress percent bytes size";

    SPKSetting *senderName = SPKVisibleSwitchSetting(@"Sender name", @"user", @"notifs_ig_hide_sender", @"hide sender name picture message notification privacy");
    senderName.helpText = @"Off, the banner of a new message says Instagram instead of who wrote, with no picture.";
    SPKSetting *messageText = SPKVisibleSwitchSetting(@"Message text", @"comment", @"notifs_ig_hide_text", @"hide message text preview notification privacy");
    messageText.helpText = @"Off, the banner says New message instead of what was written.";
    SPKSetting *bannerSound = SPKVisibleSwitchSetting(@"Sound", @"volume", @"notifs_ig_mute_sound", @"mute sound silent in-app notification");
    bannerSound.helpText = @"Off silences every banner Instagram shows while it is open.";

    NSMutableArray *sections = [NSMutableArray arrayWithArray:@[
        SPKTopicSection(@"Appearance", @[
            style,
            glow,
            tint,
            liquidGlass,
            [SPKSetting menuCellWithTitle:@"Banner position"
                                 subtitle:nil
                                icon:SPKSettingsIcon(@"pin")
                                     menu:SPKNotificationPillPositionMenu()],
            [SPKSetting stepperCellWithTitle:@"Duration"
                                    subtitle:@"Dismiss after %@%@"
                            icon:SPKSettingsIcon(@"clock")
                                 defaultsKey:kSPKNotificationPillDurationKey
                                         min:0.5
                                         max:5.0
                                        step:0.25
                                       label:@" seconds"
                               singularLabel:@" second"],
            progress,
            // Banner haptics only. Disable haptics, in Interface, silences every haptic.
            [SPKSetting switchCellWithTitle:@"Haptics with banners"
                                   subtitle:@""
                                       icon:SPKSettingsIcon(@"haptics")
                                defaultsKey:kSPKNotificationHapticsEnabledKey],
        ],
                        @"Glow effect draws a soft halo so a banner reads against a busy screen. "
                        @"Haptics with banners covers the banners only \u2014 Disable haptics in "
                        @"Interface silences every haptic the tweak produces."),
        SPKTopicSection(@"From Instagram", @[ senderName, messageText, bannerSound ],
                        @"The banners Instagram drops from the top while you use it. Notifications on the lock screen come from iOS and don't change."),
        SPKTopicSection(@"Show for",
                        [self spk_sectionRows],
                        @"Each switch covers every banner of its kind. Action buttons are the ones a "
                        @"download or a copy raises; Auto-save covers the toasts a running save puts up."),
        SPKTopicSection(@"", @[
            ({
                SPKSetting *test = [SPKSetting buttonCellWithTitle:@"Test banner"
                                                          subtitle:nil
                                                              icon:SPKSettingsIcon(@"notification")
                                                            action:^{
                                                                [self spk_showNextNotificationPreview];
                                                            }];
                test.searchKeywords = @"test notification preview";
                test;
            }),
        ],
                        nil)
    ]];

    return [sections copy];
}

@end
