#import "../../InstagramHeaders.h"
#import "../../Utils.h"
#import "ReelsAutoScrollDefault.h"
#import <objc/message.h>
#import <objc/runtime.h>

// Stops a reel on its last image. Only for a video started by a reel; it starts again from the
// beginning on its next play.

static NSString *const kSPKReelsStopLoopingPrefKey = @"reels_stop_looping";

static const void *kSPKReelsStopLoopingPlayerAssocKey = &kSPKReelsStopLoopingPlayerAssocKey;
static const void *kSPKReelsStopLoopingEndedAssocKey = &kSPKReelsStopLoopingEndedAssocKey;
static const void *kSPKReelsStopLoopingAppliedAssocKey = &kSPKReelsStopLoopingAppliedAssocKey;

// Main thread only.
static NSInteger sSPKReelsStopLoopingCellPlayDepth = 0;
static __weak UIView *sSPKReelsStopLoopingPlayingCell = nil;
static BOOL sSPKReelsStopLoopingSyntheticTap = NO;
static BOOL sSPKReelsStopLoopingInRealTap = NO;
static BOOL sSPKReelsStopLoopingTapToggledPlayback = NO;
// -1 unknown, 0 a tap mutes, 1 a tap pauses.
static NSInteger sSPKReelsStopLoopingObservedTapPauses = -1;

@interface SPKReelsStopLoopingWeakPlayer : NSObject
@property (nonatomic, weak) id player;
@end

@implementation SPKReelsStopLoopingWeakPlayer
@end

// Auto scroll needs the reel to go on, so it wins.
static BOOL SPKReelsStopLoopingEnabled(void) {
    if ([SPKReelsAutoScrollEffectiveMode() isEqualToString:@"on"])
        return NO;
    return [SPKUtils getBoolPref:kSPKReelsStopLoopingPrefKey];
}

static id SPKReelsStopLoopingPlayerForCell(UIView *cell) {
    SPKReelsStopLoopingWeakPlayer *box = objc_getAssociatedObject(cell, kSPKReelsStopLoopingPlayerAssocKey);
    return box.player;
}

static BOOL SPKReelsStopLoopingCellEnded(UIView *cell) {
    return [objc_getAssociatedObject(cell, kSPKReelsStopLoopingEndedAssocKey) boolValue];
}

