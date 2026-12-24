#import "SPKHookBisect.h"

#if SPK_DEV

#import "../Utils.h"

// One switch per installer, shared by every account and readable before an account is known.
static NSString *const kSPKHookBisectKeyPrefix = @"tools_bisect_skip_";

static NSString *const kSPKHookBisectUngroupedSurface = @"Launch";

// Without these two, the settings could no longer be opened.
static NSSet<NSString *> *SPKHookBisectEssentialInstallers(void) {
    static NSSet<NSString *> *essential;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        essential = [NSSet setWithArray:@[
            @"SPKInstallNavigationHooksIfNeeded",
            @"SPKInstallSettingsShortcutsHooksIfNeeded",
        ]];
    });
    return essential;
}

BOOL SPKHookBisectInstallerIsEssential(NSString *installerName) {
    return [SPKHookBisectEssentialInstallers() containsObject:installerName ?: @""];
}

NSString *SPKHookBisectSkipKey(NSString *installerName) {
    return [kSPKHookBisectKeyPrefix stringByAppendingString:installerName ?: @""];
}

// MARK: - Session registry

// Installer names in the order they were first reached, with their screen. Written on the main
// thread only.
static NSMutableArray<NSString *> *SPKHookBisectOrder(void) {
    static NSMutableArray<NSString *> *order;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        order = [NSMutableArray array];
    });
    return order;
}

static NSMutableDictionary<NSString *, NSString *> *SPKHookBisectSurfaceForInstaller(void) {
    static NSMutableDictionary<NSString *, NSString *> *surfaces;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        surfaces = [NSMutableDictionary dictionary];
    });
    return surfaces;
}

static NSString *spkHookBisectCurrentSurface = nil;

void SPKHookBisectSetCurrentSurface(NSString *surface) {
    spkHookBisectCurrentSurface = surface.length > 0 ? [surface copy] : nil;
}

BOOL SPKHookBisectInstallerIsSkipped(NSString *installerName) {
    if (installerName.length == 0 || SPKHookBisectInstallerIsEssential(installerName))
        return NO;
    return [SPKUtils getBoolPref:SPKHookBisectSkipKey(installerName)];
}

void SPKHookBisectSetInstaller(NSString *installerName, BOOL skipped) {
    if (installerName.length == 0 || SPKHookBisectInstallerIsEssential(installerName))
        return;
    SPKPreferenceSetObject(@(skipped), SPKHookBisectSkipKey(installerName));
}

BOOL SPKHookBisectShouldSkipInstaller(const char *installerName) {
    if (installerName == NULL)
        return NO;
    NSString *name = @(installerName);

    NSMutableDictionary<NSString *, NSString *> *surfaces = SPKHookBisectSurfaceForInstaller();
    if (!surfaces[name]) {
        surfaces[name] = spkHookBisectCurrentSurface ?: kSPKHookBisectUngroupedSurface;
        [SPKHookBisectOrder() addObject:name];
    }

    if (!SPKHookBisectInstallerIsSkipped(name))
        return NO;

    return YES;
}

NSArray<NSDictionary *> *SPKHookBisectRegisteredGroups(void) {
    NSMutableArray<NSDictionary *> *groups = [NSMutableArray array];
    NSMutableDictionary<NSString *, NSMutableArray<NSString *> *> *bySurface = [NSMutableDictionary dictionary];
    NSDictionary<NSString *, NSString *> *surfaces = SPKHookBisectSurfaceForInstaller();

    for (NSString *name in SPKHookBisectOrder()) {
        NSString *surface = surfaces[name] ?: kSPKHookBisectUngroupedSurface;
        NSMutableArray<NSString *> *bucket = bySurface[surface];
        if (!bucket) {
            bucket = [NSMutableArray array];
            bySurface[surface] = bucket;
            // Groups follow the install order.
            [groups addObject:@{@"surface" : surface, @"installers" : bucket}];
        }
        [bucket addObject:name];
    }
    return groups;
}

// MARK: - Bulk operations

static NSArray<NSString *> *SPKHookBisectCandidates(void) {
    NSMutableArray<NSString *> *candidates = [NSMutableArray array];
    for (NSString *name in SPKHookBisectOrder()) {
        if (!SPKHookBisectInstallerIsEssential(name))
            [candidates addObject:name];
    }
    return candidates;
}

NSUInteger SPKHookBisectSkippedCount(void) {
    NSUInteger count = 0;
    for (NSString *name in SPKHookBisectCandidates()) {
        if (SPKHookBisectInstallerIsSkipped(name))
            count++;
    }
    return count;
}

NSUInteger SPKHookBisectRegisteredInstallerCount(void) {
    return SPKHookBisectCandidates().count;
}

void SPKHookBisectSetAll(BOOL skipped) {
    for (NSString *name in SPKHookBisectCandidates()) {
        SPKHookBisectSetInstaller(name, skipped);
    }
}

NSUInteger SPKHookBisectSkipHalfOfRemaining(void) {
    NSMutableArray<NSString *> *remaining = [NSMutableArray array];
    for (NSString *name in SPKHookBisectCandidates()) {
        if (!SPKHookBisectInstallerIsSkipped(name))
            [remaining addObject:name];
    }
    if (remaining.count < 2)
        return 0;

    NSUInteger half = remaining.count / 2;
    for (NSUInteger i = 0; i < half; i++) {
        SPKHookBisectSetInstaller(remaining[i], YES);
    }
    return half;
}

// MARK: - Display

NSString *SPKHookBisectDisplayName(NSString *installerName) {
    NSString *name = installerName ?: @"";
    if ([name hasPrefix:@"SPKInstall"])
        name = [name substringFromIndex:@"SPKInstall".length];
    for (NSString *suffix in @[ @"HooksIfEnabled", @"HooksIfNeeded", @"HooksNow", @"Hooks", @"HookIfNeeded", @"Hook" ]) {
        if ([name hasSuffix:suffix]) {
            name = [name substringToIndex:name.length - suffix.length];
            break;
        }
    }
    return name.length > 0 ? name : (installerName ?: @"");
}

#endif // SPK_DEV
