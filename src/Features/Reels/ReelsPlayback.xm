#import "../../Utils.h"
#import <objc/message.h>

// Instagram keeps one sticky sound state for the app: 0 unset, 1 muted, 2 unmuted.
// While it is unset, reels pick sound on or off by themselves, so starting muted
// writes 1 whenever it is unset; a tap on a reel still writes 2 as usual.
static const long long kSPKStickySoundStateUnset = 0;
static const long long kSPKStickySoundStateMuted = 1;
static const long long kSPKStickySoundStateReason = 5; // what Instagram's own mute toggle passes

// The first activation after launch restores the previous session's state, so that
// one is overridden even when set; later ones only fill an unset state.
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

// Reels refresh gate (Prevent Doom Scrolling, Confirm Reels Refresh). The one call every
// build shares for a pull is the control sending ValueChanged as it starts loading, so it
// is the gate; calls arriving while the prompt is up wait for the answer (one question).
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

// Returns YES when the call was consumed: it runs later, or never.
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
        title:@"Confirm Reels refresh"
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

// UIControl owns -sendActionsForControlEvents:, so the override is added to
// IGRefreshControl alone rather than swizzling every control in the app.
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
// Up to 449 the pull lands here after the control's action, so this only waits
// for or follows the gate; called alone it still gates.
- (void)_refreshReelsWithParamsForNetworkRequest:(NSInteger)arg1 userDidPullToRefresh:(BOOL)arg2 {
    SPKReelsHandleRefresh(self, nil, arg2, ^{
        %orig(arg1, arg2);
    });
}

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

// From IG 450 on iOS 26+ a re-tap refreshes through here rather than
// -triggerRefreshFromTabTap, so the fetch it starts is what gets confirmed.
- (void)scrollToTopOnTappedTabBar {
    sSPKReelsTabTapController = self;
    %orig;
    sSPKReelsTabTapController = nil;
}
%end

// Volume presses, the ringer switch and unplugging headphones write the sticky
// state themselves and are left alone, so starting muted never locks sound off.
%hook IGAudioStatusAnnouncer
// Where Instagram restores the last session's sound state or resets it.
- (void)_applicationDidBecomeActive {
    %orig;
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

    // The answer comes later, so report the fetch as started; cancel unwinds
    // the loading state the same way a cancelled pull does.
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

        // Surface hooks install after launch, usually past the first activation.
        if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive)
            return;
        Class announcerClass = NSClassFromString(@"IGAudioStatusAnnouncer");
        SEL shared = NSSelectorFromString(@"sharedInstance");
        if ([announcerClass respondsToSelector:shared])
            SPKReelsApplyStartMuted(((id (*)(id, SEL))objc_msgSend)(announcerClass, shared));
    });
}
