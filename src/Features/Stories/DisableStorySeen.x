#import "../../InstagramHeaders.h"
#import "../../Shared/Stories/SPKStoryContext.h"
#import "../../Shared/Stories/SPKStoryLocalSeen.h"
#import "../../Tweak.h"
#import "../../Utils.h"

static inline BOOL SPKShouldBlockStoryAutoAdvance(void) {
    return [SPKUtils getBoolPref:@"stories_stop_auto_advance"] && !SPKForceStoryAutoAdvance;
}

// Shared by both seen entry points. A nil viewer is fine: seen locally then reads
// the active session and the section controller's reel.
static void SPKHandleStorySeenReport(id viewer, id sectionController, id item, void (^orig)(void)) {
    BOOL forcedStoryMatches = SPKForceMarkStoryAsSeen;
    if (forcedStoryMatches && SPKForcedStorySeenMediaPK.length > 0) {
        NSString *mediaPK = SPKStoryMediaIdentifier(item);
        forcedStoryMatches = [mediaPK isEqualToString:SPKForcedStorySeenMediaPK];
    }

    BOOL shouldBlockSeen = !SPKStorySeenReceiptsSessionEnabled() &&
                           SPKStoryManualSeenAppliesToContext(SPKStoryContextFromMedia(item));
    if (shouldBlockSeen && !forcedStoryMatches) {
        SPKLog(@"General", @"[Sparkle] Prevented automatic story seen marking");
        // Keep seen locally: the story still turns seen on this device, without
        // the receipt Instagram's own mark would queue.
        if (SPKStoryLocalSeenEnabled())
            SPKStoryLocalSeenMarkItem(viewer, sectionController, item);
        return;
    }

    orig();
    if (shouldBlockSeen)
        SPKStoryLocalSeenNoteItemSent(viewer, sectionController, item);
}

// Up to IG 453 the viewer view controller receives the seen callback.
%group SPKDisableStorySeenLegacyHooks

%hook IGStoryViewerViewController
- (void)fullscreenSectionController:(id)arg1 didMarkItemAsSeen:(id)arg2 {
    SPKHandleStorySeenReport(self, arg1, arg2, ^{
        %orig;
    });
}
%end

%end

// IG 454+ reports seen items through a dedicated reporter. Its viewer context is a
// weak Swift field, so it is not read.
%group SPKDisableStorySeenReporterHooks

%hook IGStoryViewerItemSeenReporter
- (void)reportSeenItem:(id)item sectionController:(id)sectionController {
    SPKHandleStorySeenReport(nil, sectionController, item, ^{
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

// Auto-advance hooks install unconditionally and read the pref per item, so the toggle
// works when turned on mid-session or on another account.
%group SPKStoryAutoAdvanceHooks

%hook IGStoryFullscreenSectionController
- (void)storyPlayerMediaViewDidPlayToEnd:(id)arg1 {
    if (SPKShouldBlockStoryAutoAdvance()) {
        return;
    }

    %orig;
}

- (void)advanceToNextReelForAutoScroll {
    if (SPKShouldBlockStoryAutoAdvance()) {
        return;
    }

    %orig;
}
%end

%end

// IG 450-454 can serve a Swift section controller, chosen per account by the server,
// that receives the same play-to-end callback.
%group SPKStoryAutoAdvanceSwiftHooks

%hook SPKStoryFullscreenSectionControllerSwift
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
        Class swiftSectionController = objc_getClass("_TtC39IGStoryFullscreenSectionControllerSwift39IGStoryFullscreenSectionControllerSwift");
        if (swiftSectionController)
            %init(SPKStoryAutoAdvanceSwiftHooks, SPKStoryFullscreenSectionControllerSwift = swiftSectionController);
    });

    if (!SPKStoryManualSeenEnabled() && SPKStoryManualSeenUserList(NO).count == 0) {
        return;
    }

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKDisableStorySeenHooks);
        Class viewerClass = objc_getClass("IGStoryViewerViewController");
        if (viewerClass && class_getInstanceMethod(viewerClass, NSSelectorFromString(@"fullscreenSectionController:didMarkItemAsSeen:")))
            %init(SPKDisableStorySeenLegacyHooks);
        Class reporterClass = SPKStoryViewerItemSeenReporterClass();
        if (reporterClass && class_getInstanceMethod(reporterClass, @selector(reportSeenItem:sectionController:)))
            %init(SPKDisableStorySeenReporterHooks, IGStoryViewerItemSeenReporter = reporterClass);
    });
}
