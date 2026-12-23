#import "../../Utils.h"

// Read while Instagram builds the Home feed, which then has no row of stories at all.
%group SPKHideStoryTrayHooks

%hook IGMainFeedViewModel
- (BOOL)hidesStoriesTray {
    return [SPKUtils getBoolPref:@"feed_hide_stories_tray"] ? YES : %orig;
}
%end

%hook IGTempHCImmersiveFeedViewModel
- (BOOL)hidesStoriesTray {
    return [SPKUtils getBoolPref:@"feed_hide_stories_tray"] ? YES : %orig;
}
%end

%end

void SPKInstallHideStoryTrayHooksIfEnabled(void) {
    if (![SPKUtils getBoolPref:@"feed_hide_stories_tray"])
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKHideStoryTrayHooks);
    });
}
