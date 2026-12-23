#import "SPKDownloadsSettingsViewController.h"

#import "../../App/SPKStartupHooks.h"
#import "../../AssetUtils.h"
#import "../../Settings/SPKSetting.h"
#import "../../Settings/SPKTopicSettingsSupport.h"
#import "../../Utils.h"
#import "../AutoSave/SPKAutoSaveSettingsViewController.h"
#import "../MediaDownload/SPKMediaFFmpeg.h"
#import "../MediaDownload/SPKMediaQualityManager.h"
#import "SPKDownloadBackgroundKeeper.h"
#import "SPKDownloadsHistoryViewController.h"
#import "SPKDownloadTypes.h"

@implementation SPKDownloadsSettingsViewController

+ (UIMenu *)audioPageDefaultActionMenu {
    NSArray<NSDictionary *> *items = @[
        @{@"title" : @"Save audio to Files", @"value" : @"files", @"icon" : @"audio_download"},
        @{@"title" : @"Share audio", @"value" : @"share", @"icon" : @"share"},
        @{@"title" : @"Save audio to Gallery", @"value" : @"gallery", @"icon" : @"sparkle_gallery"},
        @{@"title" : @"Play audio", @"value" : @"play", @"icon" : @"play"},
        @{@"title" : @"Copy audio link", @"value" : @"copy_url", @"icon" : @"link"},
        @{@"title" : @"Open menu", @"value" : @"none", @"icon" : @"action"}
    ];
    NSMutableArray<UICommand *> *commands = [NSMutableArray array];
    for (NSDictionary *item in items) {
        [commands addObject:[UICommand commandWithTitle:item[@"title"]
                                                  image:[SPKAssetUtils menuIconNamed:item[@"icon"]]
                                                 action:@selector(menuChanged:)
                                           propertyList:@{@"defaultsKey" : @"downloads_audio_page_default_action", @"value" : item[@"value"], @"iconName" : item[@"icon"]}]];
    }
    return [UIMenu menuWithChildren:commands];
}