static void SPKReelsStopLoopingSetCellEnded(UIView *cell, BOOL ended) {
    objc_setAssociatedObject(cell, kSPKReelsStopLoopingEndedAssocKey, ended ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void SPKReelsStopLoopingApplyToPlayer(id player) {
    SEL overrideSetter = NSSelectorFromString(@"setIsLoopingOverride:");
    if (![player respondsToSelector:overrideSetter])
        return;
    ((void (*)(id, SEL, id))objc_msgSend)(player, overrideSetter, @NO);
    objc_setAssociatedObject(player, kSPKReelsStopLoopingAppliedAssocKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void SPKReelsStopLoopingRestorePlayer(id player) {
    SEL overrideSetter = NSSelectorFromString(@"setIsLoopingOverride:");
    if ([player respondsToSelector:overrideSetter])
        ((void (*)(id, SEL, id))objc_msgSend)(player, overrideSetter, nil);
    objc_setAssociatedObject(player, kSPKReelsStopLoopingAppliedAssocKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void SPKReelsStopLoopingWillPlayPlayer(id player) {
    if (!player)
        return;
    BOOL applied = [objc_getAssociatedObject(player, kSPKReelsStopLoopingAppliedAssocKey) boolValue];
    if (!SPKReelsStopLoopingEnabled()) {
        if (applied)
            SPKReelsStopLoopingRestorePlayer(player);
        return;
    }
    UIView *cell = sSPKReelsStopLoopingPlayingCell;
    if (sSPKReelsStopLoopingCellPlayDepth <= 0 || !cell)
        return;

    SPKReelsStopLoopingApplyToPlayer(player);
    SPKReelsStopLoopingWeakPlayer *box = [SPKReelsStopLoopingWeakPlayer new];
    box.player = player;
    objc_setAssociatedObject(cell, kSPKReelsStopLoopingPlayerAssocKey, box, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// A tap that mutes must not be repeated.
static BOOL SPKReelsStopLoopingTapPauses(UIView *cell) {
    NSString *tapControl = [SPKUtils getStringPref:@"reels_tap_control"];
    if ([tapControl isEqualToString:@"pause"])
        return YES;
    if ([tapControl isEqualToString:@"mute"])
        return NO;

    id sectionController = [cell respondsToSelector:@selector(delegate)] ? ((id (*)(id, SEL))objc_msgSend)(cell, @selector(delegate)) : nil;
    id configuration = nil;
    if (sectionController) {
        configuration = [SPKUtils getIvarForObj:sectionController name:"playbackControlsTestConfiguration"]
                            ?: [SPKUtils getIvarForObj:sectionController name:"_playbackControlsTestConfiguration"];
    }
    SEL tapToPause = NSSelectorFromString(@"tapToPauseEnabled");
    if ([configuration respondsToSelector:tapToPause])
        return ((BOOL (*)(id, SEL))objc_msgSend)(configuration, tapToPause);
    return sSPKReelsStopLoopingObservedTapPauses == 1;
}

// Taps the reel once, so Instagram shows its paused look.
static void SPKReelsStopLoopingShowPausedState(UIView *cell) {
    if (!cell.window || !SPKReelsStopLoopingCellEnded(cell) || !SPKReelsStopLoopingTapPauses(cell))
        return;
    SEL singleTap = @selector(gestureController:didObserveSingleTap:);
    if (![cell respondsToSelector:singleTap])
        return;
    // Created with the first tap or play.
    id gestureController = [SPKUtils getIvarForObj:cell name:"$__lazy_storage_$_gestureController"];
    if (![gestureController isKindOfClass:[NSObject class]])
        return;
    id tap = [SPKUtils getIvarForObj:gestureController name:"singleTapRecognizer"];
    if (![tap isKindOfClass:[UIGestureRecognizer class]])
        return;

    sSPKReelsStopLoopingSyntheticTap = YES;
    ((void (*)(id, SEL, id, id))objc_msgSend)(cell, singleTap, gestureController, tap);
    sSPKReelsStopLoopingSyntheticTap = NO;
}

%group SPKReelsStopLoopingCellHooks

%hook IGSundialViewerVideoCell
- (void)playWithReason:(long long)reason {
    if (sSPKReelsStopLoopingInRealTap)
        sSPKReelsStopLoopingTapToggledPlayback = YES;

    UIView *cell = (UIView *)self;
    if (SPKReelsStopLoopingCellEnded(cell)) {
        SPKReelsStopLoopingSetCellEnded(cell, NO);
        id player = SPKReelsStopLoopingPlayerForCell(cell);
        if (SPKReelsStopLoopingEnabled() && [player respondsToSelector:@selector(seekToTime:preciseTime:)])
            [(IGStatefulVideoPlayer *)player seekToTime:0 preciseTime:YES];
    }

    sSPKReelsStopLoopingCellPlayDepth++;
    sSPKReelsStopLoopingPlayingCell = cell;
    %orig(reason);
    sSPKReelsStopLoopingCellPlayDepth--;
}

- (void)pauseWithReason:(long long)reason {
    if (sSPKReelsStopLoopingInRealTap)
        sSPKReelsStopLoopingTapToggledPlayback = YES;
    %orig(reason);
}

- (void)gestureController:(id)controller didObserveSingleTap:(id)tap {
    if (sSPKReelsStopLoopingSyntheticTap) {
        %orig(controller, tap);
        return;
    }
    // Remembers what a tap does, when Instagram does not say it.
    sSPKReelsStopLoopingInRealTap = YES;
    sSPKReelsStopLoopingTapToggledPlayback = NO;
    %orig(controller, tap);
    sSPKReelsStopLoopingInRealTap = NO;
    sSPKReelsStopLoopingObservedTapPauses = sSPKReelsStopLoopingTapToggledPlayback ? 1 : 0;
}

- (void)videoViewDidPlayThroughToCompletion:(id)videoView {
    %orig(videoView);
    UIView *cell = (UIView *)self;
    id player = SPKReelsStopLoopingPlayerForCell(cell);
    if (!player || ![objc_getAssociatedObject(player, kSPKReelsStopLoopingAppliedAssocKey) boolValue] || !SPKReelsStopLoopingEnabled())
        return;

    SPKReelsStopLoopingSetCellEnded(cell, YES);
    __weak UIView *weakCell = cell;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIView *strongCell = weakCell;
        if (strongCell)
            SPKReelsStopLoopingShowPausedState(strongCell);
    });
}
%end

%end

%group SPKReelsStopLoopingSwiftPlayerHooks

%hook _TtC21IGVideoPlayerKitSwift13IGVideoPlayer
- (void)playWithReason:(long long)reason callsiteContext:(id)context {
    SPKReelsStopLoopingWillPlayPlayer(self);
    %orig(reason, context);
}
%end

%end

extern "C" void SPKInstallReelsStopLoopingHooksIfNeeded(void) {
    // Always installed, since the option is read each time.
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        if (!NSClassFromString(@"IGSundialViewerVideoCell"))
            return;
        %init(SPKReelsStopLoopingCellHooks);
        if (objc_getClass("_TtC21IGVideoPlayerKitSwift13IGVideoPlayer"))
            %init(SPKReelsStopLoopingSwiftPlayerHooks);
    });
}
