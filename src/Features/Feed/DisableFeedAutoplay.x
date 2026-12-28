#import "../../Utils.h"
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <substrate.h>

// Keeps feed videos from starting by themselves. Installed at launch, because Instagram makes
// this choice once, when it creates the feed.


// Also keeps a video started by hand playing while the feed settles into place.
static id (*orig_feedAutoplayInit2)(id, SEL, BOOL, BOOL);
static id spk_feedAutoplayInit2(id self, SEL _cmd, BOOL shouldDisable, BOOL shouldClearStale) {
    if ([SPKUtils getBoolPref:@"feed_disable_autoplay"]) {
        shouldDisable = YES;
        shouldClearStale = NO;
    }
    return orig_feedAutoplayInit2(self, _cmd, shouldDisable, shouldClearStale);
}

static id (*orig_feedAutoplayInit3)(id, SEL, BOOL, BOOL, BOOL);
static id spk_feedAutoplayInit3(id self, SEL _cmd, BOOL shouldDisable, BOOL shouldClearStale, BOOL bypassForVoiceover) {
    if ([SPKUtils getBoolPref:@"feed_disable_autoplay"]) {
        shouldDisable = YES;
        shouldClearStale = NO;
    }
    return orig_feedAutoplayInit3(self, _cmd, shouldDisable, shouldClearStale, bypassForVoiceover);
}

static id (*orig_feedAutoplayInit6)(id, SEL, BOOL, BOOL, BOOL, BOOL, id, id);
static id spk_feedAutoplayInit6(id self, SEL _cmd, BOOL shouldDisable, BOOL shouldClearStale, BOOL bypassForVoiceover, BOOL overrideThresholds, id config, id blocksPlayback) {
    if ([SPKUtils getBoolPref:@"feed_disable_autoplay"]) {
        shouldDisable = YES;
        shouldClearStale = NO;
    }
    return orig_feedAutoplayInit6(self, _cmd, shouldDisable, shouldClearStale, bypassForVoiceover, overrideThresholds, config, blocksPlayback);
}

// In a carousel, Instagram ignores the tap that should start a video, so it is started here.
static void (*orig_feedVideoCellSingleTap)(id, SEL, id, id);
static void spk_feedVideoCellSingleTap(id self, SEL _cmd, id overlay, id recognizer) {
    if (orig_feedVideoCellSingleTap)
        orig_feedVideoCellSingleTap(self, _cmd, overlay, recognizer);
    if (![SPKUtils getBoolPref:@"feed_disable_autoplay"])
        return;
    UIView *superview = [(UIView *)self superview];
    if (!superview || !strstr(class_getName([superview class]), "Carousel"))
        return;
    SEL retrySelector = NSSelectorFromString(@"retryStartPlayback");
    if ([self respondsToSelector:retrySelector]) {
        ((void (*)(id, SEL))objc_msgSend)(self, retrySelector);
    }
}

static void SPKHookFeedPlaybackStrategy(void) {
    static BOOL hooked = NO;
    if (hooked)
        return;
    // Not always ready this early; the calls below try again.
    Class cls = objc_getClass("IGFeedPlayback.IGFeedPlaybackStrategy");
    if (!cls)
        cls = objc_getClass("_TtC14IGFeedPlayback22IGFeedPlaybackStrategy");
    if (!cls)
        return;
    hooked = YES;

    SEL s2 = @selector(initWithShouldDisableAutoplay:shouldClearStaleReservation:);
    if (class_getInstanceMethod(cls, s2)) {
        MSHookMessageEx(cls, s2, (IMP)spk_feedAutoplayInit2, (IMP *)&orig_feedAutoplayInit2);
    }
    SEL s3 = @selector(initWithShouldDisableAutoplay:shouldClearStaleReservation:shouldBypassDisabledAutoplayForVoiceover:);
    if (class_getInstanceMethod(cls, s3)) {
        MSHookMessageEx(cls, s3, (IMP)spk_feedAutoplayInit3, (IMP *)&orig_feedAutoplayInit3);
    }
    SEL s6 = @selector(initWithShouldDisableAutoplay:shouldClearStaleReservation:shouldBypassDisabledAutoplayForVoiceover:shouldOverrideDefaultThresholds:mobileConfig:blocksAutomaticPlayback:);
    if (class_getInstanceMethod(cls, s6)) {
        MSHookMessageEx(cls, s6, (IMP)spk_feedAutoplayInit6, (IMP *)&orig_feedAutoplayInit6);
    }
}

static void SPKHookFeedVideoCell(void) {
    static BOOL hooked = NO;
    if (hooked)
        return;
    Class cls = SPKResolveIGClass(@"IGModernFeedVideoCell.IGModernFeedVideoCell");
    if (!cls)
        return;
    SEL selector = @selector(videoPlayerOverlayControllerDidSingleTap:gestureRecognizer:);
    if (class_getInstanceMethod(cls, selector)) {
        MSHookMessageEx(cls, selector, (IMP)spk_feedVideoCellSingleTap, (IMP *)&orig_feedVideoCellSingleTap);
        hooked = YES;
    }
}

// Before Instagram creates anything.
%ctor {
    SPKHookFeedPlaybackStrategy();
    SPKHookFeedVideoCell();
    // Tries again right after launch.
    dispatch_async(dispatch_get_main_queue(), ^{
        SPKHookFeedPlaybackStrategy();
        SPKHookFeedVideoCell();
    });
}

// A last try, once the feed is about to show.
void SPKInstallDisableFeedAutoplayHooksIfEnabled(void) {
    SPKHookFeedPlaybackStrategy();
    SPKHookFeedVideoCell();
}
