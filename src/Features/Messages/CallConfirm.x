#import "../../Utils.h"

static NSString *const kSPKAudioCallConfirmKey = @"msgs_confirm_audio_call";
static NSString *const kSPKVideoCallConfirmKey = @"msgs_confirm_video_call";

static BOOL SPKShouldConfirmCall(NSString *key) {
    return [SPKUtils getBoolPref:key];
}

static void SPKConfirmCall(BOOL audio, NSString *message, void (^call)(void)) {
    if (!SPKShouldConfirmCall(audio ? kSPKAudioCallConfirmKey : kSPKVideoCallConfirmKey)) {
        call();
        return;
    }
    [SPKUtils showConfirmation:call
                         title:audio ? @"Start an audio call" : @"Start a video call"
                       message:message];
}

%group SPKCallConfirmHooks

// Every call button of a chat. Source 2 is the button of a missed call or of one in progress.
%hook IGDirectThreadCallButtonsCoordinator
- (void)_didTapButtonWithCallType:(NSInteger)callType tapSource:(NSInteger)source {
    NSString *message = source == 2 ? @"The call starts right away." : @"The other phone rings right away.";
    SPKConfirmCall(callType == 1, message, ^{
        %orig;
    });
}

%end

// Instagram can put both calls in the menu of a single button. A call from that menu has source 1.
%hook _TtC34IGDirectVideoCallFeatureController34IGDirectVideoCallFeatureController
- (void)threadCallButtonsCoordinatorDidTapCallButton:(id)button callType:(NSInteger)callType tapSource:(NSInteger)source {
    if (source != 1) {
        %orig;
        return;
    }
    SPKConfirmCall(callType == 1, @"The other phone rings right away.", ^{
        %orig;
    });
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
