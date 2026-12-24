#import <UIKit/UIKit.h>

#ifdef __cplusplus
extern "C" {
#endif

// The glass behind the tweak's buttons in Instagram's bars. It copies the glass of the button
// beside it, so both always look the same.

// A round piece of glass, empty until the first copy. nil before iOS 26.
UIView *SPKChromeGlassMirrorMakeBubble(NSString *accessibilityIdentifier);

// Puts it behind the icon and makes both round.
void SPKChromeGlassMirrorAttach(UIView *glassView, UIButton *button);

// Copies the glass found in `chromeView`, with its visibility. Returns that visibility, below 0
// when there is no glass.
CGFloat SPKChromeGlassMirrorSync(UIView *glassView, UIView *chromeView);

#ifdef __cplusplus
}
#endif
