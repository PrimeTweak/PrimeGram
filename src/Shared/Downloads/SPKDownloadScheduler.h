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

/// Records an already-saved local file (trim / crop / photo edit) as a succeeded history entry,
/// with no transfer, pill or duplicate preflight. A preview copy is staged from fileURL, else
/// finalPath (the Gallery file) backs preview. Returns the jobID, or nil when neither exists.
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
/// Clears finished jobs owned by `accountPK` and ownerless ones; nil clears every account.
- (void)clearFinishedHistoryForAccountPK:(nullable NSString *)accountPK;
- (void)refreshConcurrencyLimit;
- (void)removeJobID:(NSString *)jobID;

- (void)reportItemProgressForJobID:(NSString *)jobID
                            itemID:(NSString *)itemID
                             block:(void (^)(SPKDownloadItem *item))block;

@end

NS_ASSUME_NONNULL_END
