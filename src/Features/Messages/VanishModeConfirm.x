#import "../../Utils.h"

static inline BOOL SPKBlockDisappearingSwipeUpEnabled(void) {
    return [SPKUtils getBoolPref:@"msgs_disable_vanish_swipe_up"];
}

static inline BOOL SPKHideVanishScreenshotEnabled(void) {
    return [SPKUtils getBoolPref:@"msgs_hide_vanish_screenshot"];
}

%group SPKShhConfirmHooks

%hook IGDirectBottomSwipeableScrollManager
- (id)initWithKeyboardVisibleSwipeThreshold:(double)arg1
               keyboardHiddenSwipeThreshold:(double)arg2
                           keyboardObserver:(id)arg3
                       enableHapticFeedback:(BOOL)arg4
                                launcherSet:(id)arg5 {
    if (SPKBlockDisappearingSwipeUpEnabled()) {
        return nil;
    }

    return %orig;
}

%end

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
- (void)messageListViewControllerDidToggleShhMode:(id)arg1 {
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
        Class scrollManager = SPKResolveIGClass(@"IGDirectThreadViewBottomSwipeFeatureController.IGDirectBottomSwipeableScrollManager");
        Class bottomSwipeController = SPKResolveIGClass(@"IGDirectThreadViewBottomSwipeFeatureController.IGDirectThreadViewBottomSwipeFeatureController");
        %init(SPKShhConfirmHooks, IGDirectBottomSwipeableScrollManager = scrollManager, IGDirectThreadViewBottomSwipeFeatureController = bottomSwipeController);
    });
}
