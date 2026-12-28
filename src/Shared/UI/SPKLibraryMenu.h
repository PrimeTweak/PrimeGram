#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

#ifdef __cplusplus
extern "C" {
#endif

/// A row of a menu, with one of the tweak's icons.
UIAction *SPKMenuAction(NSString *title, NSString *iconName, void (^handler)(void));
/// The screens with everything PrimeGram keeps: Gallery, Downloads, Deleted messages and Profile
/// analyzer.
NSArray<UIAction *> *SPKLibraryMenuActions(void);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
