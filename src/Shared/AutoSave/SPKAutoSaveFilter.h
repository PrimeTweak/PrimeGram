#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#import "../UI/SPKUserListViewController.h"

NS_ASSUME_NONNULL_BEGIN

/// Whose photos and videos are saved automatically: everyone except a list, or only a list.
/// Stories, messages and Instants each have their own lists. So do activity notifications.

@interface SPKAutoSaveFilterConfig : NSObject

/// The switch of the feature.
@property (nonatomic, copy) NSString *enabledKey;
/// "all" or "selected". Without a key, only the list counts.
@property (nonatomic, copy) NSString *filterModeKey;
/// One list for each mode, so both are kept.
@property (nonatomic, copy) NSString *excludedKey;
@property (nonatomic, copy) NSString *includedKey;

/// What identifies an entry: "pk", "threadId" or "username".
@property (nonatomic, copy) NSString *identityField;
/// What the list is sorted by.
@property (nonatomic, copy) NSString *sortField;
/// "Users", "Chats" or "People".
@property (nonatomic, copy) NSString *subjectPlural;
/// The message shown when the list changes.
@property (nonatomic, copy) NSString *ruleNotificationIdentifier;

/// One list per account, even when the settings are shared between accounts.
@property (nonatomic, assign) BOOL alwaysAccountScopedLists;
@end

#ifdef __cplusplus
extern "C" {
#endif

/// Without "@", spaces or capitals, so a typed name is found.
NSString *SPKAutoSaveFilterNormalizedUsername(NSString *_Nullable username);

BOOL SPKAutoSaveFilterEnabled(SPKAutoSaveFilterConfig *config);
/// YES when everyone is saved except the list, NO when only the list is.
BOOL SPKAutoSaveFilterAllMode(SPKAutoSaveFilterConfig *config);
/// "Excluded Users", "Selected Chats", or "People" without a mode.
NSString *SPKAutoSaveFilterListTitle(SPKAutoSaveFilterConfig *config);

NSArray<NSDictionary *> *SPKAutoSaveFilterList(SPKAutoSaveFilterConfig *config);
void SPKAutoSaveFilterSetList(SPKAutoSaveFilterConfig *config, NSArray<NSDictionary *> *entries);
BOOL SPKAutoSaveFilterListContains(SPKAutoSaveFilterConfig *config, NSString *_Nullable identity);
/// The final answer for one person or chat.
BOOL SPKAutoSaveFilterApplies(SPKAutoSaveFilterConfig *config, NSString *_Nullable identity);

/// Adds the entry, or removes it. YES when it is now in the list.
BOOL SPKAutoSaveFilterToggleEntry(SPKAutoSaveFilterConfig *config, NSDictionary *entry);
void SPKAutoSaveFilterRemoveIdentity(SPKAutoSaveFilterConfig *config, NSString *_Nullable identity);

/// "Off", "All Users", "All · 2 excluded" or "3 Selected".
NSString *SPKAutoSaveFilterSummary(SPKAutoSaveFilterConfig *config);

/// YES while the list is on screen, so no message offers to open it.
BOOL SPKAutoSaveFilterListUIVisible(void);

#ifdef __cplusplus
}
#endif

/// The common part of the three list pages.
@interface SPKAutoSaveFilterListViewController : SPKUserListViewController
@property (nonatomic, strong, readonly) SPKAutoSaveFilterConfig *config;
- (instancetype)initWithConfig:(SPKAutoSaveFilterConfig *)config;
/// The name shown when an entry is removed.
- (nullable NSString *)removalDisplayNameForEntry:(NSDictionary *)entry;
@end

NS_ASSUME_NONNULL_END
