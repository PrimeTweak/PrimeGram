#import "../../Utils.h"

%group SPKVisualMsgModifierHooks

%hook IGDirectVisualMessage
- (NSInteger)viewMode {
    NSInteger mode = %orig;

    // 0: view once, 1: replayable

    if ([SPKUtils getBoolPref:@"msgs_disable_view_once"]) {
        if (mode == 0) {
            mode = 1;

        }
    }

    return mode;
}
%end

%end

void SPKInstallVisualMsgModifierHooksIfEnabled(void) {
    if (![SPKUtils getBoolPref:@"msgs_disable_view_once"])
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKVisualMsgModifierHooks);
    });
}
