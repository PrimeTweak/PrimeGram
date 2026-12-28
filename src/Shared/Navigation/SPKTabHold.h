#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// What holding a tab opens. One choice per tab.

/// Whatever Instagram opens, such as the accounts on Profile.
FOUNDATION_EXPORT NSString *const SPKTabHoldInstagram;
FOUNDATION_EXPORT NSString *const SPKTabHoldPrimeGram;
FOUNDATION_EXPORT NSString *const SPKTabHoldLibrary;
FOUNDATION_EXPORT NSString *const SPKTabHoldGallery;
FOUNDATION_EXPORT NSString *const SPKTabHoldCopiedLink;

/// Every tab button reads its choice again.
FOUNDATION_EXPORT NSNotificationName const SPKTabHoldDidChangeNotification;

#ifdef __cplusplus
extern "C" {
#endif

NSString *SPKTabHoldPreferenceKey(NSString *identifier);
/// What each of these tabs opens. When only a hidden tab opens PrimeGram, the first one of these
/// takes over, so there is always a way in.
NSDictionary<NSString *, NSString *> *SPKTabHoldChoices(NSArray<NSString *> *tabs);
/// Saves a choice made while these tabs are shown.
void SPKSetTabHoldChoice(NSString *choice, NSString *identifier, NSArray<NSString *> *tabs);
/// The tabs on screen, as last applied.
NSArray<NSString *> *SPKTabsOnScreen(void);
/// What the tab opens now.
NSString *SPKTabHoldAction(NSString *identifier);

/// Turns the three older shortcut settings into one choice per tab.
void SPKMigrateTabHoldIfNeeded(void);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
