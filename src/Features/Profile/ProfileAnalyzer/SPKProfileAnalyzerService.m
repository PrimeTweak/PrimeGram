#import "SPKProfileAnalyzerService.h"
#import "../../../Networking/SPKInstagramAPI.h"
#import "../../../Utils.h"
#import "SPKProfileAnalyzerStorage.h"

// About 13,000 accounts, the most Instagram allows in one scan.
const NSInteger SPKProfileAnalyzerMaxConnectionCount = 13000;

NSNotificationName const SPKProfileAnalyzerProgressDidChangeNotification = @"SPKProfileAnalyzerProgressDidChangeNotification";

#define SPK_PA_PAGE_DELAY_S 0.5       // pause between pages
#define SPK_PA_MAX_PAGE_RETRIES 4     // tries for a refused page
#define SPK_PA_RETRY_BASE_DELAY_S 2.0 // waits longer each time
// Below 90% of the expected number, the list is not complete enough to be used.
#define SPK_PA_MIN_COMPLETE_FRACTION 0.90

@interface SPKProfileAnalyzerService () {
@public
    NSInteger _expectedFollowers;
    NSInteger _expectedFollowing;
}
@property (nonatomic, assign) BOOL cancelled;
@property (nonatomic, assign) BOOL isRunning;
@property (nonatomic, assign) double currentFraction;
@property (nonatomic, copy, nullable) NSString *currentStatus;
@end

@implementation SPKProfileAnalyzerService

+ (instancetype)sharedService {
    static SPKProfileAnalyzerService *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        s = [self new];
    });
    return s;
}

- (void)cancel {
    self.cancelled = YES;
}

- (NSError *)errorWithCode:(SPKProfileAnalyzerError)code message:(NSString *)msg {
    return [NSError errorWithDomain:@"SPKProfileAnalyzer"
                               code:code
                           userInfo:@{NSLocalizedDescriptionKey : msg ?: @""}];
}

- (void)finishWithSnapshot:(SPKProfileAnalyzerSnapshot *)s
                     error:(NSError *)e
                completion:(SPKPACompletion)completion {
    self.isRunning = NO;
    self.cancelled = NO;
    self.currentFraction = 0;
    self.currentStatus = nil;
    [self postProgressRunning:NO];
    if (completion)
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(s, e);
        });
}

- (void)reportProgress:(SPKPAProgress)p status:(NSString *)s fraction:(double)f {
    self.currentFraction = f;
    self.currentStatus = s;
    [self postProgressRunning:YES];
    if (!p)
        return;
    dispatch_async(dispatch_get_main_queue(), ^{
        p(s, f);
    });
}

- (void)postProgressRunning:(BOOL)running {
    NSMutableDictionary *info = [NSMutableDictionary dictionary];
    info[@"fraction"] = @(self.currentFraction);
    info[@"running"] = @(running);
    if (self.currentStatus)
        info[@"status"] = self.currentStatus;
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:SPKProfileAnalyzerProgressDidChangeNotification
                                                            object:nil
                                                          userInfo:info];
    });
}

- (void)runForSelfWithHeaderInfo:(SPKPAHeaderInfo)headerInfo
                        progress:(SPKPAProgress)progress
                      completion:(SPKPACompletion)completion {
    if (self.isRunning) {
        if (completion)
            completion(nil, [self errorWithCode:SPKProfileAnalyzerErrorAlreadyRunning
                                        message:@"Another analysis is already running"]);
        return;
    }
    self.isRunning = YES;
    self.cancelled = NO;

    NSString *selfPK = [SPKUtils currentUserPK];
    if (!selfPK.length) {
        [self finishWithSnapshot:nil
                           error:[self errorWithCode:SPKProfileAnalyzerErrorNoSession message:@"No active Instagram session found"]
                      completion:completion];
        return;
    }

    __weak typeof(self) weakSelf = self;
    [self reportProgress:progress status:@"Fetching profile info..." fraction:0.02];

    [SPKInstagramAPI sendRequestWithMethod:@"GET"
                                      path:[NSString stringWithFormat:@"users/%@/info/", selfPK]
                                      body:nil
                                completion:^(NSDictionary *resp, NSError *error) {
                                    typeof(self) strongSelf = weakSelf;
                                    if (!strongSelf)
                                        return;
                                    if (strongSelf.cancelled) {
                                        [strongSelf finishWithSnapshot:nil
                                                                 error:[strongSelf errorWithCode:SPKProfileAnalyzerErrorCancelled message:@"Cancelled"]
                                                            completion:completion];
                                        return;
                                    }
                                    NSDictionary *user = [resp[@"user"] isKindOfClass:[NSDictionary class]] ? resp[@"user"] : nil;
                                    if (!user) {
                                        [strongSelf finishWithSnapshot:nil
                                                                 error:[strongSelf errorWithCode:SPKProfileAnalyzerErrorNetwork message:@"Couldn't fetch profile information"]
                                                            completion:completion];
                                        return;
                                    }

                                    NSInteger followerCount = [user[@"follower_count"] integerValue];
                                    NSInteger followingCount = [user[@"following_count"] integerValue];
                                    if (followerCount + followingCount > SPKProfileAnalyzerMaxConnectionCount) {
                                        [strongSelf finishWithSnapshot:nil
                                                                 error:[strongSelf errorWithCode:SPKProfileAnalyzerErrorTooManyFollowers
                                                                                         message:@"Too many connections to analyze"]
                                                            completion:completion];
                                        return;
                                    }

                                    SPKProfileAnalyzerSnapshot *snap = [SPKProfileAnalyzerSnapshot new];
                                    snap.selfPK = selfPK;
                                    snap.selfUsername = user[@"username"];
                                    snap.selfFullName = user[@"full_name"];
                                    snap.selfProfilePicURL = user[@"profile_pic_url"];
                                    snap.followerCount = followerCount;
                                    snap.followingCount = followingCount;
                                    snap.mediaCount = [user[@"media_count"] integerValue];
                                    snap.scanDate = [NSDate date];

                                    strongSelf->_expectedFollowers = followerCount;
                                    strongSelf->_expectedFollowing = followingCount;

                                    // Saves the account first, so the page can show it right
                                    // away.
                                    [SPKProfileAnalyzerStorage saveHeaderInfo:user forUserPK:selfPK];
                                    if (headerInfo)
                                        dispatch_async(dispatch_get_main_queue(), ^{
                                            headerInfo(user);
                                        });

                                    [strongSelf fetchFollowersForPK:selfPK snapshot:snap progress:progress completion:completion];
                                }];
}

