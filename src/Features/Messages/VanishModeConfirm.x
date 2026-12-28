#import "../../Utils.h"

static inline BOOL SPKBlockDisappearingSwipeUpEnabled(void) {
    return [SPKUtils getBoolPref:@"msgs_disable_vanish_swipe_up"];
}

static inline BOOL SPKHideVanishScreenshotEnabled(void) {
    return [SPKUtils getBoolPref:@"msgs_hide_vanish_screenshot"];
}

%group SPKShhConfirmHooks

%hook IGDirectThreadViewBottomSwipeFeatureController
// Instagram creates this object another way for some accounts. Without it, the swipe does
// nothing.
- (void)setupBottomSwipeableScrollManagerIfNecessary {
    if (SPKBlockDisappearingSwipeUpEnabled()) {
        return;
    }

    %orig;
}

- (void)swipeableScrollManagerDidEndDraggingAboveSwipeThreshold:(id)arg1 {
    if (SPKBlockDisappearingSwipeUpEnabled()) {
        return;
    }

    if ([SPKUtils getBoolPref:@"msgs_confirm_vanish_mode"]) {
        [SPKUtils
            showConfirmation:^(void) {
                %orig;
            }
                       title:@"Change disappearing messages"
                     message:@"Both sides see the change, and it applies to what is sent from now on."];
    } else {
        return %orig;
    }
}
%end

%hook IGDirectThreadViewMessageListFeatureController
- (void)messageListViewControllerDidTakeScreenshot:(id)arg1 isRecording:(BOOL)arg2 productType:(NSInteger)arg3 {
    if (SPKHideVanishScreenshotEnabled()) {
        return;
    }

    %orig;
}
%end

%end

void SPKInstallShhConfirmHooksIfNeeded(void) {
    if (![SPKUtils getBoolPref:@"msgs_disable_vanish_swipe_up"] &&
        ![SPKUtils getBoolPref:@"msgs_hide_vanish_screenshot"] &&
        ![SPKUtils getBoolPref:@"msgs_confirm_vanish_mode"]) {
        return;
    }

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        Class bottomSwipeController = SPKResolveIGClass(@"IGDirectThreadViewBottomSwipeFeatureController.IGDirectThreadViewBottomSwipeFeatureController");
        Class messageListController = SPKResolveIGClass(@"IGDirectThreadViewMessageListFeatureController.IGDirectThreadViewMessageListFeatureController");
        %init(SPKShhConfirmHooks,
              IGDirectThreadViewBottomSwipeFeatureController = bottomSwipeController,
              IGDirectThreadViewMessageListFeatureController = messageListController);
    });
}
