#import "SPKProfileAnalyzerModels.h"
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Sent when something is saved or cleared. "user_pk" is the account; missing when everything
// was cleared.
extern NSNotificationName const SPKProfileAnalyzerDataDidChangeNotification;

// Saves the scans, visits and changes of each account, in the app's documents.
@interface SPKProfileAnalyzerStorage : NSObject

#pragma mark - Snapshots

+ (nullable SPKProfileAnalyzerSnapshot *)currentSnapshotForUserPK:(NSString *)userPK;
+ (nullable SPKProfileAnalyzerSnapshot *)previousSnapshotForUserPK:(NSString *)userPK;

// The current scan becomes the previous one.
+ (BOOL)saveSnapshot:(SPKProfileAnalyzerSnapshot *)snapshot forUserPK:(NSString *)userPK;

+ (void)resetAll;

#pragma mark - Change log

// Every change, the latest first.
+ (NSArray<SPKProfileAnalyzerChangeEvent *> *)changeEventsForUserPK:(NSString *)userPK;
// Adds changes, without duplicates.
+ (void)appendChangeEvents:(NSArray<SPKProfileAnalyzerChangeEvent *> *)events forUserPK:(NSString *)userPK;
// The changes of this kind have been seen.
+ (void)markChangeEventsSeenForType:(SPKPAChangeType)type forUserPK:(NSString *)userPK;
// Removes changes. A later scan does not find them again, but a backup can bring them back.
+ (void)removeChangeEventsWithIDs:(NSArray<NSString *> *)eventIDs forUserPK:(NSString *)userPK;

#pragma mark - Header cache

+ (nullable NSDictionary *)headerInfoForUserPK:(NSString *)userPK;
+ (void)saveHeaderInfo:(NSDictionary *)info forUserPK:(NSString *)userPK;

#pragma mark - Visited profiles

+ (NSArray<SPKProfileAnalyzerVisit *> *)visitedProfilesForUserPK:(NSString *)userPK;
+ (void)recordVisitForUser:(SPKProfileAnalyzerUser *)user forUserPK:(NSString *)userPK;
+ (void)removeVisitForUserPK:(NSString *)userPK visitedPK:(NSString *)visitedPK;
+ (void)clearVisitsForUserPK:(NSString *)userPK;

#pragma mark - Maintenance / backup

// The folder of all this.
+ (NSString *)storageRootPath;

// Adds the content of a backup. Nothing is replaced. `ownerFilterPK` limits it to one account.
// Returns how many visits were added, -1 on failure.
+ (NSInteger)mergeFromStorageDirectory:(NSString *)sourcePath
                         ownerFilterPK:(nullable NSString *)ownerFilterPK
                                 error:(NSError **)error;

@end

NS_ASSUME_NONNULL_END
