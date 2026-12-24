#import "SPKProfileAnalyzerModels.h"
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, SPKPAListKind) {
    SPKPAListKindPlain,         // no button
    SPKPAListKindUnfollow,      // followed: Unfollow
    SPKPAListKindFollow,        // not followed: Follow
    SPKPAListKindProfileUpdate, // before → after
    SPKPAListKindVisited,       // with the date of the last visit
};

@interface SPKProfileAnalyzerListViewController : UIViewController

- (instancetype)initWithTitle:(NSString *)title
                        users:(NSArray<SPKProfileAnalyzerUser *> *)users
                         kind:(SPKPAListKind)kind;

// Same, with "Latest" above "Previous". An empty group is left out.
- (instancetype)initWithTitle:(NSString *)title
                  latestUsers:(NSArray<SPKProfileAnalyzerUser *> *)latestUsers
                previousUsers:(NSArray<SPKProfileAnalyzerUser *> *)previousUsers
                         kind:(SPKPAListKind)kind;

- (instancetype)initWithTitle:(NSString *)title
         latestProfileUpdates:(NSArray<SPKProfileAnalyzerProfileChange *> *)latestUpdates
       previousProfileUpdates:(NSArray<SPKProfileAnalyzerProfileChange *> *)previousUpdates;

- (instancetype)initVisitedListWithTitle:(NSString *)title
                                  visits:(NSArray<SPKProfileAnalyzerVisit *> *)visits;

// Called when a visit is removed by a swipe.
@property (nonatomic, copy, nullable) void (^onRemoveVisit)(SPKProfileAnalyzerVisit *visit);

// Called when the history is cleared.
@property (nonatomic, copy, nullable) void (^onClearHistory)(void);

// Called when a change is removed by a swipe. Without it, the rows cannot be swiped.
@property (nonatomic, copy, nullable) void (^onRemoveEntry)(id item);

@end

NS_ASSUME_NONNULL_END