+ (NSArray *)contentSections {
    BOOL ffmpegAvailable = [SPKMediaFFmpeg isAvailable];
    if (!ffmpegAvailable) {
        // No FFmpeg = no DASH merge for ANY account, so this is a hard global
        // constraint, not a per-account choice. Write it globally (direct).
        [[NSUserDefaults standardUserDefaults] setObject:@"high_ignore_dash" forKey:@"downloads_video_quality"];
    }

    SPKSetting *videoQualitySetting = [SPKSetting menuCellWithTitle:@"Default video quality"
                                                           subtitle:(ffmpegAvailable ? @"" : @"Requires FFmpegKit")
                                                           icon:SPKSettingsIcon(@"video")
                                                               menu:SPKMediaVideoQualityMenu()];
    videoQualitySetting.userInfo = @{@"enabled" : @(ffmpegAvailable)};

    SPKSetting *encodingSettings = [SPKSetting navigationCellWithTitle:@"Encoding settings"
                                                              subtitle:(ffmpegAvailable ? @"" : @"Requires FFmpegKit")
                                                              icon:SPKSettingsIcon(@"settings")
                                                        viewController:[SPKMediaQualityManager encodingSettingsViewController]];
    encodingSettings.userInfo = @{@"enabled" : @(ffmpegAvailable)};
    encodingSettings.searchSectionsProvider = ^NSArray * {
        return [SPKMediaQualityManager encodingSettingsSearchSections];
    };

    NSString *qualityFooter = ffmpegAvailable
        ? @"1. Lets Max photo quality fetch the 4K version through the web API.\n"
          @"2. Asks Instagram for the larger files it serves big screens, everywhere in the app.\n"
          @"3. Preferred quality for downloaded photos.\n"
          @"4. \"High\" merges DASH files for best quality, \"Standard\" uses ready-to-play files, \"Always ask\" prompts for selection each time.\n"
          @"5. Configure how merged videos are re-encoded (codec, container, bitrate), and review the FFmpeg output of recent jobs."
        : @"1. Lets Max photo quality fetch the 4K version through the web API.\n"
          @"2. Asks Instagram for the larger files it serves big screens, everywhere in the app.\n"
          @"FFmpegKit is required for video quality options and encoding features.";

    // Opened from these settings, the history has no button back to them.
    SPKDownloadsHistoryViewController *historyController = [SPKDownloadsHistoryViewController new];
    historyController.hidesSettingsButton = YES;
    SPKSetting *history = [SPKSetting navigationCellWithTitle:@"Download history"
                                                     subtitle:nil
                                                         icon:SPKSettingsIcon(@"history")
                                               viewController:historyController];
    history.searchKeywords = @"downloads queue retry cancel failed jobs";

    SPKSetting *autoSave = [SPKSetting navigationCellWithTitle:@"Auto-save"
                                                      subtitle:@""
                                                          icon:SPKSettingsIcon(@"download")
                                                viewController:[SPKAutoSaveSettingsViewController new]];
    autoSave.helpText = @"Downloads stories, messages and Instants as you view them.";
    autoSave.searchSectionsProvider = ^NSArray * {
        return [SPKAutoSaveSettingsViewController searchSections];
    };

    NSDictionary *qualitySection = SPKTopicSection(@"Quality", @[
            ({
                SPKSetting *toggle = [SPKSetting switchCellWithTitle:@"4K photos"
                                                                icon:SPKSettingsIcon(@"web")
                                                         defaultsKey:@"downloads_fetch_4k_images"];
                toggle.helpText = @"Lets Max photo quality fetch the 4K version of a photo. Turning it off sets Max back to High.";
                toggle.searchKeywords = @"fetch 4k images max resolution";
                toggle.switchChangeHandler = ^(BOOL isOn) {
                    [[NSUserDefaults standardUserDefaults] setBool:isOn forKey:SPKEffectivePreferenceKey(@"downloads_fetch_4k_images")];
                    if (!isOn) {
                        NSString *qualityKey = SPKEffectivePreferenceKey(@"downloads_photo_quality");
                        NSString *quality = [[NSUserDefaults standardUserDefaults] stringForKey:qualityKey];
                        if ([quality isEqualToString:@"max"]) {
                            [[NSUserDefaults standardUserDefaults] setObject:@"high" forKey:qualityKey];
                        }
                    }
                };
                toggle.reloadsTableOnSwitchChange = YES;
                toggle;
            }),
            ({
                SPKSetting *resolution = [SPKSetting switchCellWithTitle:@"Higher-resolution media"
                                                                    icon:SPKSettingsIcon(@"hd")
                                                             defaultsKey:@"downloads_enhanced_media_resolution"];
                resolution.helpText = @"Asks Instagram for the larger files it serves big screens. Applies to everything you view, not only to downloads.";
                resolution.searchKeywords = @"enhanced media resolution hd sharper";
                resolution;
            }),
            [SPKSetting menuCellWithTitle:@"Default photo quality"
                                     icon:SPKSettingsIcon(@"photo")
                                     menu:SPKMediaPhotoQualityMenu()],
            videoQualitySetting,
            encodingSettings
        ],
                        qualityFooter);

    return @[
        SPKTopicSection(@"", @[ history, autoSave ], nil),
        qualitySection,
        SPKTopicSection(@"Behavior", @[
            [SPKSetting switchCellWithTitle:@"Detect duplicate downloads"
                                       icon:SPKSettingsIcon(@"duplicate")
                                defaultsKey:kSPKDownloadDetectDuplicatesKey],
            [SPKSetting stepperCellWithTitle:@"Parallel downloads"
                                    subtitle:@"%@ concurrent %@"
                                        icon:SPKSettingsIcon(@"parallel")
                                 defaultsKey:kSPKDownloadMaxConcurrentKey
                                         min:1
                                         max:4
                                        step:1
                                       label:@"downloads"
                               singularLabel:@"download"],
            ({
                SPKSetting *background = [SPKSetting switchCellWithTitle:@"Continue in background"
                                                                    icon:SPKSettingsIcon(@"exit")
                                                             defaultsKey:kSPKDownloadBackgroundKey];
                background.reloadsTableOnSwitchChange = YES;
                background.helpText = @"Downloads keep running after you leave Instagram, conversion and saving included. Long ones play a silent audio track so iOS does not suspend the app.";
                background;
            }),
            ({
                SPKSetting *notify = [SPKSetting switchCellWithTitle:@"Notify when finished"
                                                                icon:SPKSettingsIcon(@"notification")
                                                         defaultsKey:kSPKDownloadBackgroundNotificationKey];
                notify.switchChangeHandler = ^(BOOL isOn) {
                    [[NSUserDefaults standardUserDefaults] setBool:isOn forKey:SPKEffectivePreferenceKey(kSPKDownloadBackgroundNotificationKey)];
                    // Asked for only on the way on, so opening this page never prompts.
                    if (isOn)
                        [SPKDownloadBackgroundKeeper requestNotificationAuthorization];
                };
                notify.hiddenProvider = ^BOOL {
                    return ![SPKUtils getBoolPref:kSPKDownloadBackgroundKey];
                };
                notify.requirementText = @"Turn on Continue in background";
                notify.helpText = @"A notification when downloads finish while you are away from Instagram. Tap it to open Download history.";
                notify;
            }),
            [SPKSetting stepperCellWithTitle:@"History limit"
                                    subtitle:@"%@ saved %@"
                                        icon:SPKSettingsIcon(@"history")
                                 defaultsKey:kSPKDownloadHistoryLimitKey
                                         min:50
                                         max:1000
                                        step:50
                                       label:@"entries"
                               singularLabel:@"entry"],
            ({
                SPKSetting *toggle = [SPKSetting switchCellWithTitle:@"Save to custom album"
                                                                icon:SPKSettingsIcon(@"photo_gallery")
                                                         defaultsKey:@"downloads_photos_album_enabled"];
                toggle.helpText = @"Groups saved Photos media under one album. Turning this on reveals Album name.";
                toggle.reloadsTableOnSwitchChange = YES;
                toggle;
            }),
            ({
                SPKSetting *album = [SPKSetting textFieldCellWithTitle:@"Album name"
                                                           placeholder:@"PrimeGram"
                                                          keyboardType:UIKeyboardTypeDefault
                                                           defaultsKey:@"downloads_photos_album"];
                album.icon = SPKSettingsIcon(@"folder");
                album.hiddenProvider = ^BOOL {
                    return ![SPKUtils getBoolPref:@"downloads_photos_album_enabled"];
                };
                album.requirementText = @"Turn on Save to custom album";
                album;
            }),
        ],
                        @"1. Check before downloading whether the media is already saved, and ask what to do. Gallery checks are exact; Photos checks cover media PrimeGram saved while tracking is enabled.\n"
                        @"2. How many downloads may run at the same time.\n"
                        @"3. How many finished entries the download history keeps before trimming the oldest.\n"
                        @"4. Group saved Photos media under a specific custom album."),
        [self audioSection]
    ];
}

