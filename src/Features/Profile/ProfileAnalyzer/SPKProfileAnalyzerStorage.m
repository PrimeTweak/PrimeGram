#import "SPKProfileAnalyzerStorage.h"
#import "../../../Shared/SPKStoragePaths.h"

NSNotificationName const SPKProfileAnalyzerDataDidChangeNotification = @"SPKProfileAnalyzerDataDidChangeNotification";

@implementation SPKProfileAnalyzerStorage

// One at a time, or a removed visit could come back.
static dispatch_queue_t spkVisitQueue(void) {
    static dispatch_queue_t q;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        q = dispatch_queue_create("com.sparkle.profileanalyzer.visits", DISPATCH_QUEUE_SERIAL);
    });
    return q;
}

// One at a time.
static dispatch_queue_t spkChangeLogQueue(void) {
    static dispatch_queue_t q;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        q = dispatch_queue_create("com.sparkle.profileanalyzer.changelog", DISPATCH_QUEUE_SERIAL);
    });
    return q;
}

// A limit, for very active accounts.
static const NSUInteger kSPKPAChangeLogCap = 3000;

// Removes empty values, which cannot be saved.
static id spkStripNull(id obj) {
    if ([obj isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *out = [NSMutableDictionary dictionaryWithCapacity:[obj count]];
        for (id k in obj) {
            id v = obj[k];
            if (v && ![v isKindOfClass:[NSNull class]])
                out[k] = spkStripNull(v);
        }
        return out;
    }
    if ([obj isKindOfClass:[NSArray class]]) {
        NSMutableArray *out = [NSMutableArray arrayWithCapacity:[obj count]];
        for (id v in obj)
            if (v && ![v isKindOfClass:[NSNull class]])
                [out addObject:spkStripNull(v)];
        return out;
    }
    return obj;
}

static void spkPostDataChanged(NSString *userPK) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:SPKProfileAnalyzerDataDidChangeNotification
                                                            object:nil
                                                          userInfo:userPK.length ? @{@"user_pk" : userPK} : @{}];
    });
}

static NSString *spkSafePK(NSString *userPK) {
    if (!userPK.length)
        return @"anon";
    return [userPK stringByReplacingOccurrencesOfString:@"/" withString:@"_"];
}

