#import <CommonCrypto/CommonDigest.h>
#import <objc/runtime.h>
#import <substrate.h>

#import "../../Shared/AutoSave/SPKAutoSave.h"
#import "../../Shared/Instants/SPKInstantsAutoSave.h"
#import "../../Shared/UI/SPKNotificationCenter.h"
#import "../../Utils.h"
#import "InstantsResolver.h"

// An Instant is saved when it comes on screen: the first one when the viewer opens, then after
// each tap. Nothing else changes the one on screen.

// The next Instant takes a moment to arrive and load, so it is looked for again for about three
// seconds, until it is found in full quality.
static const NSTimeInterval kSPKInstantsAutoSaveRetryDelay = 0.25;
static const NSUInteger kSPKInstantsAutoSaveMaxAttempts = 12;

// Changes with each new Instant and when the viewer closes, so an older search stops.
static NSUInteger sSPKInstantsAutoSaveGeneration = 0;

// The object that receives the taps of the viewer.
static NSString *const kSPKInstantsTapControllerClass =
    @"_TtC39IGQuickSnapImmersiveViewerSnapStackView61IGQuickSnapImmersiveViewerAnimatingSnapStackViewTapController";

typedef void (*SPKInstantsAutoSaveDidPressIMP)(id, SEL, id);
static SPKInstantsAutoSaveDidPressIMP orig_instantsAutoSaveDidPress = NULL;

typedef void (*SPKInstantsAutoSaveAppearIMP)(id, SEL, BOOL);
static SPKInstantsAutoSaveAppearIMP orig_instantsAutoSaveVCDidAppear = NULL;
static SPKInstantsAutoSaveAppearIMP orig_instantsAutoSaveVCDidDisappear = NULL;

static NSString *SPKInstantsAutoSaveSHA256OfData(NSData *data) {
    uint8_t digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString *output = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++)
        [output appendFormat:@"%02x", digest[i]];
    return output;
}

/// Tells one Instant from another: its number, else its address, else its content, since an
/// image saved from the screen gets a new name each time.
static NSString *SPKInstantsAutoSaveSnapKey(SPKInstantsResolvedSnap *snap) {
    if (snap.sourceMediaPK.length > 0)
        return snap.sourceMediaPK;

    NSURL *url = snap.sparkleMediaURL ?: snap.sparkleVideoURL ?: snap.sparklePhotoURL;
    if (!url)
        return nil;
    if (!url.isFileURL)
        return url.absoluteString;

    NSData *data = [NSData dataWithContentsOfURL:url options:NSDataReadingMappedIfSafe error:nil];
    return data.length > 0 ? SPKInstantsAutoSaveSHA256OfData(data) : nil;
}

// The Instant found last time. After a tap, another one is expected.
static NSString *sSPKInstantsAutoSaveLastKey = nil;

/// `previousKey` is the Instant that was on screen before a tap. Finding it again means that
/// the next one has not arrived yet.
static void SPKInstantsAutoSaveConsiderDisplayedSnap(UIView *viewInHierarchy, NSUInteger attempt, NSUInteger generation, NSString *previousKey) {
    if (generation != sSPKInstantsAutoSaveGeneration)
        return;
    if (![SPKUtils getBoolPref:@"instants_auto_save"])
        return;
    if (!viewInHierarchy.window)
        return;

    SPKInstantsResolvedSnap *snap = SPKInstantsResolveActiveSnapInView(viewInHierarchy);
    NSString *snapKey = SPKInstantsAutoSaveSnapKey(snap);
    BOOL resolved = (snap && snapKey.length > 0);
    BOOL stale = (resolved && previousKey.length > 0 && [snapKey isEqualToString:previousKey]);
    BOOL lastAttempt = (attempt + 1 >= kSPKInstantsAutoSaveMaxAttempts);
    // An Instant read from the screen is smaller than the original, so it is looked for again.
    // It is accepted only when time runs out.
    BOOL degraded = (resolved && snap.backingMedia == nil);

    if (resolved && !stale && (!degraded || lastAttempt)) {
        sSPKInstantsAutoSaveLastKey = snapKey;
        // Saved the same way as with the action button.
        SPKInstantsAutoSaveConsiderSnap(snap, snap.sourceUsername, snapKey);
        return;
    }

    if (lastAttempt) {
        return;
    }
    __weak UIView *weakView = viewInHierarchy;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kSPKInstantsAutoSaveRetryDelay * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
                       UIView *strongView = weakView;
                       if (strongView)
                           SPKInstantsAutoSaveConsiderDisplayedSnap(strongView, attempt + 1, generation, previousKey);
                   });
}

/// `expectsChange` is YES after a tap, and NO when the viewer has just opened.
static void SPKInstantsAutoSaveScheduleConsider(UIView *viewInHierarchy, BOOL expectsChange) {
    if (![SPKUtils getBoolPref:@"instants_auto_save"])
        return;
    sSPKInstantsAutoSaveGeneration++;
    NSUInteger generation = sSPKInstantsAutoSaveGeneration;
    NSString *previousKey = expectsChange ? sSPKInstantsAutoSaveLastKey : nil;
    __weak UIView *weakView = viewInHierarchy;
    // On the next turn, once Instagram has moved to the next Instant.
    dispatch_async(dispatch_get_main_queue(), ^{
        UIView *strongView = weakView;
        if (strongView)
            SPKInstantsAutoSaveConsiderDisplayedSnap(strongView, 0, generation, previousKey);
    });
}