#pragma mark - Paginated fetchers

- (void)fetchFollowersForPK:(NSString *)pk
                   snapshot:(SPKProfileAnalyzerSnapshot *)snap
                   progress:(SPKPAProgress)progress
                 completion:(SPKPACompletion)completion {
    NSMutableArray *acc = [NSMutableArray array];
    [self pagePath:[NSString stringWithFormat:@"friendships/%@/followers/", pk]
               acc:acc
             maxId:nil
             total:snap.followerCount
             stage:@"followers"
          progress:progress
        completion:^(NSArray *users, NSError *error) {
            if (error || self.cancelled) {
                [self finishWithSnapshot:nil
                                   error:error ?: [self errorWithCode:SPKProfileAnalyzerErrorCancelled message:@"Cancelled"]
                              completion:completion];
                return;
            }
            if (![self stageCount:users.count plausibleForExpected:snap.followerCount]) {
                [self finishWithSnapshot:nil
                                   error:[self errorWithCode:SPKProfileAnalyzerErrorNetwork
                                                     message:@"Couldn't fetch the full followers list (Instagram rate limit). Try again in a few minutes."]
                              completion:completion];
                return;
            }
            snap.followers = users;
            [self fetchFollowingForPK:pk snapshot:snap progress:progress completion:completion];
        }];
}

- (void)fetchFollowingForPK:(NSString *)pk
                   snapshot:(SPKProfileAnalyzerSnapshot *)snap
                   progress:(SPKPAProgress)progress
                 completion:(SPKPACompletion)completion {
    NSMutableArray *acc = [NSMutableArray array];
    [self pagePath:[NSString stringWithFormat:@"friendships/%@/following/", pk]
               acc:acc
             maxId:nil
             total:snap.followingCount
             stage:@"following"
          progress:progress
        completion:^(NSArray *users, NSError *error) {
            if (error || self.cancelled) {
                [self finishWithSnapshot:nil
                                   error:error ?: [self errorWithCode:SPKProfileAnalyzerErrorCancelled message:@"Cancelled"]
                              completion:completion];
                return;
            }
            if (![self stageCount:users.count plausibleForExpected:snap.followingCount]) {
                [self finishWithSnapshot:nil
                                   error:[self errorWithCode:SPKProfileAnalyzerErrorNetwork
                                                     message:@"Couldn't fetch the full following list (Instagram rate limit). Try again in a few minutes."]
                              completion:completion];
                return;
            }
            snap.following = users;
            // Saved before the end is announced.
            [SPKProfileAnalyzerStorage saveSnapshot:snap forUserPK:snap.selfPK];
            [self finishWithSnapshot:snap error:nil completion:completion];
        }];
}

// A small difference is normal, a large one is not.
- (BOOL)stageCount:(NSInteger)collected plausibleForExpected:(NSInteger)expected {
    if (expected <= 0)
        return YES; // nothing to compare
    if (collected >= expected)
        return YES; // complete
    double fraction = (double)collected / (double)expected;
    return fraction >= SPK_PA_MIN_COMPLETE_FRACTION;
}

- (void)pagePath:(NSString *)basePath
             acc:(NSMutableArray *)acc
           maxId:(NSString *)maxId
           total:(NSInteger)total
           stage:(NSString *)stage
        progress:(SPKPAProgress)progress
      completion:(void (^)(NSArray *users, NSError *error))completion {
    [self pagePath:basePath acc:acc maxId:maxId total:total stage:stage retry:0 progress:progress completion:completion];
}

