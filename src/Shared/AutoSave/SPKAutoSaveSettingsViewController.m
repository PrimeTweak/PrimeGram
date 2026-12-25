#import "SPKAutoSaveSettingsViewController.h"

#import "../../Settings/SPKTopicSettingsSupport.h"
#import "../../Utils.h"
#import "../Instants/SPKInstantsAutoSave.h"
#import "../MediaDownload/SPKMediaFFmpeg.h"
#import "../Messages/SPKDirectAutoSave.h"
#import "../Stories/SPKStoryAutoSave.h"
#import "SPKAutoSave.h"
#import "SPKAutoSaveFilter.h"

#pragma mark - Save from

// Stories, messages or Instants: a switch, then who it applies to.
static SPKSetting *SPKAutoSaveSourceSetting(NSString *title, NSString *iconName, NSString *stateText, NSString *helpText,
                                            SPKAutoSaveFilterConfig *filter, UIViewController * (^listProvider)(void)) {
    SPKSetting *source = SPKSwitchSetting(title, iconName, filter.enabledKey);
    source.helpText = helpText;
    source.searchKeywords = @"auto save automatically";
    // Says who is left out, or who is picked, once there is a list.
    source.stateTextProvider = ^NSString * {
        BOOL everyone = SPKAutoSaveFilterAllMode(filter) && SPKAutoSaveFilterList(filter).count == 0;
        return SPKAutoSaveFilterEnabled(filter) && !everyone ? SPKAutoSaveFilterSummary(filter) : stateText;
    };

    // Each mode has a list of its own, so the row of the list is made again with the mode.
    NSArray<SPKSetting *> * (^options)(void) = ^NSArray<SPKSetting *> * {
        SPKSetting *mode = [SPKSetting menuCellWithTitle:@"Filter mode" icon:SPKSettingsIcon(@"filter") menu:SPKAutoSaveFilterModeMenu(filter.filterModeKey, filter.subjectPlural)];
        SPKSetting *list = [SPKSetting navigationCellWithTitle:SPKAutoSaveFilterListTitle(filter) subtitle:nil icon:SPKSettingsIcon(@"list") viewController:nil];
        list.navViewControllerProvider = listProvider;
        list.accessoryTextProvider = ^NSString * {
            return [NSString stringWithFormat:@"%lu", (unsigned long)SPKAutoSaveFilterList(filter).count];
        };
        SPKSettingsApplyCondition(@[ mode, list ], [@"Turn on " stringByAppendingString:title], ^BOOL {
            return SPKAutoSaveFilterEnabled(filter);
        });
        return @[ mode, list ];
    };
    NSArray<SPKSetting *> *rounds = options();
    rounds.firstObject.icon = SPKSettingsIcon(@"users");
    return SPKSettingApplyPanel(source, rounds, NO, ^NSArray * {
        return @[ SPKTopicSection(@"", options(), nil) ];
    });
}

static NSArray<SPKSetting *> *SPKAutoSaveSourceRows(void) {
    return @[
        SPKAutoSaveSourceSetting(@"Stories", @"story", @"As you watch them",
                                 @"Stories you already have are skipped, so watching again never saves twice. A person can also be added from the menu of their story.",
                                 SPKStoryAutoSaveFilterConfig(), ^UIViewController * {
                                     return SPKStoryAutoSaveListViewController();
                                 }),
        SPKAutoSaveSourceSetting(@"Messages", @"messages", @"View-once media, as you open it",
                                 @"Photos and videos that open once or twice. Those you already have are skipped, so replaying never saves twice. A chat can also be added from the viewer's action menu and eye button menu.",
                                 SPKDirectAutoSaveFilterConfig(), ^UIViewController * {
                                     return SPKDirectAutoSaveListViewController();
                                 }),
        SPKAutoSaveSourceSetting(@"Instants", @"instants", @"As you view them",
                                 @"Includes each one you tap through. Instants you already have are skipped.",
                                 SPKInstantsAutoSaveFilterConfig(), ^UIViewController * {
                                     return SPKInstantsAutoSaveListViewController();
                                 })
    ];
}