static NSString *spkStorageDir(void) {
    NSString *dir = [SPKStoragePaths profileAnalyzerDirectory];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

static NSString *spkPath(NSString *userPK, NSString *slot) {
    return [spkStorageDir() stringByAppendingPathComponent:
                                [NSString stringWithFormat:@"%@.%@.json", spkSafePK(userPK), slot]];
}

static NSDictionary *spkReadJSON(NSString *path) {
    NSData *data = [NSData dataWithContentsOfFile:path];
    if (!data.length)
        return nil;
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    return [obj isKindOfClass:[NSDictionary class]] ? obj : nil;
}

static BOOL spkWriteJSON(NSString *path, NSDictionary *dict) {
    NSError *err = nil;
    id sanitized = spkStripNull(dict ?: @{});
    NSData *data = [NSJSONSerialization dataWithJSONObject:sanitized options:0 error:&err];
    if (!data)
        return NO;
    return [data writeToFile:path atomically:YES];
}

#pragma mark - Snapshots

+ (SPKProfileAnalyzerSnapshot *)currentSnapshotForUserPK:(NSString *)userPK {
    return [SPKProfileAnalyzerSnapshot snapshotFromJSONDict:spkReadJSON(spkPath(userPK, @"current"))];
}

+ (SPKProfileAnalyzerSnapshot *)previousSnapshotForUserPK:(NSString *)userPK {
    return [SPKProfileAnalyzerSnapshot snapshotFromJSONDict:spkReadJSON(spkPath(userPK, @"previous"))];
}

+ (BOOL)saveSnapshot:(SPKProfileAnalyzerSnapshot *)snapshot forUserPK:(NSString *)userPK {
    if (!snapshot)
        return NO;
    NSString *cur = spkPath(userPK, @"current");
    NSString *prev = spkPath(userPK, @"previous");
    NSFileManager *fm = [NSFileManager defaultManager];
    // Compared with the previous scan before it is replaced. The changes are added to the list.
    SPKProfileAnalyzerSnapshot *outgoing = [self currentSnapshotForUserPK:userPK];
    if ([fm fileExistsAtPath:cur]) {
        [fm removeItemAtPath:prev error:nil];
        [fm moveItemAtPath:cur toPath:prev error:nil];
    }
    BOOL ok = spkWriteJSON(cur, [snapshot toJSONDict]);
    if (ok) {
        if (outgoing) {
            SPKProfileAnalyzerReport *rep = [SPKProfileAnalyzerReport reportFromCurrent:snapshot previous:outgoing];
            [self appendChangeEvents:[SPKProfileAnalyzerChangeEvent eventsFromReport:rep date:snapshot.scanDate]
                           forUserPK:userPK];
        }
        spkPostDataChanged(userPK);
    }
    return ok;
}

+ (void)resetAll {
    [[NSFileManager defaultManager] removeItemAtPath:spkStorageDir() error:nil];
    spkPostDataChanged(nil);
}

#pragma mark - Change log

+ (NSArray<SPKProfileAnalyzerChangeEvent *> *)changeEventsForUserPK:(NSString *)userPK {
    __block NSArray *result = @[];
    dispatch_sync(spkChangeLogQueue(), ^{
        NSArray *list = spkReadJSON(spkPath(userPK, @"changelog"))[@"events"];
        if (![list isKindOfClass:[NSArray class]])
            return;
        NSMutableArray *out = [NSMutableArray arrayWithCapacity:list.count];
        for (NSDictionary *d in list) {
            SPKProfileAnalyzerChangeEvent *e = [SPKProfileAnalyzerChangeEvent eventFromJSONDict:d];
            if (e)
                [out addObject:e];
        }
        result = out; // latest first
    });
    return result;
}

+ (void)appendChangeEvents:(NSArray<SPKProfileAnalyzerChangeEvent *> *)events forUserPK:(NSString *)userPK {
    if (!events.count)
        return;
    dispatch_sync(spkChangeLogQueue(), ^{
        NSArray *existing = spkReadJSON(spkPath(userPK, @"changelog"))[@"events"];
        NSMutableArray *list = [NSMutableArray array];
        NSMutableSet *ids = [NSMutableSet set];
        // The new ones first, without duplicates.
        for (SPKProfileAnalyzerChangeEvent *e in events) {
            if ([ids containsObject:e.eventID])
                continue;
            [ids addObject:e.eventID];
            [list addObject:[e toJSONDict]];
        }
        if ([existing isKindOfClass:[NSArray class]]) {
            for (NSDictionary *d in existing) {
                SPKProfileAnalyzerChangeEvent *e = [SPKProfileAnalyzerChangeEvent eventFromJSONDict:d];
                if (!e || [ids containsObject:e.eventID])
                    continue;
                [ids addObject:e.eventID];
                [list addObject:d];
            }
        }
        if (list.count > kSPKPAChangeLogCap) {
            [list removeObjectsInRange:NSMakeRange(kSPKPAChangeLogCap, list.count - kSPKPAChangeLogCap)];
        }
        spkWriteJSON(spkPath(userPK, @"changelog"), @{@"events" : list});
    });
    spkPostDataChanged(userPK);
}

+ (void)markChangeEventsSeenForType:(SPKPAChangeType)type forUserPK:(NSString *)userPK {
    __block BOOL changed = NO;
    dispatch_sync(spkChangeLogQueue(), ^{
        NSArray *existing = spkReadJSON(spkPath(userPK, @"changelog"))[@"events"];
        if (![existing isKindOfClass:[NSArray class]])
            return;
        NSMutableArray *list = [NSMutableArray arrayWithCapacity:existing.count];
        for (NSDictionary *d in existing) {
            if ([d isKindOfClass:[NSDictionary class]] &&
                [d[@"type"] integerValue] == type && ![d[@"seen"] boolValue]) {
                NSMutableDictionary *m = [d mutableCopy];
                m[@"seen"] = @YES;
                [list addObject:m];
                changed = YES;
            } else {
                [list addObject:d];
            }
        }
        if (changed)
            spkWriteJSON(spkPath(userPK, @"changelog"), @{@"events" : list});
    });
    if (changed)
        spkPostDataChanged(userPK);
}

+ (void)removeChangeEventsWithIDs:(NSArray<NSString *> *)eventIDs forUserPK:(NSString *)userPK {
    if (!eventIDs.count)
        return;
    NSSet *doomed = [NSSet setWithArray:eventIDs];
    __block BOOL changed = NO;
    dispatch_sync(spkChangeLogQueue(), ^{
        NSArray *existing = spkReadJSON(spkPath(userPK, @"changelog"))[@"events"];
        if (![existing isKindOfClass:[NSArray class]])
            return;
        NSMutableArray *list = [NSMutableArray arrayWithCapacity:existing.count];
        for (NSDictionary *d in existing) {
            // The name of a change is built from its content.
            SPKProfileAnalyzerChangeEvent *e = [SPKProfileAnalyzerChangeEvent eventFromJSONDict:d];
            if (e && [doomed containsObject:e.eventID]) {
                changed = YES;
                continue;
            }
            [list addObject:d];
        }
        if (changed)
            spkWriteJSON(spkPath(userPK, @"changelog"), @{@"events" : list});
    });
    if (changed)
        spkPostDataChanged(userPK);
}

#pragma mark - Header cache

+ (NSDictionary *)headerInfoForUserPK:(NSString *)userPK {
    return spkReadJSON(spkPath(userPK, @"header"));
}

+ (void)saveHeaderInfo:(NSDictionary *)info forUserPK:(NSString *)userPK {
    if (![info isKindOfClass:[NSDictionary class]] || !info.count)
        return;
    NSMutableDictionary *stored = [info mutableCopy];
    stored[@"cached_at"] = @([[NSDate date] timeIntervalSince1970]);
    spkWriteJSON(spkPath(userPK, @"header"), stored);
}

#pragma mark - Visited profiles

+ (NSArray<SPKProfileAnalyzerVisit *> *)visitedProfilesForUserPK:(NSString *)userPK {
    __block NSArray *result = @[];
    dispatch_sync(spkVisitQueue(), ^{
        NSDictionary *root = spkReadJSON(spkPath(userPK, @"visits"));
        NSArray *list = root[@"visits"];
        if (![list isKindOfClass:[NSArray class]])
            return;
        NSMutableArray *out = [NSMutableArray arrayWithCapacity:list.count];
        for (NSDictionary *d in list) {
            if (![d isKindOfClass:[NSDictionary class]])
                continue;
            SPKProfileAnalyzerVisit *v = [SPKProfileAnalyzerVisit visitFromJSONDict:d];
            if (v)
                [out addObject:v];
        }
        result = out;
    });
    return result;
}

// Finds a visit.
static NSInteger spkVisitIndexForPK(NSArray *list, NSString *pk) {
    if (!pk.length)
        return NSNotFound;
    for (NSInteger i = 0; i < (NSInteger)list.count; i++) {
        id entry = list[i];
        if (![entry isKindOfClass:[NSDictionary class]])
            continue;
        id u = entry[@"user"];
        if (![u isKindOfClass:[NSDictionary class]])
            continue;
        id storedPK = u[@"pk"];
        if (![storedPK isKindOfClass:[NSString class]])
            continue;
        if ([(NSString *)storedPK isEqualToString:pk])
            return i;
    }
    return NSNotFound;
}

+ (void)recordVisitForUser:(SPKProfileAnalyzerUser *)user forUserPK:(NSString *)userPK {
    if (!user.pk.length)
        return;
    dispatch_sync(spkVisitQueue(), ^{
        NSDictionary *root = spkReadJSON(spkPath(userPK, @"visits"));
        NSMutableArray *list = [(root[@"visits"] ?: @[]) mutableCopy];

        NSDate *now = [NSDate date];
        NSInteger foundIdx = spkVisitIndexForPK(list, user.pk);
        if (foundIdx == NSNotFound) {
            SPKProfileAnalyzerVisit *v = [SPKProfileAnalyzerVisit new];
            v.user = user;
            v.firstSeen = now;
            v.lastSeen = now;
            v.visitCount = 1;
            [list insertObject:[v toJSONDict] atIndex:0];
        } else {
            // Never replaces a known value by an empty one.
            NSMutableDictionary *d = [list[foundIdx] mutableCopy];
            NSDictionary *prevUser = [d[@"user"] isKindOfClass:[NSDictionary class]] ? d[@"user"] : @{};
            NSMutableDictionary *merged = [prevUser mutableCopy];
            NSDictionary *fresh = [user toJSONDict];
            for (NSString *k in @[ @"pk", @"username", @"full_name", @"profile_pic_url", @"profile_pic_id" ]) {
                id v = fresh[k];
                if ([v isKindOfClass:[NSString class]] && [(NSString *)v length])
                    merged[k] = v;
            }
            if ([fresh[@"is_verified"] boolValue])
                merged[@"is_verified"] = @YES;
            if ([fresh[@"is_private"] boolValue])
                merged[@"is_private"] = @YES;

            d[@"user"] = merged;
            d[@"last_seen"] = @([now timeIntervalSince1970]);
            d[@"visit_count"] = @([d[@"visit_count"] integerValue] + 1);
            [list removeObjectAtIndex:foundIdx];
            [list insertObject:d atIndex:0]; // latest first
        }
        spkWriteJSON(spkPath(userPK, @"visits"), @{@"visits" : list});
        spkPostDataChanged(userPK);
    });
}

+ (void)removeVisitForUserPK:(NSString *)userPK visitedPK:(NSString *)visitedPK {
    if (!visitedPK.length)
        return;
    dispatch_sync(spkVisitQueue(), ^{
        NSDictionary *root = spkReadJSON(spkPath(userPK, @"visits"));
        NSMutableArray *list = [(root[@"visits"] ?: @[]) mutableCopy];
        NSInteger removeIdx = spkVisitIndexForPK(list, visitedPK);
        if (removeIdx == NSNotFound)
            return;
        [list removeObjectAtIndex:removeIdx];
        spkWriteJSON(spkPath(userPK, @"visits"), @{@"visits" : list});
        spkPostDataChanged(userPK);
    });
}

+ (void)clearVisitsForUserPK:(NSString *)userPK {
    dispatch_sync(spkVisitQueue(), ^{
        [[NSFileManager defaultManager] removeItemAtPath:spkPath(userPK, @"visits") error:nil];
        spkPostDataChanged(userPK);
    });
}

#pragma mark - Maintenance / backup

+ (NSString *)storageRootPath {
    return spkStorageDir();
}

+ (NSInteger)mergeFromStorageDirectory:(NSString *)sourcePath
                         ownerFilterPK:(NSString *)ownerFilterPK
                                 error:(NSError **)error {
    if (sourcePath.length == 0)
        return 0;
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray<NSString *> *entries = [fm contentsOfDirectoryAtPath:sourcePath error:error];
    if (!entries)
        return -1;

    // The accounts in the backup
    NSArray<NSString *> *slots = @[ @"current", @"previous", @"baseline", @"header", @"visits", @"changelog" ];
    NSMutableSet<NSString *> *pks = [NSMutableSet set];
    for (NSString *entry in entries) {
        for (NSString *slot in slots) {
            NSString *suffix = [NSString stringWithFormat:@".%@.json", slot];
            if ([entry hasSuffix:suffix]) {
                [pks addObject:[entry substringToIndex:entry.length - suffix.length]];
                break;
            }
        }
    }

    __block NSInteger added = 0;
    for (NSString *safePK in pks) {
        if (ownerFilterPK.length > 0 && ![safePK isEqualToString:spkSafePK(ownerFilterPK)])
            continue;

        // Scans are only used for an account that has none here.
        if (![fm fileExistsAtPath:spkPath(safePK, @"current")]) {
            for (NSString *slot in @[ @"current", @"previous", @"baseline", @"header" ]) {
                NSString *src = [sourcePath stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.%@.json", safePK, slot]];
                if ([fm fileExistsAtPath:src])
                    [fm copyItemAtPath:src toPath:spkPath(safePK, slot) error:nil];
            }
        }

        // Visits: adds the missing ones.
        NSString *srcVisits = [sourcePath stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.visits.json", safePK]];
        if (![fm fileExistsAtPath:srcVisits])
            continue;
        dispatch_sync(spkVisitQueue(), ^{
            NSMutableArray *liveList = [(spkReadJSON(spkPath(safePK, @"visits"))[@"visits"] ?: @[]) mutableCopy];
            NSArray *srcList = spkReadJSON(srcVisits)[@"visits"] ?: @[];
            BOOL changed = NO;
            for (id entry in srcList) {
                if (![entry isKindOfClass:[NSDictionary class]])
                    continue;
                id u = entry[@"user"];
                NSString *vpk = ([u isKindOfClass:[NSDictionary class]] && [u[@"pk"] isKindOfClass:[NSString class]]) ? u[@"pk"] : nil;
                if (vpk.length == 0 || spkVisitIndexForPK(liveList, vpk) != NSNotFound)
                    continue;
                [liveList addObject:entry];
                changed = YES;
                added++;
            }
            if (changed) {
                [liveList sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
                    double la = [a[@"last_seen"] doubleValue], lb = [b[@"last_seen"] doubleValue];
                    if (la > lb)
                        return NSOrderedAscending; // latest first
                    if (la < lb)
                        return NSOrderedDescending;
                    return NSOrderedSame;
                }];
                spkWriteJSON(spkPath(safePK, @"visits"), @{@"visits" : liveList});
                spkPostDataChanged(safePK);
            }
        });

        // Changes: adds the missing ones. Seen on one side means seen.
        NSString *srcLog = [sourcePath stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.changelog.json", safePK]];
        if (![fm fileExistsAtPath:srcLog])
            continue;
        dispatch_sync(spkChangeLogQueue(), ^{
            NSArray *srcList = spkReadJSON(srcLog)[@"events"];
            if (![srcList isKindOfClass:[NSArray class]] || !srcList.count)
                return;
            NSArray *liveRaw = spkReadJSON(spkPath(safePK, @"changelog"))[@"events"];
            NSMutableArray *merged = [NSMutableArray array];
            NSMutableDictionary<NSString *, NSNumber *> *idxByID = [NSMutableDictionary dictionary];
            void (^absorb)(NSArray *) = ^(NSArray *entries) {
                for (NSDictionary *d in entries) {
                    SPKProfileAnalyzerChangeEvent *e = [SPKProfileAnalyzerChangeEvent eventFromJSONDict:d];
                    if (!e)
                        continue;
                    NSNumber *at = idxByID[e.eventID];
                    if (at) { // seen on either side
                        if ([d[@"seen"] boolValue]) {
                            NSMutableDictionary *m = [merged[at.unsignedIntegerValue] mutableCopy];
                            m[@"seen"] = @YES;
                            merged[at.unsignedIntegerValue] = m;
                        }
                    } else {
                        idxByID[e.eventID] = @(merged.count);
                        [merged addObject:d];
                    }
                }
            };
            absorb([liveRaw isKindOfClass:[NSArray class]] ? liveRaw : @[]);
            absorb(srcList);
            [merged sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
                double la = [a[@"date"] doubleValue], lb = [b[@"date"] doubleValue];
                if (la > lb)
                    return NSOrderedAscending; // latest first
                if (la < lb)
                    return NSOrderedDescending;
                return NSOrderedSame;
            }];
            if (merged.count > kSPKPAChangeLogCap) {
                [merged removeObjectsInRange:NSMakeRange(kSPKPAChangeLogCap, merged.count - kSPKPAChangeLogCap)];
            }
            spkWriteJSON(spkPath(safePK, @"changelog"), @{@"events" : merged});
            spkPostDataChanged(safePK);
        });
    }
    return added;
}

@end
