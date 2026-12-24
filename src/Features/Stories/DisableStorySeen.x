#import "../../InstagramHeaders.h"
#import "../../Shared/Stories/SPKStoryContext.h"
#import "../../Shared/Stories/SPKStoryLocalSeen.h"
#import "../../Tweak.h"
#import "../../Utils.h"

static inline BOOL SPKShouldBlockStoryAutoAdvance(void) {
    return [SPKUtils getBoolPref:@"stories_stop_auto_advance"] && !SPKForceStoryAutoAdvance;
}

// Decides whether a story is reported as seen.
static void SPKHandleStorySeenReport(id sectionController, id item, void (^orig)(void)) {
    BOOL forcedStoryMatches = SPKForceMarkStoryAsSeen;
    if (forcedStoryMatches && SPKForcedStorySeenMediaPK.length > 0) {
        NSString *mediaPK = SPKStoryMediaIdentifier(item);
        forcedStoryMatches = [mediaPK isEqualToString:SPKForcedStorySeenMediaPK];
    }

    BOOL shouldBlockSeen = !SPKStorySeenReceiptsSessionEnabled() &&
                           SPKStoryManualSeenAppliesToContext(SPKStoryContextFromMedia(item));
    if (shouldBlockSeen && !forcedStoryMatches) {
        // Still shown as seen on this phone, without telling its author.
        if (SPKStoryLocalSeenEnabled())
            SPKStoryLocalSeenMarkItem(sectionController, item);
        return;
    }

    orig();
    if (shouldBlockSeen)
        SPKStoryLocalSeenNoteItemSent(sectionController, item);
}

// Instagram reports the stories seen here.
%group SPKDisableStorySeenReporterHooks

%hook IGStoryViewerItemSeenReporter
- (void)reportSeenItem:(id)item sectionController:(id)sectionController {
    SPKHandleStorySeenReport(sectionController, item, ^{
        %orig;
    });
}
%end

%end

%group SPKDisableStorySeenHooks

%hook IGStoryViewerViewController
- (void)viewDidDisappear:(BOOL)animated {
    %orig(animated);
    SPKStoryEndSeenReceiptsSessionForViewer((UIViewController *)self);
}
%end

%end

// Always installed, since the option is read for each story.
%group SPKStoryAutoAdvanceHooks

%hook IGStoryFullscreenSectionController
- (void)storyPlayerMediaViewDidPlayToEnd:(id)arg1 {
    if (SPKShouldBlockStoryAutoAdvance()) {
        return;
    }

    %orig;
}

%end

%end

void SPKInstallDisableStorySeenHooksIfNeeded(void) {
    static dispatch_once_t advanceOnceToken;
    dispatch_once(&advanceOnceToken, ^{
        Class sectionController = SPKStoryFullscreenSectionControllerClass();
        if (sectionController)
            %init(SPKStoryAutoAdvanceHooks, IGStoryFullscreenSectionController = sectionController);
    });

    if (!SPKStoryManualSeenEnabled() && SPKStoryManualSeenUserList(NO).count == 0) {
        return;
    }

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKDisableStorySeenHooks);
        Class reporterClass = SPKStoryViewerItemSeenReporterClass();
        if (reporterClass && class_getInstanceMethod(reporterClass, @selector(reportSeenItem:sectionController:)))
            %init(SPKDisableStorySeenReporterHooks, IGStoryViewerItemSeenReporter = reporterClass);
    });
}
