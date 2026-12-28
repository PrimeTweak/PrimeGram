#import "../../Utils.h"
#import <objc/message.h>

// Instagram remembers one sound state: 0 not chosen, 1 muted, 2 with sound. Starting muted
// writes 1 while nothing is chosen; a tap on a reel still turns the sound on.
static const long long kSPKStickySoundStateUnset = 0;
static const long long kSPKStickySoundStateMuted = 1;
static const long long kSPKStickySoundStateReason = 5; // the value Instagram's own button uses

// At launch, Instagram brings back the last state, so this first one is replaced too.
static BOOL sSPKReelsDidOverrideLaunchSoundState = NO;

static void SPKReelsApplyStartMuted(id announcer) {
    if (![SPKUtils getBoolPref:@"reels_disable_auto_unmute"])
        return;
    SEL getter = @selector(stickySoundState);
    SEL setter = @selector(setStickySoundState:forReason:);
    if (![announcer respondsToSelector:getter] || ![announcer respondsToSelector:setter])
        return;

    long long state = ((long long (*)(id, SEL))objc_msgSend)(announcer, getter);
    BOOL launch = !sSPKReelsDidOverrideLaunchSoundState;
    sSPKReelsDidOverrideLaunchSoundState = YES;
    if (state == kSPKStickySoundStateMuted || (!launch && state != kSPKStickySoundStateUnset))
        return;
    ((void (*)(id, SEL, long long, long long))objc_msgSend)(announcer, setter, kSPKStickySoundStateMuted, kSPKStickySoundStateReason);
}

// Asks before the reels refresh, or prevents it. Every pull goes through the refresh control,
// so it is asked there, once.
static BOOL sSPKReelsRunningConfirmedRefresh = NO;
static __weak IGSundialFeedViewController *sSPKReelsTabTapController = nil;
static BOOL sSPKReelsRefreshPromptPending = NO;
static NSMutableArray<dispatch_block_t> *sSPKReelsDeferredRefreshCalls = nil;

static BOOL SPKReelsShouldGateRefresh(void) {
    return [SPKUtils getBoolPref:@"reels_prevent_doom_scroll"] || [SPKUtils getBoolPref:@"reels_confirm_refresh"];
}

static void SPKReelsFinishRefresh(IGSundialFeedViewController *controller, IGRefreshControl *control) {
    IGRefreshControl *refreshControl = control;
    if (!refreshControl && [controller respondsToSelector:@selector(refreshControl)])
        refreshControl = ((id (*)(id, SEL))objc_msgSend)(controller, @selector(refreshControl));
    if (!refreshControl)
        refreshControl = [SPKUtils getIvarForObj:controller name:"_refreshControl"];
    if ([refreshControl respondsToSelector:@selector(finishLoading)])
        [refreshControl finishLoading];
    if ([controller respondsToSelector:@selector(finishPullToRefreshLoading)])
        [controller finishPullToRefreshLoading];
}

static void SPKReelsRunConfirmedRefresh(dispatch_block_t orig) {
    sSPKReelsRunningConfirmedRefresh = YES;
    orig();
    NSArray<dispatch_block_t> *deferred = [sSPKReelsDeferredRefreshCalls copy];
    [sSPKReelsDeferredRefreshCalls removeAllObjects];
    for (dispatch_block_t call in deferred)
        call();
    sSPKReelsRunningConfirmedRefresh = NO;
}

// YES when the refresh waits for an answer, or is refused.
static BOOL SPKReelsDeferIfGated(dispatch_block_t orig) {
    if (sSPKReelsRunningConfirmedRefresh)
        return NO;
    if (sSPKReelsRefreshPromptPending) {
        if (!sSPKReelsDeferredRefreshCalls)
            sSPKReelsDeferredRefreshCalls = [NSMutableArray array];
        [sSPKReelsDeferredRefreshCalls addObject:[orig copy]];
        return YES;
    }
    return NO;
}

static void SPKReelsHandleRefresh(IGSundialFeedViewController *controller, IGRefreshControl *control, BOOL userInitiated, dispatch_block_t orig) {
    if (!userInitiated || SPKReelsDeferIfGated(orig) || sSPKReelsRunningConfirmedRefresh) {
        if (!userInitiated || sSPKReelsRunningConfirmedRefresh)
            orig();
        return;
    }

    if ([SPKUtils getBoolPref:@"reels_prevent_doom_scroll"]) {
        SPKReelsFinishRefresh(controller, control);
        return;
    }

    if (![SPKUtils getBoolPref:@"reels_confirm_refresh"]) {
        orig();
        return;
    }

    sSPKReelsRefreshPromptPending = YES;
    [SPKUtils
        showConfirmation:^(void) {
            sSPKReelsRefreshPromptPending = NO;
            SPKReelsRunConfirmedRefresh(orig);
        }
        cancelHandler:^(void) {
            sSPKReelsRefreshPromptPending = NO;
            [sSPKReelsDeferredRefreshCalls removeAllObjects];
            SPKReelsFinishRefresh(controller, control);
        }
        title:@"Refresh Reels"
        message:@"The feed reloads and your place in it is lost."];
}

static IMP sSPKOrigRefreshControlSendActions = NULL;

static void SPKReelsRefreshControlSendActions(UIControl *self, SEL _cmd, UIControlEvents events) {
    void (^orig)(void) = ^{
        ((void (*)(id, SEL, UIControlEvents))sSPKOrigRefreshControlSendActions)(self, _cmd, events);
    };
    id delegate = [self respondsToSelector:@selector(delegate)] ? ((id (*)(id, SEL))objc_msgSend)(self, @selector(delegate)) : nil;
    Class feedClass = objc_getClass("IGSundialFeedViewController");
    if (!(events & UIControlEventValueChanged) || !feedClass || ![delegate isKindOfClass:feedClass] || !SPKReelsShouldGateRefresh()) {
        orig();
        return;
    }
    SPKReelsHandleRefresh(delegate, (IGRefreshControl *)self, YES, orig);
}

