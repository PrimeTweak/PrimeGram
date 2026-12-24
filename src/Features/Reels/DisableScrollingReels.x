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

// The auto scroll buttons do nothing while "One reel at a time" is on.
%hook IGSundialFeedViewController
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

// Keeps auto scroll off while "One reel at a time" is on.
%hook _TtC19IGSundialAutoScroll19IGSundialAutoScroll
- (void)setUserEnabled:(BOOL)enabled {
    %orig([SPKUtils getBoolPref:@"reels_disable_scrolling"] ? NO : enabled);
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
