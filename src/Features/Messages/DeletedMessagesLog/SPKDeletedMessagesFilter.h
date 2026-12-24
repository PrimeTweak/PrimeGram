#import "SPKDeletedMessagesModels.h"
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, SPKDMDateRange) {
    SPKDMDateRangeAll = 0,
    SPKDMDateRangeToday,
    SPKDMDateRangeWeek,
    SPKDMDateRangeMonth,
    SPKDMDateRangeCustom,
};

typedef NS_ENUM(NSInteger, SPKDMSort) {
    SPKDMSortRecent = 0, // latest first
    SPKDMSortOldest,
    SPKDMSortCountDesc, // groups only
};

// The filters of both pages of the log.
@interface SPKDeletedMessagesFilter : NSObject <NSCopying>

@property (nonatomic, copy, nullable) NSString *searchText;
// The types to show. Empty means all.
@property (nonatomic, strong) NSMutableSet<NSNumber *> *kinds;
@property (nonatomic, assign) SPKDMDateRange dateRange;
@property (nonatomic, strong, nullable) NSDate *customStart;
@property (nonatomic, strong, nullable) NSDate *customEnd;
@property (nonatomic, assign) SPKDMSort sort;

- (BOOL)isEmpty;
- (BOOL)hasKindFilter; // YES when a type is chosen
- (BOOL)matchesKind:(SPKDeletedMessageKind)kind;
- (void)toggleKind:(SPKDeletedMessageKind)kind;
- (void)clearKinds;

- (NSArray<SPKDeletedMessage *> *)apply:(NSArray<SPKDeletedMessage *> *)messages;
- (NSArray<SPKDeletedMessageGroup *> *)applyToGroups:(NSArray<SPKDeletedMessageGroup *> *)groups;

@end

NS_ASSUME_NONNULL_END
