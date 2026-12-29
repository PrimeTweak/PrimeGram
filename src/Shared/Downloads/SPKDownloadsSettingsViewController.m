#import "SPKDownloadsSettingsViewController.h"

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
    NSString *key = @"downloads_audio_page_default_action";
    return [UIMenu menuWithChildren:@[
        SPKChoiceCommand(@"Open menu", nil, key, @"none", NO),
        SPKChoiceCommand(@"Save audio to Files", nil, key, @"files", NO),
        SPKChoiceCommand(@"Share audio", nil, key, @"share", NO),
        SPKChoiceCommand(@"Save audio to Gallery", nil, key, @"gallery", NO),
        SPKChoiceCommand(@"Play audio", nil, key, @"play", NO),
        SPKChoiceCommand(@"Copy audio link", nil, key, @"copy_url", NO)
    ]];
}

+ (NSArray<SPKSetting *> *)qualityRows {
    SPKSetting *fetch4K = SPKSwitchSetting(@"4K photos", @"hd", @"downloads_fetch_4k_images");
    fetch4K.helpText = @"Adds Max, the 4K version, to the photo choices.";
    SPKSettingApplyState(fetch4K, @"Max can be picked", @"Max goes back to High");
    fetch4K.searchKeywords = @"fetch 4k images max resolution";
    fetch4K.switchChangeHandler = ^(BOOL isOn) {
        SPKPreferenceSetObject(@(isOn), @"downloads_fetch_4k_images");
        if (!isOn && [[SPKUtils getStringPref:@"downloads_photo_quality"] isEqualToString:@"max"])
            SPKPreferenceSetObject(@"high", @"downloads_photo_quality");
    };
    SPKSetting *photos = [SPKSetting menuCellWithTitle:@"Photo quality" icon:SPKSettingsIcon(@"photo") menu:SPKMediaPhotoQualityMenu()];
    photos.helpText = @"Chooses the quality of downloaded photos, or asks each time.";
    photos.searchKeywords = @"default photo quality download";
    SPKSettingApplyPanel(photos, nil, NO, ^NSArray * {
        return @[ SPKTopicSection(@"", @[ fetch4K ], nil) ];
    });

    BOOL ffmpegAvailable = [SPKMediaFFmpeg isAvailable];
    if (!ffmpegAvailable) {
        // Without FFmpeg, no account can join picture and sound, so the choice is the same for
        // all.
        [[NSUserDefaults standardUserDefaults] setObject:@"high_ignore_dash" forKey:@"downloads_video_quality"];
    }
    SPKSetting *encoding = [SPKSetting navigationCellWithTitle:@"Encoding settings" subtitle:nil icon:SPKSettingsIcon(@"slider") viewController:[SPKMediaQualityManager encodingSettingsViewController]];
    encoding.helpText = @"Chooses the speed, the quality and the size of HD videos.";
    encoding.searchKeywords = @"codec container bitrate ffmpeg";
    encoding.searchSectionsProvider = ^NSArray * {
        return [SPKMediaQualityManager encodingSettingsSearchSections];
    };
    encoding.userInfo = @{@"enabled" : @(ffmpegAvailable)};
    SPKSetting *videos = [SPKSetting menuCellWithTitle:@"Video quality"
                                              subtitle:(ffmpegAvailable ? @"" : @"Requires FFmpegKit")
                                                  icon:SPKSettingsIcon(@"video")
                                                  menu:SPKMediaVideoQualityMenu()];
    videos.helpText = @"Chooses the quality of downloaded videos, or asks each time. Standard is the fastest, the others look better.";
    videos.searchKeywords = @"default video quality download dash";
    videos.userInfo = @{@"enabled" : @(ffmpegAvailable)};
    SPKSettingApplyPanel(videos, nil, NO, ^NSArray * {
        return @[ SPKTopicSection(@"", @[ encoding ], nil) ];
    });

    SPKSetting *resolution = SPKSwitchSetting(@"Higher-resolution media", @"hd", @"downloads_enhanced_media_resolution");
    resolution.helpText = @"Loads larger photos and videos everywhere in Instagram, except in messages.";
    resolution.searchKeywords = @"enhanced media resolution hd sharper";
    SPKSettingApplyState(resolution, @"Larger photos and videos", @"The usual size");

    return @[ photos, videos, resolution ];
}

+ (NSArray<SPKSetting *> *)savingRows {
    SPKSetting *duplicates = SPKSwitchSetting(@"Detect duplicate downloads", @"duplicate", kSPKDownloadDetectDuplicatesKey);
    duplicates.helpText = @"Asks before saving something twice. In Photos, it recognizes files saved after you turn it on.";
    SPKSettingApplyState(duplicates, @"Asks before saving twice", @"Saves again without asking");

    SPKSetting *albumName = [SPKSetting textFieldCellWithTitle:@"Album name" placeholder:@"PrimeGram" keyboardType:UIKeyboardTypeDefault defaultsKey:@"downloads_photos_album"];
    albumName.icon = SPKSettingsIcon(@"edit");
    SPKSettingsApplyCondition(@[ albumName ], @"Turn on Save to custom album", ^BOOL {
        return [SPKUtils getBoolPref:@"downloads_photos_album_enabled"];
    });
    SPKSetting *album = SPKSwitchSetting(@"Save to custom album", @"photo_gallery", @"downloads_photos_album_enabled");
    album.helpText = @"Puts everything saved to Photos in one album.";
    SPKSettingApplyState(album, @"Photos and videos go in one album", nil);
    SPKSettingApplyPanel(album, @[ albumName ], NO, ^NSArray * {
        return @[ SPKTopicSection(@"", @[ albumName ], nil) ];
    });
    return @[ duplicates, album ];
}

