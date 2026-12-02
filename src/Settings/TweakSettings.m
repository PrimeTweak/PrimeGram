#import "TweakSettings.h"

#import "Topics/SPKAboutSettingsProvider.h"
#import "Topics/SPKAdsSettingsProvider.h"
#import "Topics/SPKCommentsSettingsProvider.h"
#import "Topics/SPKDataSettingsProvider.h"
#import "Topics/SPKDownloadsSettingsProvider.h"
#import "Topics/SPKExploreSettingsProvider.h"
#import "Topics/SPKFeedSettingsProvider.h"
#import "Topics/SPKGallerySettingsProvider.h"
#import "Topics/SPKInstantsSettingsProvider.h"
#import "Topics/SPKInterfaceSettingsProvider.h"
#import "Topics/SPKMessagesSettingsProvider.h"
#import "Topics/SPKPrivacySettingsProvider.h"
#import "Topics/SPKProfileAnalyzerSettingsProvider.h"
#import "Topics/SPKProfileSettingsProvider.h"
#import "Topics/SPKReelsSettingsProvider.h"
#import "Topics/SPKSharingSettingsProvider.h"
#import "Topics/SPKStoriesSettingsProvider.h"
#import "Topics/SPKToolsSettingsProvider.h"
#import "SPKPreferenceAvailability.h"
#import "SPKSetting.h"
#import "SPKToggleMenu.h"
#import "../Utils.h"

@implementation SPKTweakSettings


#pragma mark - Root accessory

// The "N active" accessory of each page: its switches and the checklist-menu
// items that are on, read again on every display. A row that is hidden, greyed
// out or unavailable on this device does nothing, so it does not count.
static void SPKCountRows(NSArray *rows, NSUInteger *on, NSUInteger *total) {
    for (SPKSetting *row in rows) {
        if (![row isKindOfClass:[SPKSetting class]])
            continue;
        if ((row.hiddenProvider && row.hiddenProvider()) || (row.enabledProvider && !row.enabledProvider()))
            continue;
        NSArray<SPKToggleMenuItem *> *items = row.userInfo[@"spk_toggleMenuItems"];
        if ([items isKindOfClass:[NSArray class]]) {
            for (SPKToggleMenuItem *item in SPKToggleMenuVisibleItems(items)) {
                if (item.enabledProvider && !item.enabledProvider())
                    continue;
                (*total)++;
                if ([SPKUtils getBoolPref:item.defaultsKey])
                    (*on)++;
            }
            continue;
        }
        // Not recursive: a sub-page counts on its own screen, not in its parent.
        if (row.navSections.count > 0 || row.searchSectionsProvider != nil)
            continue;
        // A stepper's number or a menu's choice is a value, not something switched on.
        if (row.type != SPKTableCellSwitch || !SPKPrefIsAvailable(row.defaultsKey))
            continue;
        if (row.defaultsKey.length == 0 && !row.switchValueProvider)
            continue;
        (*total)++;
        if (row.switchValueProvider ? row.switchValueProvider() : [SPKUtils getBoolPref:row.defaultsKey])
            (*on)++;
    }
}

static void SPKCountRowsInSections(NSArray *sections, NSUInteger *on, NSUInteger *total) {
    for (NSDictionary *section in sections) {
        SPKCountRows(section[@"rows"], on, total);
    }
}

static SPKSetting *SPKRootRow(SPKSetting *topic) {
    // Stories, Messages and Instants carry no navSections: their sections live
    // behind searchSectionsProvider, the same block that feeds search. The count
    // reads from that source, lazily, on every display.
    NSArray *eagerSections = topic.navSections;
    NSArray * (^lazySections)(void) = topic.searchSectionsProvider;
    if (eagerSections.count == 0 && lazySections == nil)
        return topic;
    topic.accessoryTextProvider = ^NSString * {
        NSArray *sections = eagerSections.count > 0 ? eagerSections : lazySections();
        NSUInteger on = 0, total = 0;
        SPKCountRowsInSections(sections, &on, &total);
        if (total == 0)
            return nil;  // nothing to switch on (About): no accessory
        return on == 0 ? @"Off" : [NSString stringWithFormat:@"%lu active", (unsigned long)on];
    };
    return topic;
}

+ (NSArray *)sections {
    return @[
        @{
            // One page per Instagram screen, where its effect shows.
            @"header" : @"Instagram",
            @"rows" : @[
                SPKRootRow([SPKFeedSettingsProvider rootSetting]),
                SPKRootRow([SPKStoriesSettingsProvider rootSetting]),
                SPKRootRow([SPKReelsSettingsProvider rootSetting]),
                SPKRootRow([SPKCommentsSettingsProvider rootSetting]),
                SPKRootRow([SPKExploreSettingsProvider rootSetting]),
                SPKRootRow([SPKMessagesSettingsProvider rootSetting]),
                SPKRootRow([SPKInstantsSettingsProvider rootSetting]),
                SPKRootRow([SPKProfileSettingsProvider rootSetting])
            ]
        },
        @{
            // What shows on no single screen, named by intent.
            @"header" : @"Everywhere",
            @"rows" : @[
                SPKRootRow([SPKPrivacySettingsProvider rootSetting]),
                SPKRootRow([SPKAdsSettingsProvider rootSetting]),
                SPKRootRow([SPKSharingSettingsProvider rootSetting]),
                SPKRootRow([SPKInterfaceSettingsProvider rootSetting])
            ]
        },
        @{
            @"header" : @"Library",
            @"rows" : @[
                SPKRootRow([SPKGallerySettingsProvider rootSetting]),
                SPKRootRow([SPKDownloadsSettingsProvider rootSetting]),
                SPKRootRow([SPKProfileAnalyzerSettingsProvider rootSetting])
            ]
        },
        @{
            @"header" : @"Sparkle",
            @"rows" : @[
                SPKRootRow([SPKToolsSettingsProvider rootSetting]),
                SPKRootRow([SPKDataSettingsProvider rootSetting]),
                SPKRootRow([SPKAboutSettingsProvider rootSetting])
            ]
        }
    ];
}

+ (NSString *)title {
    return @"Sparkle";
}

@end
