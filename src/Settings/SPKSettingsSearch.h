#import <Foundation/Foundation.h>

#import "SPKSetting.h"

NS_ASSUME_NONNULL_BEGIN

// What the search of the settings finds, and what it offers before anything is typed.

NSString *SPKSettingsNormalizedQuery(NSString *_Nullable query);
NSArray<NSString *> *SPKSettingsSearchTokens(NSString *query);
BOOL SPKSettingsRowIsSearchable(SPKSetting *row);
BOOL SPKSettingsRowMatchesTokens(SPKSetting *row, NSArray<NSString *> *tokens, NSString *_Nullable path, NSString *_Nullable sectionTitle, NSString *_Nullable sectionHelp);
/// "Messages › Chat".
NSString *SPKSettingsBreadcrumbText(NSArray<NSString *> *components);

/// The rows found in these sections and on every page below, under the path that leads to them.
NSMutableArray *SPKSettingsSearchSections(NSArray *sections, NSString *query);

/// Remembers a change, for the list of the last ones.
void SPKSettingsNoteRecentChange(SPKSetting *row);
/// The last settings changed, then every change and every hold gesture, each on a page.
NSArray *SPKSettingsSearchStartSections(void);

NS_ASSUME_NONNULL_END
