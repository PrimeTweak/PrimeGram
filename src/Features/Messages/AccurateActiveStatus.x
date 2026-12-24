#import "AccurateActiveStatus.h"

#import "../../InstagramHeaders.h"
#import "../../Shared/Account/SPKAccountManager.h"
#import "../../Utils.h"

#import <objc/runtime.h>

static const double kSPKActiveStatusMinInterval = 10.0;
static const double kSPKActiveStatusMaxInterval = 300.0;

static NSHashTable<IGPresencePeriodicScheduler *> *sSPKActiveStatusSchedulers;
static char kSPKActiveStatusOriginalIntervalKey;
static char kSPKActiveStatusRunningKey;

static BOOL SPKAccurateActiveStatusEnabled(void) {
    return [SPKUtils getBoolPref:@"msgs_presence_accurate_status"];
}

// Never slower than Instagram, and never so fast that it drains the battery.
static unsigned long long SPKActiveStatusInterval(unsigned long long original) {
    if (!SPKAccurateActiveStatusEnabled())
        return original;
    double chosen = [SPKUtils getDoublePref:@"msgs_presence_refresh_interval"];
    return MIN(original, (unsigned long long)MAX(kSPKActiveStatusMinInterval, MIN(kSPKActiveStatusMaxInterval, chosen)));
}

// Instagram reads the interval when it starts its timer, so a running one starts again.
static void SPKActiveStatusApplyInterval(IGPresencePeriodicScheduler *scheduler) {
    NSNumber *original = objc_getAssociatedObject(scheduler, &kSPKActiveStatusOriginalIntervalKey);
    Ivar ivar = class_getInstanceVariable(object_getClass(scheduler), "_interval");
    if (!original || !ivar)
        return;
    unsigned long long *interval = (unsigned long long *)((uint8_t *)(__bridge void *)scheduler + ivar_getOffset(ivar));
    unsigned long long wanted = SPKActiveStatusInterval(original.unsignedLongLongValue);
    if (*interval == wanted)
        return;
    *interval = wanted;
    if ([objc_getAssociatedObject(scheduler, &kSPKActiveStatusRunningKey) boolValue]) {
        [scheduler stop];
        [scheduler start];
    }
}

void SPKRefreshAccurateActiveStatus(void) {
    for (IGPresencePeriodicScheduler *scheduler in sSPKActiveStatusSchedulers.allObjects)
        SPKActiveStatusApplyInterval(scheduler);
}

%group SPKAccurateActiveStatusHooks

// The timer that asks Instagram who is online.
%hook IGPresencePeriodicScheduler
- (id)initWithIntervalInSeconds:(unsigned long long)seconds block:(id)block {
    id scheduler = %orig(SPKActiveStatusInterval(seconds), block);
    if (scheduler) {
        objc_setAssociatedObject(scheduler, &kSPKActiveStatusOriginalIntervalKey, @(seconds), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [sSPKActiveStatusSchedulers addObject:scheduler];
    }
    return scheduler;
}

- (void)start {
    SPKActiveStatusApplyInterval(self);
    %orig;
    objc_setAssociatedObject(self, &kSPKActiveStatusRunningKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (void)stop {
    %orig;
    objc_setAssociatedObject(self, &kSPKActiveStatusRunningKey, @NO, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
%end

// How long the green dot stays after someone leaves.
%hook IGDirectGatingService
- (long long)activeNowGracePeriod {
    return SPKAccurateActiveStatusEnabled() ? 0 : %orig;
}
%end

%end

void SPKInstallAccurateActiveStatusHooksIfNeeded(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        sSPKActiveStatusSchedulers = [NSHashTable weakObjectsHashTable];
        %init(SPKAccurateActiveStatusHooks);
        // Each account can have its own settings.
        [NSNotificationCenter.defaultCenter addObserverForName:SPKAccountDidChangeNotification
                                                        object:nil
                                                         queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *note) {
                                                        SPKRefreshAccurateActiveStatus();
                                                    }];
    });
}
