#import "../../Utils.h"

%group SPKStickerInteractConfirmHooks

%hook IGStoryViewerTapTarget
- (void)_didTap:(id)arg1 forEvent:(id)arg2 {
    if ([SPKUtils getBoolPref:@"stories_confirm_sticker"]) {
        [SPKUtils
            showConfirmation:^(void) {
                %orig;
            }
                       title:@"Answer the sticker"
                     message:@"The author sees your answer."];
    } else {
        return %orig;
    }
}
%end

%end

void SPKInstallStickerInteractConfirmHooksIfEnabled(void) {
    if (![SPKUtils getBoolPref:@"stories_confirm_sticker"])
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKStickerInteractConfirmHooks);
    });
}
