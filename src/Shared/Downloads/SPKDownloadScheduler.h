#import <Foundation/Foundation.h>

#import "SPKDownloadJob.h"
#import "SPKDownloadRequest.h"
#import "SPKDownloadTypes.h"

@class SPKDownloadPresenter;
@class SPKDownloadStore;

NS_ASSUME_NONNULL_BEGIN

@interface SPKDownloadScheduler : NSObject

@property (nonatomic, weak, nullable) SPKDownloadPresenter *presenter;
@property (nonatomic, strong) SPKDownloadStore *store;

- (NSArray<SPKDownloadJob *> *)allJobs;
- (nullable SPKDownloadJob *)jobWithID:(NSString *)jobID;

- (void)submitRequest:(SPKDownloadRequest *)request completion:(void (^_Nullable)(NSString *_Nullable jobID, NSError *_Nullable error))completion;

/// Adds a file saved by an editor to the history, without downloading. Returns its number, or
/// nil when there is no file.
- (nullable NSString *)recordCompletedFileAtURL:(nullable NSURL *)fileURL
                                      mediaKind:(SPKDownloadMediaKind)kind
                                    destination:(SPKDownloadDestination)destination
                                       metadata:(nullable SPKGallerySaveMetadata *)metadata
                                  sourceSurface:(SPKDownloadSourceSurface)surface
                                      finalPath:(nullable NSString *)finalPath;
- (void)cancelJobID:(NSString *)jobID;
- (void)cancelItemID:(NSString *)itemID inJobID:(NSString *)jobID;
- (void)retryJobID:(NSString *)jobID;
- (void)retryItemID:(NSString *)itemID inJobID:(NSString *)jobID;
- (void)clearFinishedHistory;
/// Removes the finished downloads of an account, and those without one. nil for all.
- (void)clearFinishedHistoryForAccountPK:(nullable NSString *)accountPK;
- (void)refreshConcurrencyLimit;
- (void)removeJobID:(NSString *)jobID;

- (void)reportItemProgressForJobID:(NSString *)jobID
                            itemID:(NSString *)itemID
                             block:(void (^)(SPKDownloadItem *item))block;

@end

NS_ASSUME_NONNULL_END
