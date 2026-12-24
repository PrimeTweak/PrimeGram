#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// One account: follower, following or visit.
@interface SPKProfileAnalyzerUser : NSObject <NSCopying>

@property (nonatomic, copy) NSString *pk;
@property (nonatomic, copy) NSString *username;
@property (nonatomic, copy, nullable) NSString *fullName;
@property (nonatomic, copy, nullable) NSString *profilePicURL;
// Changes only when the person uploads another picture.
@property (nonatomic, copy, nullable) NSString *profilePicID;
@property (nonatomic, assign) BOOL isPrivate;
@property (nonatomic, assign) BOOL isVerified;

// From an answer of Instagram's servers.
+ (nullable instancetype)userFromAPIDict:(NSDictionary *)dict;
// From a saved file.
+ (nullable instancetype)userFromJSONDict:(NSDictionary *)dict;
// From an account open in Instagram.
+ (nullable instancetype)userFromIGUserObject:(id)igUser;
- (NSDictionary *)toJSONDict;

@end

// A visited profile: first visit, last visit, how many.
@interface SPKProfileAnalyzerVisit : NSObject

@property (nonatomic, strong) SPKProfileAnalyzerUser *user;
@property (nonatomic, strong) NSDate *firstSeen;
@property (nonatomic, strong) NSDate *lastSeen;
@property (nonatomic, assign) NSInteger visitCount;

+ (nullable instancetype)visitFromJSONDict:(NSDictionary *)dict;
- (NSDictionary *)toJSONDict;

@end

// The followers and following at a given time.
@interface SPKProfileAnalyzerSnapshot : NSObject

@property (nonatomic, strong) NSDate *scanDate;
@property (nonatomic, copy) NSString *selfPK;
@property (nonatomic, copy, nullable) NSString *selfUsername;
@property (nonatomic, copy, nullable) NSString *selfFullName;
@property (nonatomic, copy, nullable) NSString *selfProfilePicURL;
@property (nonatomic, assign) NSInteger followerCount;
@property (nonatomic, assign) NSInteger followingCount;
@property (nonatomic, assign) NSInteger mediaCount;
@property (nonatomic, copy) NSArray<SPKProfileAnalyzerUser *> *followers;
@property (nonatomic, copy) NSArray<SPKProfileAnalyzerUser *> *following;

+ (nullable instancetype)snapshotFromJSONDict:(NSDictionary *)dict;
- (NSDictionary *)toJSONDict;

@end

// What changed for one account: username, name or picture.
@interface SPKProfileAnalyzerProfileChange : NSObject
@property (nonatomic, strong) SPKProfileAnalyzerUser *previous;
@property (nonatomic, strong) SPKProfileAnalyzerUser *current;
@property (nonatomic, readonly) BOOL usernameChanged;
@property (nonatomic, readonly) BOOL fullNameChanged;
@property (nonatomic, readonly) BOOL profilePicChanged;
@end

// The lists found by comparing two scans.
@interface SPKProfileAnalyzerReport : NSObject

@property (nonatomic, strong, nullable) SPKProfileAnalyzerSnapshot *current;
@property (nonatomic, strong, nullable) SPKProfileAnalyzerSnapshot *previous;

@property (nonatomic, copy) NSArray<SPKProfileAnalyzerUser *> *mutualFollowers;
@property (nonatomic, copy) NSArray<SPKProfileAnalyzerUser *> *notFollowingYouBack;
@property (nonatomic, copy) NSArray<SPKProfileAnalyzerUser *> *youDontFollowBack;
// Names cannot start with "new" here.
@property (nonatomic, copy) NSArray<SPKProfileAnalyzerUser *> *recentFollowers;
@property (nonatomic, copy) NSArray<SPKProfileAnalyzerUser *> *lostFollowers;
@property (nonatomic, copy) NSArray<SPKProfileAnalyzerUser *> *youStartedFollowing;
@property (nonatomic, copy) NSArray<SPKProfileAnalyzerUser *> *youUnfollowed;
@property (nonatomic, copy) NSArray<SPKProfileAnalyzerProfileChange *> *profileUpdates;

+ (SPKProfileAnalyzerReport *)reportFromCurrent:(nullable SPKProfileAnalyzerSnapshot *)current
                                       previous:(nullable SPKProfileAnalyzerSnapshot *)previous;

@end

#pragma mark - Change log

// The five kinds of changes, in the order of the page.
typedef NS_ENUM(NSInteger, SPKPAChangeType) {
    SPKPAChangeTypeNewFollower = 0,
    SPKPAChangeTypeLostFollower,
    SPKPAChangeTypeStartedFollowing,
    SPKPAChangeTypeUnfollowed,
    SPKPAChangeTypeProfileUpdate,
};

// One dated change. The list of changes is never erased by a new scan. `seen` is NO until its
// category is opened.
@interface SPKProfileAnalyzerChangeEvent : NSObject

@property (nonatomic, assign) SPKPAChangeType type;
@property (nonatomic, strong) SPKProfileAnalyzerUser *user;                   // the account
@property (nonatomic, strong, nullable) SPKProfileAnalyzerUser *previousUser; // what it was before
@property (nonatomic, strong) NSDate *date;                                   // the date of the scan
@property (nonatomic, assign) BOOL seen;

// Identifies the change, so it is saved once.
@property (nonatomic, readonly) NSString *eventID;
// For a changed profile: before and after.
@property (nonatomic, readonly, nullable) SPKProfileAnalyzerProfileChange *asProfileChange;

+ (nullable instancetype)eventFromJSONDict:(NSDictionary *)dict;
- (NSDictionary *)toJSONDict;

// The changes found by a scan.
+ (NSArray<SPKProfileAnalyzerChangeEvent *> *)eventsFromReport:(SPKProfileAnalyzerReport *)report
                                                          date:(NSDate *)date;

@end

NS_ASSUME_NONNULL_END
