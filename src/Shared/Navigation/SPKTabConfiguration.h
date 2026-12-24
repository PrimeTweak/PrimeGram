#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString *const SPKTabLayoutDefault;
FOUNDATION_EXPORT NSString *const SPKTabLayoutCustom;
FOUNDATION_EXPORT NSString *const SPKTabLayoutClassic;

FOUNDATION_EXPORT NSString *const SPKTabIdentifierFeed;
FOUNDATION_EXPORT NSString *const SPKTabIdentifierClips;
FOUNDATION_EXPORT NSString *const SPKTabIdentifierDirect;
FOUNDATION_EXPORT NSString *const SPKTabIdentifierSearch;
FOUNDATION_EXPORT NSString *const SPKTabIdentifierProfile;
/// The "+" tab, only in the Classic layout.
FOUNDATION_EXPORT NSString *const SPKTabIdentifierCreate;
/// "Saved" uses the place of a hidden tab. There are never more than five.
FOUNDATION_EXPORT NSString *const SPKTabIdentifierSaved;

FOUNDATION_EXPORT NSString *const SPKTabSavedCarrierNone;

FOUNDATION_EXPORT NSString *const SPKPrefTabLayout;
FOUNDATION_EXPORT NSString *const SPKPrefCustomTabOrder;
FOUNDATION_EXPORT NSString *const SPKPrefSavedTabCarrier;
FOUNDATION_EXPORT NSString *const SPKPrefLaunchTab;
FOUNDATION_EXPORT NSString *const SPKPrefSwipeTabs;
/// Hides the tab bar when Messages is alone.
FOUNDATION_EXPORT NSString *const SPKPrefHideTabBarWhenSingle;

#ifdef __cplusplus
extern "C" {
#endif

/// The five tabs, in the usual order.
NSArray<NSString *> *SPKCanonicalTabIdentifiers(void);
/// The same, with "+".
NSArray<NSString *> *SPKTabEditableIdentifiers(void);
/// The five tabs, with "Saved".
NSArray<NSString *> *SPKTabOrderableIdentifiers(void);
/// The hidden tabs whose place "Saved" can use, the best first. Only in the Custom layout.
NSArray<NSString *> *SPKTabSavedCarrierPreferenceForLayout(NSString *layout);
/// YES when this tab has a place in this layout.
BOOL SPKTabOccupiesBarSlot(NSString *identifier, NSString *layout);
NSArray<NSString *> *SPKNormalizeTabOrder(id _Nullable value);
NSString *SPKNormalizedTabLayout(id _Nullable value);
NSString *SPKNormalizedSavedCarrier(id _Nullable value);

/// The place "Saved" uses now, or `SPKTabSavedCarrierNone`.
NSString *SPKEffectiveSavedCarrier(void);

/// The only tab left, or nil.
NSString *_Nullable SPKSingleVisibleTabIdentifier(NSString *layout,
                                                  NSSet<NSString *> *hidden,
                                                  NSString *savedCarrier);
/// Same, for the current settings.
NSString *_Nullable SPKSingleVisibleTabIdentifierFromPreferences(void);
/// YES when Messages is alone.
BOOL SPKTabConfigurationIsMessagesOnly(void);

NSString *SPKTabTitle(NSString *identifier);
NSString *SPKTabIconName(NSString *identifier);
NSString *SPKTabHidePreferenceKey(NSString *identifier);
NSString *SPKTabLaunchPreferenceValue(NSString *identifier);
NSString *_Nullable SPKTabIdentifierForLaunchPreference(NSString *value);
/// The tab Instagram opens on. A hidden one is replaced by the first visible one. nil when all
/// are hidden.
NSString *_Nullable SPKEffectiveLaunchTabIdentifierFromPreferences(void);

/// Converts older settings. Can be called several times.
void SPKMigrateTabConfigurationIfNeeded(void);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
