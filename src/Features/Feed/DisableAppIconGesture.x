#import "../../Utils.h"

// Turns off the long press on the Instagram logo that opens its paid icons. PrimeGram has its
// own icon page.

%group SPKDisableAppIconGestureHooks

// The logo.
%hook _TtC16IGHomeFeedHeader20IGHomeFeedHeaderView
- (void)_logoLongPressed:(id)arg1 {
    if ([SPKUtils getBoolPref:@"feed_disable_appicon_gesture"]) {
        return;
    }
    %orig(arg1);
}
%end

// The page that receives the gesture.
%hook _TtC16IGHomeFeedHeader30IGHomeFeedHeaderViewController
- (void)headerDidLongPressLogo:(id)arg1 {
    if ([SPKUtils getBoolPref:@"feed_disable_appicon_gesture"]) {
        return;
    }
    %orig(arg1);
}
%end

%end

void SPKInstallDisableAppIconGestureHooksIfEnabled(void) {
    if (![SPKUtils getBoolPref:@"feed_disable_appicon_gesture"])
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKDisableAppIconGestureHooks);
    });
}