- (void)pagePath:(NSString *)basePath
             acc:(NSMutableArray *)acc
           maxId:(NSString *)maxId
           total:(NSInteger)total
           stage:(NSString *)stage
           retry:(NSInteger)retry
        progress:(SPKPAProgress)progress
      completion:(void (^)(NSArray *users, NSError *error))completion {
    if (self.cancelled) {
        completion(nil, [self errorWithCode:SPKProfileAnalyzerErrorCancelled message:@"Cancelled"]);
        return;
    }
    NSString *path = maxId.length ? [NSString stringWithFormat:@"%@?max_id=%@", basePath, maxId] : basePath;

    __weak typeof(self) weakSelf = self;
    [SPKInstagramAPI sendRequestWithMethod:@"GET"
                                      path:path
                                      body:nil
                                completion:^(NSDictionary *resp, NSError *error) {
                                    typeof(self) strongSelf = weakSelf;
                                    if (!strongSelf)
                                        return;

                                    // Instagram can refuse without an error, with an empty
                                    // answer. That is not the end of the list, so the page is
                                    // asked again.
                                    NSArray *users = [resp[@"users"] isKindOfClass:[NSArray class]] ? resp[@"users"] : nil;
                                    id next = resp[@"next_max_id"];
                                    NSString *nextMax = [next isKindOfClass:[NSString class]] ? next
                                                                                              : ([next respondsToSelector:@selector(stringValue)] ? [next stringValue] : nil);

                                    NSString *status = [resp[@"status"] isKindOfClass:[NSString class]] ? resp[@"status"] : nil;
                                    BOOL statusOK = (status == nil) || [status isEqualToString:@"ok"];
                                    BOOL gotPage = (users != nil); // an empty page can also be the last one

                                    if (error || !gotPage || !statusOK) {
                                        // Tries again, later each time.
                                        if (retry < SPK_PA_MAX_PAGE_RETRIES && !strongSelf.cancelled) {
                                            double delay = SPK_PA_RETRY_BASE_DELAY_S * (double)(retry + 1);
                                            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)),
                                                           dispatch_get_main_queue(), ^{
                                                               [strongSelf pagePath:basePath
                                                                                acc:acc
                                                                              maxId:maxId
                                                                              total:total
                                                                              stage:stage
                                                                              retry:retry + 1
                                                                           progress:progress
                                                                         completion:completion];
                                                           });
                                            return;
                                        }
                                        // Stops with an error rather than saving half a list.
                                        NSString *msg = error.localizedDescription ?: @"Instagram is rate-limiting requests. Try again in a few minutes.";
                                        completion(nil, [strongSelf errorWithCode:SPKProfileAnalyzerErrorNetwork message:msg]);
                                        return;
                                    }

                                    for (NSDictionary *d in users) {
                                        SPKProfileAnalyzerUser *u = [SPKProfileAnalyzerUser userFromAPIDict:d];
                                        if (u)
                                            [acc addObject:u];
                                    }

                                    // Each step counts for its share of the work.
                                    NSInteger followerTarget = strongSelf->_expectedFollowers;
                                    NSInteger followingTarget = strongSelf->_expectedFollowing;
                                    double total0 = MAX(1, followerTarget + followingTarget);
                                    BOOL isFollowers = [stage isEqualToString:@"followers"];
                                    double stageWeight = (isFollowers ? followerTarget : followingTarget) / total0;
                                    double stageOffset = isFollowers ? 0.0 : (double)followerTarget / total0;
                                    double stageLocal = total > 0 ? MIN(1.0, (double)acc.count / (double)total) : 0;
                                    double frac = 0.03 + (stageOffset + stageLocal * stageWeight) * 0.97;
                                    NSString *label = isFollowers
                                                          ? [NSString stringWithFormat:@"Fetching followers... • %lu of %ld", (unsigned long)acc.count, (long)total]
                                                          : [NSString stringWithFormat:@"Fetching following... • %lu of %ld", (unsigned long)acc.count, (long)total];
                                    [strongSelf reportProgress:progress status:label fraction:frac];

                                    if (!nextMax.length || strongSelf.cancelled) {
                                        completion(acc, strongSelf.cancelled ? [strongSelf errorWithCode:SPKProfileAnalyzerErrorCancelled message:@"Cancelled"] : nil);
                                        return;
                                    }
                                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(SPK_PA_PAGE_DELAY_S * NSEC_PER_SEC)),
                                                   dispatch_get_main_queue(), ^{
                                                       [strongSelf pagePath:basePath
                                                                        acc:acc
                                                                      maxId:nextMax
                                                                      total:total
                                                                      stage:stage
                                                                      retry:0
                                                                   progress:progress
                                                                 completion:completion];
                                                   });
                                }];
}

@end
