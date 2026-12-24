#import "../../Utils.h"

static NSString *const kSPKAudioCallConfirmKey = @"msgs_confirm_audio_call";
static NSString *const kSPKVideoCallConfirmKey = @"msgs_confirm_video_call";

static BOOL SPKShouldConfirmCall(NSString *key) {
    return [SPKUtils getBoolPref:key];
}

%group SPKCallConfirmHooks

%hook IGDirectThreadCallButtonsCoordinator
// Voice call
- (void)_didTapAudioButton {
    if (SPKShouldConfirmCall(kSPKAudioCallConfirmKey)) {
        [SPKUtils
            showConfirmation:^(void) {
                %orig;
            }
                       title:@"Start audio call"
                     message:@"The call starts as soon as you confirm."];
    } else {
        return %orig;
    }
}

// Video call
- (void)_didTapVideoButton {
    if (SPKShouldConfirmCall(kSPKVideoCallConfirmKey)) {
        [SPKUtils
            showConfirmation:^(void) {
                %orig;
            }
                       title:@"Start video call"
                     message:@"The call starts as soon as you confirm."];
    } else {
        return %orig;
    }
}

%end

%end

void SPKInstallCallConfirmHooksIfEnabled(void) {
    if (!SPKShouldConfirmCall(kSPKAudioCallConfirmKey) && !SPKShouldConfirmCall(kSPKVideoCallConfirmKey))
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKCallConfirmHooks);
    });
}
