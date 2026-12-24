#import "../../InstagramHeaders.h"
#import "../../Utils.h"
#import "ReelsAutoScrollDefault.h"
#import <objc/runtime.h>

// Starts auto scroll on or off as chosen. The button in the reel still changes it until the
// next launch.

static const void *kSPKAutoScrollAppliedModeKey = &kSPKAutoScrollAppliedModeKey;

NSString *SPKReelsAutoScrollEffectiveMode(void) {
    if ([SPKUtils getBoolPref:@"reels_disable_scrolling"])
        return @"off";
    return [SPKUtils getStringPref:@"reels_auto_scroll_default"] ?: @"default";
}

static void SPKApplyReelsAutoScrollDefault(id controller) {
    if (!controller)
        return;

    NSString *mode = SPKReelsAutoScrollEffectiveMode();
    BOOL enable;
    if ([mode isEqualToString:@"on"]) {
        enable = YES;
    } else if ([mode isEqualToString:@"off"]) {
        enable = NO;
    } else {
        return;
    }

    NSString *applied = objc_getAssociatedObject(controller, kSPKAutoScrollAppliedModeKey);
    if ([applied isEqualToString:mode])
        return;
    objc_setAssociatedObject(controller, kSPKAutoScrollAppliedModeKey, mode, OBJC_ASSOCIATION_COPY_NONATOMIC);

    if (![controller respondsToSelector:@selector(setUserEnabled:)]) {
        return;
    }
    [controller setUserEnabled:enable];
}

%group SPKReelsAutoScrollDefaultHooks

%hook _TtC19IGSundialAutoScroll19IGSundialAutoScroll
- (id)initWith:(id)userDefaults launcherSet:(id)launcherSet {
    id result = %orig;
    SPKApplyReelsAutoScrollDefault(result);
    return result;
}
%end

%hook IGUserSession
- (id)autoScrollController {
    id controller = %orig;
    SPKApplyReelsAutoScrollDefault(controller);
    return controller;
}
%end

%end

void SPKInstallReelsAutoScrollDefaultHooksIfEnabled(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        Class autoScrollClass = objc_getClass("_TtC19IGSundialAutoScroll19IGSundialAutoScroll");
        if (!autoScrollClass) {
            return;
        }
        %init(SPKReelsAutoScrollDefaultHooks, _TtC19IGSundialAutoScroll19IGSundialAutoScroll = autoScrollClass);
    });
}
