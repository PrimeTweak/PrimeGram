#import <Foundation/Foundation.h>

@class SPKDownloadJob;

NS_ASSUME_NONNULL_BEGIN

@interface SPKDownloadStore : NSObject

+ (NSString *)v2RootDirectory;
+ (NSString *)historyFilePath;
+ (NSString *)stagingDirectoryForJobID:(NSString *)jobID;

/// Deletes temporary files, except those that a download or the history still uses. Returns how
/// much space was freed.
+ (unsigned long long)purgeTransientCacheKeepingJobIDs:(nullable NSSet<NSString *> *)keepJobIDs
                                           sourcePaths:(nullable NSSet<NSString *> *)keepSourcePaths;

- (NSArray<SPKDownloadJob *> *)loadJobsMarkingInterrupted:(BOOL)markInterrupted;
- (void)persistJobs:(NSArray<SPKDownloadJob *> *)jobs;
- (void)debouncedPersistJobs:(NSArray<SPKDownloadJob *> *)jobs;
- (void)ensureDirectories;

@end

NS_ASSUME_NONNULL_END