// Looks at the current Instant again, after a change of the auto-save list. The same Instant is
// expected.
void SPKInstantsAutoSaveConsiderCurrentSnapInView(UIView *viewInHierarchy) {
    if (!viewInHierarchy)
        return;
    SPKInstantsAutoSaveScheduleConsider(viewInHierarchy, NO);
}

/// YES when the press was a hold. Read directly, since Instagram gives no other access to it.
static BOOL SPKInstantsAutoSaveDidTriggerLongPress(id tapController) {
    Ivar ivar = class_getInstanceVariable([tapController class], "didTriggerLongPress");
    if (!ivar)
        return NO;
    return *(BOOL *)((char *)(__bridge void *)tapController + ivar_getOffset(ivar));
}

static void replaced_instantsAutoSaveDidPress(id self, SEL _cmd, id recognizer) {
    if (orig_instantsAutoSaveDidPress)
        orig_instantsAutoSaveDidPress(self, _cmd, recognizer);

    // The same press can pause or go to the next Instant, which only happens when the finger
    // lifts.
    if ([recognizer isKindOfClass:UIGestureRecognizer.class] &&
        ((UIGestureRecognizer *)recognizer).state != UIGestureRecognizerStateEnded)
        return;

    // A hold only pauses.
    if (SPKInstantsAutoSaveDidTriggerLongPress(self))
        return;

    // The view that was pressed, or the one the object remembers.
    UIView *view = [recognizer isKindOfClass:UIGestureRecognizer.class] ? ((UIGestureRecognizer *)recognizer).view : nil;
    if (!view)
        view = [SPKUtils getIvarForObj:self name:"view"];
    if (![view isKindOfClass:UIView.class])
        return;

    SPKInstantsAutoSaveScheduleConsider(view, YES);
}

static void replaced_instantsAutoSaveVCDidAppear(id self, SEL _cmd, BOOL animated) {
    if (orig_instantsAutoSaveVCDidAppear)
        orig_instantsAutoSaveVCDidAppear(self, _cmd, animated);
    // The first Instant is on screen without any tap.
    sSPKInstantsAutoSaveLastKey = nil;
    if ([self isKindOfClass:UIViewController.class])
        SPKInstantsAutoSaveScheduleConsider(((UIViewController *)self).view, NO);
}

static void replaced_instantsAutoSaveVCDidDisappear(id self, SEL _cmd, BOOL animated) {
    if (orig_instantsAutoSaveVCDidDisappear)
        orig_instantsAutoSaveVCDidDisappear(self, _cmd, animated);
    // Stops the search. Downloads continue, so the summary can come later.
    sSPKInstantsAutoSaveGeneration++;
    sSPKInstantsAutoSaveLastKey = nil;
    SPKAutoSaveSessionDidEnd();
    SPKInstantsAutoSaveViewerSessionDidEnd();
}

// These classes can be ready later, so the installation is tried again.
static BOOL sSPKInstantsAutoSaveInstalled = NO;
static BOOL sSPKInstantsAutoSaveRetryScheduled = NO;

static void SPKInstantsAutoSaveHookInstanceMethod(const char *className, SEL selector, IMP replacement, IMP *original) {
    Class cls = objc_getClass(className);
    Method method = cls ? class_getInstanceMethod(cls, selector) : NULL;
    if (!cls || !method) {
        return;
    }
    MSHookMessageEx(cls, selector, replacement, original);
}

static void SPKInstallInstantsAutoSaveHooksAttempt(NSUInteger attempt) {
    if (sSPKInstantsAutoSaveInstalled)
        return;

    Class tapControllerClass = objc_getClass(kSPKInstantsTapControllerClass.UTF8String);
    if (!tapControllerClass) {
        if (attempt >= 60) {
            return;
        }
        if (!sSPKInstantsAutoSaveRetryScheduled) {
            sSPKInstantsAutoSaveRetryScheduled = YES;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                sSPKInstantsAutoSaveRetryScheduled = NO;
                SPKInstallInstantsAutoSaveHooksAttempt(attempt + 1);
            });
        }
        return;
    }

    SPKInstantsAutoSaveHookInstanceMethod(kSPKInstantsTapControllerClass.UTF8String,
                                          @selector(didPressWithGestureRecognizer:),
                                          (IMP)replaced_instantsAutoSaveDidPress,
                                          (IMP *)&orig_instantsAutoSaveDidPress);
    SPKInstantsAutoSaveHookInstanceMethod("_TtC26IGQuickSnapConsumptionCore36IGQuickSnapConsumptionViewController",
                                          @selector(viewDidAppear:),
                                          (IMP)replaced_instantsAutoSaveVCDidAppear,
                                          (IMP *)&orig_instantsAutoSaveVCDidAppear);
    SPKInstantsAutoSaveHookInstanceMethod("_TtC26IGQuickSnapConsumptionCore36IGQuickSnapConsumptionViewController",
                                          @selector(viewDidDisappear:),
                                          (IMP)replaced_instantsAutoSaveVCDidDisappear,
                                          (IMP *)&orig_instantsAutoSaveVCDidDisappear);
    SPKAutoSaveRegisterNotificationIdentifier(kSPKNotificationInstantsAutoSave);
    SPKAutoSaveStartWatching();
    sSPKInstantsAutoSaveInstalled = YES;
}

// Always installed, since the option is read each time.
extern "C" void SPKInstallInstantsAutoSaveHooksIfEnabled(void) {
    SPKInstallInstantsAutoSaveHooksAttempt(0);
}