+ (NSArray<SPKSetting *> *)queueRows {
    SPKSetting *parallel = [SPKSetting stepperCellWithTitle:@"Parallel downloads" icon:SPKSettingsIcon(@"carousel") defaultsKey:kSPKDownloadMaxConcurrentKey min:1 max:4 step:1 unit:nil];
    parallel.helpText = @"Chooses how many downloads run at the same time.";
    parallel.searchKeywords = @"concurrent";

    SPKSetting *notify = SPKSwitchSetting(@"Notify when finished", @"notification", kSPKDownloadBackgroundNotificationKey);
    notify.helpText = @"Tells you when a download ends while you are away from Instagram. Tap the notification to open Download history.";
    SPKSettingApplyState(notify, @"While you are away from Instagram", nil);
    // Asks for permission only when it is turned on.
    notify.action = ^{
        if ([SPKUtils getBoolPref:kSPKDownloadBackgroundNotificationKey])
            [SPKDownloadBackgroundKeeper requestNotificationAuthorization];
    };
    SPKSettingsApplyCondition(@[ notify ], @"Turn on Continue in background", ^BOOL {
        return [SPKUtils getBoolPref:kSPKDownloadBackgroundKey];
    });
    SPKSetting *background = SPKSwitchSetting(@"Continue in background", @"exit", kSPKDownloadBackgroundKey);
    background.helpText = @"Keeps downloading after you leave Instagram. Long downloads play a silent sound, so iOS keeps it running.";
    SPKSettingApplyState(background, @"After you leave Instagram", nil);
    SPKSettingApplyPanel(background, @[ notify ], NO, ^NSArray * {
        return @[ SPKTopicSection(@"", @[ notify ], nil) ];
    });

    SPKSetting *historyLimit = [SPKSetting stepperCellWithTitle:@"History limit" icon:SPKSettingsIcon(@"list") defaultsKey:kSPKDownloadHistoryLimitKey min:50 max:1000 step:50 unit:nil];
    historyLimit.helpText = @"Chooses how many downloads the history keeps. The oldest leave first.";
    historyLimit.searchKeywords = @"saved entries";
    return @[ parallel, background, historyLimit ];
}

// The switch turns every audio action on or off.
+ (SPKSetting *)audioSetting {
    SPKSetting *pageButton = SPKSwitchSetting(@"Button on audio pages", @"audio_page", @"downloads_audio_page_button");
    pageButton.helpText = @"Adds a download button to audio pages.";
    pageButton.searchKeywords = @"audio page button song";
    SPKSetting *buttonTap = [SPKSetting menuCellWithTitle:@"Tap on audio button" icon:SPKSettingsIcon(@"hand_point") menu:[self audioPageDefaultActionMenu]];
    buttonTap.helpText = @"Chooses what a tap on the button of audio pages does.";
    buttonTap.searchKeywords = @"audio page default action";
    SPKSettingsApplyCondition(@[ pageButton, buttonTap ], @"Turn on Audio downloads", ^BOOL {
        return [SPKUtils getBoolPref:@"downloads_audio_enabled"];
    });

    SPKSetting *audio = SPKSwitchSetting(@"Audio downloads", @"audio_download", @"downloads_audio_enabled");
    audio.helpText = @"Adds audio downloads to the menus and the audio pages. Download voice messages and Download note audio, in Messages, need it.";
    SPKSettingApplyState(audio, @"In menus and audio pages", nil);
    return SPKSettingApplyPanel(audio, @[ pageButton, buttonTap ], NO, ^NSArray * {
        return @[ SPKTopicSection(@"", @[ pageButton, buttonTap ], nil) ];
    });
}

+ (NSArray *)contentSections {
    // Without a button back to these settings.
    SPKDownloadsHistoryViewController *historyController = [SPKDownloadsHistoryViewController new];
    historyController.hidesSettingsButton = YES;
    SPKSetting *history = [SPKSetting navigationCellWithTitle:@"Download history" subtitle:nil icon:SPKSettingsIcon(@"history") viewController:historyController];
    history.searchKeywords = @"downloads queue retry cancel failed jobs";

    return @[
        SPKTopicSection(@"", @[ history, SPKAutoSaveRowSetting() ], nil),
        SPKTopicSection(@"Quality", [self qualityRows], nil),
        SPKTopicSection(@"Saving", [self savingRows], nil),
        SPKTopicSection(@"Queue", [self queueRows], nil),
        SPKTopicSection(@"Audio", @[ [self audioSetting] ], nil)
    ];
}

+ (NSArray *)searchSections {
    return [self contentSections];
}

- (instancetype)init {
    return [super initWithTitle:@"Downloads" sections:[[self class] contentSections]];
}

@end
