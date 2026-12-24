// Sends requests to Instagram's private servers.

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^SPKAPICompletion)(NSDictionary *_Nullable response, NSError *_Nullable error);
typedef void (^SPKAPIStatusesCompletion)(NSDictionary *_Nullable statuses, NSError *_Nullable error);

@interface SPKInstagramAPI : NSObject

// `path` comes after /api/v1/, for example "friendships/show/123/". `completion` runs on the
// main thread.
+ (void)sendRequestWithMethod:(NSString *)method
                         path:(NSString *)path
                         body:(nullable NSDictionary *)body
                   completion:(nullable SPKAPICompletion)completion;

+ (void)followUserPK:(NSString *)pk completion:(nullable SPKAPICompletion)completion;
+ (void)unfollowUserPK:(NSString *)pk completion:(nullable SPKAPICompletion)completion;

+ (void)fetchFriendshipStatusesForPKs:(NSArray<NSString *> *)pks
                           completion:(nullable SPKAPIStatusesCompletion)completion;

// Finds the current picture of an account; its address only works for a while. `completion`
// runs on the main thread, nil on failure.
+ (void)resolveProfilePicURLForPK:(NSString *)pk
                       completion:(void (^)(NSString *_Nullable url, NSError *_Nullable error))completion;

+ (void)fetchWebMediaInfoForPK:(NSString *)mediaPK
                    completion:(nullable SPKAPICompletion)completion;

// Mutes a chat on Instagram's side, since a notification already received by the phone cannot
// be silenced. Messages and calls are separate.
+ (void)setThreadMuted:(BOOL)muted
              threadId:(NSString *)threadId
            completion:(nullable SPKAPICompletion)completion;

+ (void)setThreadCallsMuted:(BOOL)muted
                   threadId:(NSString *)threadId
                 completion:(nullable SPKAPICompletion)completion;

// Same, with the duration of the mute.
+ (void)setThreadCallsMuted:(BOOL)muted
                   threadId:(NSString *)threadId
                 parameters:(nullable NSDictionary *)parameters
                 completion:(nullable SPKAPICompletion)completion;

// Whether a chat is muted. A nil value means unknown, not "not muted".
+ (void)fetchThreadMuteStateForThreadId:(NSString *)threadId
                             completion:(void (^)(NSNumber *_Nullable messagesMuted,
                                                  NSNumber *_Nullable callsMuted,
                                                  NSError *_Nullable error))completion;

+ (void)resolveUserForUsername:(NSString *)username
                    completion:(void (^)(NSDictionary *_Nullable userDict, NSError *_Nullable error))completion;

@end

NS_ASSUME_NONNULL_END
