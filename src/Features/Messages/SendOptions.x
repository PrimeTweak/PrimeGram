#import <objc/message.h>
#import <objc/runtime.h>

#import "../../Shared/Messages/SPKDirectReflection.h"
#import "../../Utils.h"

%group SPKSendSilentlyHooks

// Only what is sent, not what is received.
%hook IGDirectOutgoingMessagePayload
- (BOOL)sendSilently {
    return [SPKUtils getBoolPref:@"msgs_send_silently"] ? YES : %orig;
}
%end

%end

%group SPKSendHDHooks

// Turns on Instagram's HD button in the photo picker, where there is one.
%hook IGDirectUnifiedGalleryViewController
- (void)viewDidLoad {
    %orig;
    if (![SPKUtils getBoolPref:@"msgs_send_hd"])
        return;
    Ivar available = class_getInstanceVariable(object_getClass(self), "_isHDToggleAvailable");
    id settings = SPKDirectIvarValue(self, "_hdToggleSettings");
    SEL isOn = NSSelectorFromString(@"isHDToggleOn");
    SEL setState = NSSelectorFromString(@"_setHDToggleState:");
    if (!available || !*((BOOL *)((uint8_t *)(__bridge void *)self + ivar_getOffset(available))) ||
        ![settings respondsToSelector:isOn] || ![(id)self respondsToSelector:setState])
        return;
    if (!((BOOL (*)(id, SEL))objc_msgSend)(settings, isOn))
        ((void (*)(id, SEL, BOOL))objc_msgSend)(self, setState, YES);
}
%end

%end

void SPKInstallSendSilentlyHooksIfEnabled(void) {
    if (![SPKUtils getBoolPref:@"msgs_send_silently"])
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKSendSilentlyHooks);
    });
}

void SPKInstallSendHDHooksIfEnabled(void) {
    if (![SPKUtils getBoolPref:@"msgs_send_hd"])
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKSendHDHooks);
    });
}
