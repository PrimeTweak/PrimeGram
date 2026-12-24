#import "../../InstagramHeaders.h"
#import "../../Shared/AutoSave/SPKAutoSave.h"
#import "../../Shared/Messages/SPKDirectAutoSave.h"
#import "../../Shared/UI/SPKNotificationCenter.h"

// Separate from the action button, since auto-save works without it.
%group SPKDirectAutoSaveHooks

%hook IGDirectVisualMessageViewerController

// Called each time another photo or video comes on screen.
- (void)storyPlayerMediaViewDidLoad:(id)load loadSource:(id)source networkRequestSummary:(id)summary {
    %orig;
    SPKDirectAutoSaveConsiderController((UIViewController *)self);
}

- (void)storyPlayerMediaViewDidBeginPlayback:(id)playback {
    %orig;
    SPKDirectAutoSaveConsiderController((UIViewController *)self);
}

// Downloads continue after the viewer closes. The Gallery refuses duplicates anyway.
- (void)viewDidDisappear:(BOOL)animated {
    %orig;
    SPKAutoSaveSessionDidEnd();
    SPKDirectAutoSaveViewerSessionDidEnd();
}

%end

%end

// Always installed, since the option is read each time.
void SPKInstallDirectAutoSaveHooksIfEnabled(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        SPKAutoSaveRegisterNotificationIdentifier(kSPKNotificationDirectAutoSave);
        SPKAutoSaveStartWatching();
        %init(SPKDirectAutoSaveHooks);
    });
}
