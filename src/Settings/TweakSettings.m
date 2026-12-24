#import "TweakSettings.h"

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
#import "SPKTopicSettingsSupport.h"
#import "../Utils.h"

@implementation SPKTweakSettings


#pragma mark - Root accessory

// How many settings are on. Hidden or unavailable ones do not count.
static NSUInteger SPKCountRows(NSArray *rows) {
    NSUInteger count = 0;
    for (SPKSetting *row in rows) {
        if (![row isKindOfClass:[SPKSetting class]])
            continue;
        if ((row.hiddenProvider && row.hiddenProvider()) || (row.enabledProvider && !row.enabledProvider()))
            continue;
        NSArray<SPKToggleMenuItem *> *items = row.userInfo[@"spk_toggleMenuItems"];
        if ([items isKindOfClass:[NSArray class]]) {
            for (SPKToggleMenuItem *item in SPKToggleMenuVisibleItems(items)) {
                if ((!item.enabledProvider || item.enabledProvider()) && [SPKUtils getBoolPref:item.defaultsKey])
                    count++;
            }
            continue;
        }
        // A number or a choice is not counted, and neither is an inner page.
        NSString *key = row.type == SPKTableCellSwitch ? row.defaultsKey : row.userInfo[SPKSettingMasterSwitchKey];
        if (row.type == SPKTableCellSwitch && row.switchValueProvider)
            count += SPKPrefIsAvailable(key) && row.switchValueProvider() ? 1 : 0;
        else if (key.length > 0 && SPKPrefIsAvailable(key))
            count += [SPKUtils getBoolPref:key] ? 1 : 0;
    }
    return count;
}

// `noun` is the word after the number: "change" or "active".
static SPKSetting *SPKRootRow(SPKSetting *topic, NSString *noun) {
    // These three pages build their sections only when needed.
    NSArray *eagerSections = topic.navSections;
    NSArray * (^lazySections)(void) = topic.searchSectionsProvider;
    if (eagerSections.count == 0 && lazySections == nil)
        return topic;
    topic.accessoryTextProvider = ^NSString * {
        NSUInteger count = 0;
        for (NSDictionary *section in eagerSections.count > 0 ? eagerSections : lazySections())
            count += SPKCountRows(section[@"rows"]) + SPKCountRows(section[SPKTopicSectionSharedRowsKey]);
        if (count == 0)
            return nil;
        BOOL plural = count > 1 && [noun isEqualToString:@"change"];
        return [NSString stringWithFormat:@"%lu %@%@", (unsigned long)count, noun, plural ? @"s" : @""];
    };
    return topic;
}

+ (NSArray *)sections {
    return @[
        @{
            // One page per Instagram screen.
            @"header" : @"Instagram",
            @"rows" : @[
                SPKRootRow([SPKFeedSettingsProvider rootSetting], @"change"),
                SPKRootRow([SPKStoriesSettingsProvider rootSetting], @"change"),
                SPKRootRow([SPKReelsSettingsProvider rootSetting], @"change"),
                SPKRootRow([SPKCommentsSettingsProvider rootSetting], @"change"),
                SPKRootRow([SPKExploreSettingsProvider rootSetting], @"change"),
                SPKRootRow([SPKMessagesSettingsProvider rootSetting], @"change"),
                SPKRootRow([SPKInstantsSettingsProvider rootSetting], @"change"),
                SPKRootRow([SPKProfileSettingsProvider rootSetting], @"change")
            ]
        },
        @{
            // What concerns no single screen.
            @"header" : @"Everywhere",
            @"rows" : @[
                SPKRootRow([SPKPrivacySettingsProvider rootSetting], @"change"),
                SPKRootRow([SPKAdsSettingsProvider rootSetting], @"change"),
                SPKRootRow([SPKSharingSettingsProvider rootSetting], @"change"),
                SPKRootRow([SPKInterfaceSettingsProvider rootSetting], @"change")
            ]
        },
        @{
            @"header" : @"Library",
            @"rows" : @[
                SPKRootRow([SPKGallerySettingsProvider rootSetting], @"active"),
                SPKRootRow([SPKDownloadsSettingsProvider rootSetting], @"active"),
                SPKRootRow([SPKProfileAnalyzerSettingsProvider rootSetting], @"active")
            ]
        },
        @{
            @"header" : @"PrimeGram",
            @"rows" : @[
                SPKRootRow([SPKToolsSettingsProvider rootSetting], @"active"),
                SPKRootRow([SPKDataSettingsProvider rootSetting], @"active")
            ]
        }
    ];
}

+ (NSString *)title {
    return @"PrimeGram";
}

@end