#pragma mark - Saving

// Where, in what quality, and whether the history keeps them.
static NSArray<SPKSetting *> *SPKAutoSaveSavingRows(void) {
    SPKSetting *destination = [SPKSetting menuCellWithTitle:@"Save to" icon:SPKSettingsIcon(@"sparkle_gallery") menu:SPKAutoSaveDestinationMenu()];
    destination.iconProvider = ^UIImage * {
        return SPKSettingsIcon(SPKAutoSaveDestination() == SPKDownloadDestinationPhotos ? @"photo_gallery" : @"sparkle_gallery");
    };
    destination.helpText = @"PrimeGram Gallery keeps auto-saved media inside the tweak. Photos app saves it to your photo library, which iOS asks permission for the first time. "
                           @"Each destination is tracked separately, so switching saves items the other one already has.";

    SPKSetting *photoQuality = [SPKSetting menuCellWithTitle:@"Photo quality" icon:SPKSettingsIcon(@"photo") menu:SPKAutoSavePhotoQualityMenu()];

    BOOL ffmpegAvailable = [SPKMediaFFmpeg isAvailable];
    SPKSetting *videoQuality = [SPKSetting menuCellWithTitle:@"Video quality"
                                                    subtitle:(ffmpegAvailable ? @"" : @"Requires FFmpegKit")
                                                        icon:SPKSettingsIcon(@"video")
                                                        menu:SPKAutoSaveVideoQualityMenu()];
    videoQuality.userInfo = @{@"enabled" : @(ffmpegAvailable)};
    videoQuality.helpText = @"Standard takes Instagram's ready-to-play file, which is fastest and re-encodes nothing. High merges video and audio for the best quality, which takes longer for every item. Auto-save never asks, so there is no Always ask.";

    SPKSetting *keepHistory = SPKSwitchSetting(@"Keep in download history", @"history", kSPKAutoSaveKeepHistoryKey);
    keepHistory.helpText = @"Auto-saves leave the download history once saved; this keeps them listed. Their banners are in Interface › Banners, under Auto-save.";
    SPKSettingApplyState(keepHistory, @"Saved files stay listed", @"They leave the list once saved");
    return @[ destination, photoQuality, videoQuality, keepHistory ];
}

#pragma mark - Page

@implementation SPKAutoSaveSettingsViewController

+ (NSArray *)contentSections {
    return @[
        SPKTopicSection(@"Save from", SPKAutoSaveSourceRows(), nil),
        SPKTopicSection(@"Saving", SPKAutoSaveSavingRows(), nil),
    ];
}

- (instancetype)init {
    return [super initWithTitle:@"Auto-save" sections:[[self class] contentSections]];
}

@end

// What is saved automatically, for this account.
static NSString *SPKAutoSaveSummary(void) {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    if (SPKAutoSaveFilterEnabled(SPKStoryAutoSaveFilterConfig()))
        [names addObject:@"Stories"];
    if (SPKAutoSaveFilterEnabled(SPKDirectAutoSaveFilterConfig()))
        [names addObject:@"Messages"];
    if (SPKAutoSaveFilterEnabled(SPKInstantsAutoSaveFilterConfig()))
        [names addObject:@"Instants"];
    return names.count > 0 ? [names componentsJoinedByString:@", "] : @"Off";
}

SPKSetting *SPKAutoSaveRowSetting(void) {
    SPKSetting *row = [SPKSetting navigationCellWithTitle:@"Auto-save" subtitle:nil icon:SPKSettingsIcon(@"download") viewController:[SPKAutoSaveSettingsViewController new]];
    row.accessoryTextProvider = ^NSString * {
        return SPKAutoSaveSummary();
    };
    row.searchKeywords = @"automatic download stories messages instants as you view";
    row.searchSectionsProvider = ^NSArray * {
        return [SPKAutoSaveSettingsViewController contentSections];
    };
    return row;
}
