#import "SPKAutoSaveSettingsViewController.h"

#import "../../Settings/SPKSetting.h"
#import "../../Settings/SPKTopicSettingsSupport.h"
#import "../../Utils.h"
#import "../Instants/SPKInstantsAutoSave.h"
#import "../MediaDownload/SPKMediaFFmpeg.h"
#import "../Messages/SPKDirectAutoSave.h"
#import "../Stories/SPKStoryAutoSave.h"
#import "SPKAutoSave.h"
#import "SPKAutoSaveStoriesSettingsViewController.h"

@implementation SPKAutoSaveSettingsViewController

// Where, in what quality, and whether the history keeps them: one section for every surface.
+ (NSDictionary *)savingSection {
    BOOL toPhotos = SPKAutoSaveDestination() == SPKDownloadDestinationPhotos;
    SPKSetting *destination = [SPKSetting menuCellWithTitle:@"Save to"
                                                       icon:SPKSettingsIcon(toPhotos ? @"photo_gallery" : @"sparkle_gallery")
                                                       menu:SPKAutoSaveDestinationMenu()];
    destination.helpText = @"PrimeGram Gallery keeps auto-saved media inside the tweak. Photos app saves it to your photo library, which iOS asks permission for the first time. "
                           @"Each destination is tracked separately, so switching saves items the other one already has.";

    SPKSetting *photoQuality = [SPKSetting menuCellWithTitle:@"Photo quality"
                                                        icon:SPKSettingsIcon(@"photo")
                                                        menu:SPKAutoSavePhotoQualityMenu()];

    BOOL ffmpegAvailable = [SPKMediaFFmpeg isAvailable];
    SPKSetting *videoQuality = [SPKSetting menuCellWithTitle:@"Video quality"
                                                    subtitle:(ffmpegAvailable ? @"" : @"Requires FFmpegKit")
                                                        icon:SPKSettingsIcon(@"video")
                                                        menu:SPKAutoSaveVideoQualityMenu()];
    videoQuality.userInfo = @{@"enabled" : @(ffmpegAvailable)};
    videoQuality.helpText = @"Standard takes Instagram's ready-to-play file, which is fastest and re-encodes nothing. "
                            @"High merges video and audio for the best quality, at the cost of an FFmpeg pass for "
                            @"every item saved. Auto-save never prompts, so there is no Always ask.";

    SPKSetting *keepHistory = [SPKSetting switchCellWithTitle:@"Keep in download history"
                                                         icon:SPKSettingsIcon(@"history")
                                                  defaultsKey:kSPKAutoSaveKeepHistoryKey];
    keepHistory.helpText = @"Auto-saves leave the download history once saved; this keeps them listed. "
                           @"Their banners are switched on or off in Interface › Banners, under Auto-save.";

    return SPKTopicSection(@"Saving", @[ destination, photoQuality, videoQuality, keepHistory ], nil);
}

+ (SPKSetting *)surfaceRowWithTitle:(NSString *)title
                               icon:(NSString *)icon
                            summary:(NSString *)summary
                     surfaceClass:(Class)surfaceClass {
    SPKSetting *row = [SPKSetting navigationCellWithTitle:title
                                                 subtitle:@""
                                                     icon:SPKSettingsIcon(icon)
                                           viewController:[[surfaceClass alloc] init]];
    row.userInfo = @{@"accessoryText" : summary};
    row.searchSectionsProvider = ^NSArray * {
        return [surfaceClass searchSections];
    };
    return row;
}

+ (NSDictionary *)surfacesSection {
    return SPKTopicSection(@"Save from", @[
        [self surfaceRowWithTitle:@"Stories"
                             icon:@"story"
                          summary:SPKStoryAutoSaveSettingsSummary()
                     surfaceClass:[SPKAutoSaveStoriesSettingsViewController class]],
        [self surfaceRowWithTitle:@"Messages"
                             icon:@"messages"
                          summary:SPKDirectAutoSaveSettingsSummary()
                     surfaceClass:[SPKAutoSaveMessagesSettingsViewController class]],
        [self surfaceRowWithTitle:@"Instants"
                             icon:@"instants"
                          summary:SPKInstantsAutoSaveSettingsSummary()
                     surfaceClass:[SPKAutoSaveInstantsSettingsViewController class]],
    ],
                           nil);
}

+ (NSArray *)contentSections {
    return @[
        [self surfacesSection],
        [self savingSection],
    ];
}

+ (NSArray *)searchSections {
    return [self contentSections];
}

- (instancetype)init {
    return [super initWithTitle:@"Auto-save" sections:[[self class] contentSections] reduceMargin:NO];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    // Refresh the per-surface summary accessory after editing a surface page.
    [self replaceSections:[[self class] contentSections]];
}

- (void)menuChanged:(UICommand *)command {
    [super menuChanged:command];
    // The Save to row's icon reflects the destination and is set when the sections are
    // built, so the page is rebuilt.
    if ([command.propertyList[@"defaultsKey"] isEqualToString:kSPKAutoSaveDestinationKey])
        [self replaceSections:[[self class] contentSections]];
}

@end
