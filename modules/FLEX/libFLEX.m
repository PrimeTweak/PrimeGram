// What the tweak looks up in libFLEX.dylib. The names are those of the FLEXing package, which a
// jailbreak may have installed instead.

#import "FLEXManager.h"
#import "FLEXWindow.h"

id FLXGetManager(void) {
    return FLEXManager.sharedManager;
}

SEL FLXRevealSEL(void) {
    return @selector(showExplorer);
}

Class FLXWindowClass(void) {
    return FLEXWindow.class;
}
