#import "../../InstagramHeaders.h"
#import "../../Utils.h"

// Channels at the top of the inbox
%group SPKNoSuggestedChatsHooks

%hook IGDirectInboxHeaderSectionController
- (id)viewModel {
    if ([[%orig title] isEqualToString:@"Suggested"]) {

        if ([SPKUtils getBoolPref:@"msgs_hide_suggested_chats"]) {
            return nil;
        }
    }

    return %orig;
}
%end

%end

void SPKInstallNoSuggestedChatsHooksIfEnabled(void) {
    if (![SPKUtils getBoolPref:@"msgs_hide_suggested_chats"])
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKNoSuggestedChatsHooks,
                       IGDirectInboxHeaderSectionController = SPKResolveIGClass(@"IGDirectInboxViewControllerSwift.IGDirectInboxHeaderSectionController"));
    });
}
