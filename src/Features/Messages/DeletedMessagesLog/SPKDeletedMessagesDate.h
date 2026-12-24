// Writes when a message was deleted, "2h ago" or the exact date, depending on the setting.

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface SPKDeletedMessagesDate : NSObject

// The short form used in the lists.
+ (NSString *)stringForDate:(nullable NSDate *)date;

@end

NS_ASSUME_NONNULL_END
