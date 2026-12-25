#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

#ifdef __cplusplus
extern "C" {
#endif

/// The menu of a button added to Instagram: the tweak's own while PrimeGram menu style is on,
/// else the one of iOS. `elements` is read each time it opens. NO for `opensOnTap` leaves the tap
/// to the button, and a long press opens the menu.
void SPKSetButtonMenu(UIButton *button, BOOL opensOnTap, NSArray<UIMenuElement *> * (^elements)(void));

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
