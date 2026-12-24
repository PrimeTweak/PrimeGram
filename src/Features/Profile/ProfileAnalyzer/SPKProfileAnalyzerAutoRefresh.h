#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Hours between two automatic scans of an account. 0 turns them off.
FOUNDATION_EXPORT NSString *const kSPKPrefProfileAnalyzerAutoRefreshHours;

// Scans the account again when the last scan is too old: after launch, on return to the app, or
// after a change of account. The first scan is always done by hand.
@interface SPKProfileAnalyzerAutoRefresh : NSObject

// The choices, in hours. 0 is off.
+ (NSArray<NSNumber *> *)intervalChoices;
+ (NSString *)titleForIntervalHours:(NSInteger)hours;
+ (NSInteger)intervalHours;
+ (void)setIntervalHours:(NSInteger)hours;

// Scans now if it is time. Can be called often.
+ (void)checkIfDue;

@end

FOUNDATION_EXPORT void SPKInstallProfileAnalyzerAutoRefreshIfNeeded(void);

NS_ASSUME_NONNULL_END