// Only for Instagram's refresh control, not for every control of the app.
static void SPKReelsInstallRefreshControlGate(void) {
    Class cls = objc_getClass("IGRefreshControl");
    SEL sel = @selector(sendActionsForControlEvents:);
    Method method = cls ? class_getInstanceMethod(cls, sel) : NULL;
    if (!method)
        return;
    IMP inherited = method_getImplementation(method);
    if (class_addMethod(cls, sel, (IMP)SPKReelsRefreshControlSendActions, method_getTypeEncoding(method)))
        sSPKOrigRefreshControlSendActions = inherited;
    else
        sSPKOrigRefreshControlSendActions = method_setImplementation(method, (IMP)SPKReelsRefreshControlSendActions);
}

%group SPKReelsPlaybackHooks

%hook IGSundialPlaybackControlsTestConfiguration
- (id)initWithLauncherSet:(id)set
                     tapToPauseEnabled:(_Bool)tapPauseEnabled
      combineSingleTapPlaybackControls:(_Bool)controls
        isVideoPreviewThumbnailEnabled:(_Bool)previewThumbEnabled
                minScrubberDurationSec:(long long)minSec
         seekResumeScrubberCooldownSec:(double)seekSec
          tapResumeScrubberCooldownSec:(double)tapSec
    persistentScrubberMinVideoDuration:(long long)duration
        isScrubberForShortVideoEnabled:(_Bool)shortScrubberEnabled {
    _Bool userTapPauseEnabled = tapPauseEnabled;
    if ([[SPKUtils getStringPref:@"reels_tap_control"] isEqualToString:@"pause"])
        userTapPauseEnabled = true;
    else if ([[SPKUtils getStringPref:@"reels_tap_control"] isEqualToString:@"mute"])
        userTapPauseEnabled = false;

    return %orig(set, userTapPauseEnabled, controls, previewThumbEnabled, minSec, seekSec, tapSec, duration, shortScrubberEnabled);
}
%end

%hook IGSundialFeedViewController
- (void)refreshControl:(id)control didReleaseWithRefreshControlState:(long long)state {
    if (SPKReelsDeferIfGated(^{
            %orig(control, state);
        }))
        return;
    %orig(control, state);
}

- (void)triggerRefreshFromTabTap {
    if (![SPKUtils getBoolPref:@"reels_confirm_refresh"]) {
        %orig;
        return;
    }
    SPKReelsHandleRefresh(self, nil, YES, ^{
        %orig;
    });
}

// A second tap on the tab refreshes through here on iOS 26.
- (void)scrollToTopOnTappedTabBar {
    sSPKReelsTabTapController = self;
    %orig;
    sSPKReelsTabTapController = nil;
}
%end

// The volume buttons, the ringer switch and headphones still turn the sound on.
%hook IGAudioStatusAnnouncer
// Where Instagram brings back or resets the sound state.
- (void)_applicationDidBecomeActive {
    %orig;
    SPKReelsApplyStartMuted(self);
}
%end

%end

%group SPKReelsModernSoundHooks
%hook _TtC10IGAudioKit28IGModernAudioStatusAnnouncer
- (void)didBecomeActive {
    %orig;
    SPKReelsApplyStartMuted(self);
}

// Called when it is created, sometimes after the app is already open.
- (void)skipColdStartIfApplicationIsActive {
    %orig;
    if (UIApplication.sharedApplication.applicationState == UIApplicationStateActive)
        SPKReelsApplyStartMuted(self);
}
%end
%end

%group SPKReelsTabTapFetchHooks
%hook IGSundialUnconnectedFeedNetworkSource
- (BOOL)fetchDataWithAdditionalParameters:(id)parameters {
    IGSundialFeedViewController *controller = sSPKReelsTabTapController;
    if (!controller || sSPKReelsRunningConfirmedRefresh || ![SPKUtils getBoolPref:@"reels_confirm_refresh"])
        return %orig(parameters);

    // The answer comes later, so the refresh is said to be started, then ended if refused.
    SPKReelsHandleRefresh(controller, nil, YES, ^{
        %orig(parameters);
    });
    return YES;
}
%end
%end

extern "C" void SPKInstallReelsPlaybackHooksIfNeeded(void) {
    BOOL shouldInstall = ![[SPKUtils getStringPref:@"reels_tap_control"] isEqualToString:@"default"] ||
                         [SPKUtils getBoolPref:@"reels_prevent_doom_scroll"] ||
                         [SPKUtils getBoolPref:@"reels_confirm_refresh"] ||
                         [SPKUtils getBoolPref:@"reels_disable_auto_unmute"];
    if (!shouldInstall)
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKReelsPlaybackHooks);

        SPKReelsInstallRefreshControlGate();
        if (objc_getClass("IGSundialUnconnectedFeedNetworkSource")) {
            %init(SPKReelsTabTapFetchHooks);
        }
        if (objc_getClass("_TtC10IGAudioKit28IGModernAudioStatusAnnouncer")) {
            %init(SPKReelsModernSoundHooks);
        }

        // The first reel is often already playing when this is installed.
        if (UIApplication.sharedApplication.applicationState == UIApplicationStateActive)
            SPKReelsApplyStartMuted([SPKUtils soundStatusAnnouncer]);
    });
}
