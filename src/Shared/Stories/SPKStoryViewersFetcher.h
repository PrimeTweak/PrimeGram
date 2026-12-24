#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// One person who saw a story.
@interface SPKStoryViewerModel : NSObject
@property (nonatomic, copy, nullable) NSString *pk;
@property (nonatomic, copy, nullable) NSString *username;
@property (nonatomic, copy, nullable) NSString *fullName;
@property (nonatomic, copy, nullable) NSString *profilePicURL;
@property (nonatomic, assign) BOOL isVerified;
@property (nonatomic, assign) BOOL following;       // followed by the account
@property (nonatomic, assign) BOOL followedBy;      // follows the account
@property (nonatomic, assign) BOOL friendshipKnown; // YES when both are known
@property (nonatomic, assign) BOOL liked;           // they liked it
@end

// Loads the whole list of people who saw a story, page after page, as Instagram's own list
// does.
@interface SPKStoryViewersFetcher : NSObject

// `mediaID` is the number of the story. `progress` gives the count so far, `completion` the
// whole list. `cancel` stops it.
+ (instancetype)fetchAllViewersForMediaID:(NSString *)mediaID
                                 progress:(nullable void (^)(NSInteger fetched))progress
                               completion:(void (^)(NSArray<SPKStoryViewerModel *> *viewers,
                                                    NSInteger totalCount,
                                                    NSError *_Nullable error))completion;

- (void)cancel;

@end

NS_ASSUME_NONNULL_END
