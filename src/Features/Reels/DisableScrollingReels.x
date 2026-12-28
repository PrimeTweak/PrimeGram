#import "../../InstagramHeaders.h"
#import "../../Utils.h"

%group SPKDisableScrollingReelsHooks

%hook IGUnifiedVideoCollectionView
- (void)didMoveToWindow {
    %orig;

    if ([SPKUtils getBoolPref:@"reels_disable_scrolling"]) {
        self.scrollEnabled = false;
    }
}

- (void)setScrollEnabled:(BOOL)arg1 {
    if ([SPKUtils getBoolPref:@"reels_disable_scrolling"]) {
        return %orig(NO);
    }

    return %orig;
}
%end

// The auto scroll buttons do nothing while "Reel swiping" is off.
%hook _TtC26IGSundialFeedNavigationBar36IGSundialFeedNavigationBarController
- (void)viewerNavigationBarDidTapAutoScrollButton:(id)navigationBar buttonView:(id)buttonView {
    if (![SPKUtils getBoolPref:@"reels_disable_scrolling"])
        %orig;
}
%end

%hook _TtC30IGSundialViewerControlsOverlay41IGSundialViewerAutoScrollButtonController
- (void)autoScrollButtonTapped {
    if (![SPKUtils getBoolPref:@"reels_disable_scrolling"])
        %orig;
}
%end

// Auto scroll can also be turned on from the menu of a reel, so it always answers that it is off.
%hook _TtC19IGSundialAutoScroll19IGSundialAutoScroll
- (BOOL)isEnabled {
    return [SPKUtils getBoolPref:@"reels_disable_scrolling"] ? NO : %orig;
}
%end

%end

void SPKInstallDisableScrollingReelsHooksIfEnabled(void) {
    if (![SPKUtils getBoolPref:@"reels_disable_scrolling"])
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKDisableScrollingReelsHooks);
    });
}
