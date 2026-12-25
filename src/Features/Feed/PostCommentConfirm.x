#import "../../Utils.h"

%group SPKPostCommentConfirmHooks

%hook IGCommentComposer.IGCommentComposerController
- (void)onSendButtonTap {
    if ([SPKUtils getBoolPref:@"feed_confirm_post_comment"]) {
        [SPKUtils
            showConfirmation:^(void) {
                %orig;
            }
                       title:@"Post the comment"
                     message:@"Everyone sees it right away."];
    } else {
        return %orig;
    }
}
%end

%end

void SPKInstallPostCommentConfirmHooksIfEnabled(void) {
    if (![SPKUtils getBoolPref:@"feed_confirm_post_comment"])
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKPostCommentConfirmHooks);
    });
}
