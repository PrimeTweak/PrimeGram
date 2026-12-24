#import "../../InstagramHeaders.h"
#import "../../Shared/AutoSave/SPKAutoSave.h"
#import "../../Shared/Stories/SPKStoryAutoSave.h"
#import "../../Shared/UI/SPKNotificationCenter.h"

// Separate from the action button, since auto-save works without it.
%group SPKStoryAutoSaveHooks

%hook IGStoryFullscreenOverlayView
- (void)layoutSubviews {
    %orig;
    SPKStoryAutoSaveConsiderOverlay((UIView *)self);
}
%end

// Downloads continue after the viewer closes. The Gallery refuses duplicates anyway.
%hook IGStoryViewerViewController
- (void)viewDidDisappear:(BOOL)animated {
    %orig;
    SPKAutoSaveSessionDidEnd();
    SPKStoryAutoSaveViewerSessionDidEnd();
}
%end

%end

// Always installed, since the option is read each time.
void SPKInstallStoryAutoSaveHooksIfEnabled(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        SPKAutoSaveRegisterNotificationIdentifier(kSPKNotificationStoryAutoSave);
        SPKAutoSaveStartWatching();
        %init(SPKStoryAutoSaveHooks);
    });
}
