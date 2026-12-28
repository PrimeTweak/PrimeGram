#import "../../Utils.h"

%group SPKFollowRequestConfirmHooks

%hook IGPendingRequestView
- (BOOL)_onApproveButtonTapped {
    if ([SPKUtils getBoolPref:@"msgs_confirm_follow_request"]) {
        [SPKUtils
            showConfirmation:^(void) {
                %orig;
            }
                       title:@"Accept the request"
                     message:@"They start following you."];
        return YES;
    } else {
        return %orig;
    }
}
- (BOOL)_onIgnoreButtonTapped {
    if ([SPKUtils getBoolPref:@"msgs_confirm_follow_request"]) {
        [SPKUtils
            showConfirmation:^(void) {
                %orig;
            }
                       title:@"Decline the request"
                     message:@"The request is removed."];
        return YES;
    } else {
        return %orig;
    }
}
%end

%end

extern "C" void SPKInstallFollowRequestConfirmHooksIfEnabled(void) {
    if (![SPKUtils getBoolPref:@"msgs_confirm_follow_request"])
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKFollowRequestConfirmHooks);
    });
}
