#import "SPKProfileAnalyzerModels.h"
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, SPKProfileAnalyzerError) {
    SPKProfileAnalyzerErrorNoSession = 1,
    SPKProfileAnalyzerErrorTooManyFollowers,
    SPKProfileAnalyzerErrorNetwork,
    SPKProfileAnalyzerErrorCancelled,
    SPKProfileAnalyzerErrorAlreadyRunning,
};

// Above this many accounts, no scan: Instagram would block the requests.
extern const NSInteger SPKProfileAnalyzerMaxConnectionCount;

// Sent while the scan moves on. Has "fraction" (0 to 1), "status" and "running".
extern NSNotificationName const SPKProfileAnalyzerProgressDidChangeNotification;

typedef void (^SPKPAProgress)(NSString *status, double fraction);
typedef void (^SPKPACompletion)(SPKProfileAnalyzerSnapshot *_Nullable snapshot, NSError *_Nullable error);
// Called first, with the account itself.
typedef void (^SPKPAHeaderInfo)(NSDictionary *userInfo);

// Reads all the followers and following. It continues when its page is closed. Every answer
// comes on the main thread.
@interface SPKProfileAnalyzerService : NSObject

@property (nonatomic, readonly) BOOL isRunning;
// The last progress, for a page opened during the scan.
@property (nonatomic, readonly) double currentFraction;
@property (nonatomic, readonly, copy, nullable) NSString *currentStatus;

+ (instancetype)sharedService;

- (void)runForSelfWithHeaderInfo:(nullable SPKPAHeaderInfo)headerInfo
                        progress:(nullable SPKPAProgress)progress
                      completion:(nullable SPKPACompletion)completion;
- (void)cancel;

@end

NS_ASSUME_NONNULL_END
