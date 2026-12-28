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
        if (!SPKAutoSaveFilterEnabled(filter))
            return @"Nothing is saved by itself";
        BOOL everyone = SPKAutoSaveFilterAllMode(filter) && SPKAutoSaveFilterList(filter).count == 0;
        return everyone ? stateText : SPKAutoSaveFilterSummary(filter);
    };

    // Each mode has a list of its own, so the row of the list is made again with the mode.
    NSArray<SPKSetting *> * (^options)(void) = ^NSArray<SPKSetting *> * {
        SPKSetting *mode = [SPKSetting menuCellWithTitle:@"Applies to" icon:SPKSettingsIcon(@"filter") menu:SPKAutoSaveFilterModeMenu(filter.filterModeKey, filter.subjectPlural)];
        mode.helpText = @"Chooses who is saved: everyone except a list, or only the ones you select.";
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
                                 @"Saves every story you watch, except those you already have.",
                                 SPKStoryAutoSaveFilterConfig(), ^UIViewController * {
                                     return SPKStoryAutoSaveListViewController();
                                 }),
        SPKAutoSaveSourceSetting(@"Messages", @"messages", @"Disappearing photos and videos, as you open them",
                                 @"Saves disappearing photos and videos, sent with View once or Allow replay, except those you already have.",
                                 SPKDirectAutoSaveFilterConfig(), ^UIViewController * {
                                     return SPKDirectAutoSaveListViewController();
                                 }),
        SPKAutoSaveSourceSetting(@"Instants", @"instants", @"As you view them",
                                 @"Saves every Instant you tap through.",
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
    destination.helpText = @"Chooses where auto-saved files go: the Gallery inside PrimeGram, or your Photos.";

    SPKSetting *photoQuality = [SPKSetting menuCellWithTitle:@"Photo quality" icon:SPKSettingsIcon(@"photo") menu:SPKAutoSavePhotoQualityMenu()];
    photoQuality.helpText = @"Chooses the quality of saved photos.";

    BOOL ffmpegAvailable = [SPKMediaFFmpeg isAvailable];
    SPKSetting *videoQuality = [SPKSetting menuCellWithTitle:@"Video quality"
                                                    subtitle:(ffmpegAvailable ? @"" : @"Requires FFmpegKit")
                                                        icon:SPKSettingsIcon(@"video")
                                                        menu:SPKAutoSaveVideoQualityMenu()];
    videoQuality.userInfo = @{@"enabled" : @(ffmpegAvailable)};
    videoQuality.helpText = @"Chooses the quality of saved videos. Standard is the fastest, High takes longer.";

    SPKSetting *keepHistory = SPKSwitchSetting(@"Keep in download history", @"history", kSPKAutoSaveKeepHistoryKey);
    keepHistory.helpText = @"Keeps auto-saved files in the download history.";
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