// The "Audio downloads" master toggle gates every other audio action tweak-wide.
// The dependent cells stay visible (and keep their stored value) but are disabled
// while the master is off.
+ (NSDictionary *)audioSection {
    BOOL (^audioEnabled)(void) = ^BOOL {
        return [SPKUtils getBoolPref:@"downloads_audio_enabled"];
    };

    SPKSetting *master = [SPKSetting switchCellWithTitle:@"Audio downloads" icon:SPKSettingsIcon(@"audio_download") defaultsKey:@"downloads_audio_enabled"];
    master.helpText = @"Also unlocks Download voice messages and Download Notes audio in Messages, and the audio actions of the action button.";
    master.switchChangeHandler = ^(BOOL isOn) {
        [[NSUserDefaults standardUserDefaults] setBool:isOn forKey:SPKEffectivePreferenceKey(@"downloads_audio_enabled")];
        if (isOn)
            SPKInstallEnabledFeatureHooks();
    };
    master.reloadsTableOnSwitchChange = YES; // grey out / re-enable the dependents live

    SPKSetting *pageButton = [SPKSetting switchCellWithTitle:@"Button on audio pages" icon:SPKSettingsIcon(@"audio_page") defaultsKey:@"downloads_audio_page_button"];
    pageButton.searchKeywords = @"audio page button song";
    pageButton.enabledProvider = audioEnabled;
    pageButton.requirementText = @"Turn on Audio downloads";

    SPKSetting *pageDefault = SPKSettingApplySelectedMenuIcon([SPKSetting menuCellWithTitle:@"Audio button tap" icon:SPKSettingsIcon(@"action") menu:[self audioPageDefaultActionMenu]], SPKSettingsIcon(@"action"));
    pageDefault.searchKeywords = @"audio page default action";
    pageDefault.enabledProvider = audioEnabled;
    pageDefault.requirementText = @"Turn on Audio downloads";

    return SPKTopicSection(@"Audio", @[ master, pageButton, pageDefault ],
                           @"Adds audio actions for audio pages and media action buttons.");
}

+ (NSArray *)searchSections {
    return [self contentSections];
}

- (instancetype)init {
    return [super initWithTitle:@"Downloads" sections:[[self class] contentSections] reduceMargin:NO];
}

@end
