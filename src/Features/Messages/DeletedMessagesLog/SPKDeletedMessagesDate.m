#import "SPKDeletedMessagesDate.h"
#import "../../../Utils.h"

@implementation SPKDeletedMessagesDate

+ (NSDateFormatter *)shortFormatter {
    static NSDateFormatter *f;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        f = [NSDateFormatter new];
        f.dateStyle = NSDateFormatterShortStyle;
        f.timeStyle = NSDateFormatterShortStyle;
    });
    return f;
}

+ (NSDateFormatter *)dayMonthFormatter {
    static NSDateFormatter *f;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        f = [NSDateFormatter new];
        f.dateFormat = [NSDateFormatter dateFormatFromTemplate:@"MMMd"
                                                       options:0
                                                        locale:[NSLocale currentLocale]];
    });
    return f;
}

+ (NSDateFormatter *)timeOnlyFormatter {
    static NSDateFormatter *f;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        f = [NSDateFormatter new];
        f.dateStyle = NSDateFormatterNoStyle;
        f.timeStyle = NSDateFormatterShortStyle;
    });
    return f;
}

// "now", "5m ago", "2h ago", up to six days, then the date.
+ (NSString *)relativeStringForDate:(NSDate *)d {
    if (!d)
        return @"";
    NSTimeInterval delta = -[d timeIntervalSinceNow];
    if (delta < 0)
        delta = 0;
    if (delta < 60)
        return @"now";
    if (delta < 3600)
        return [NSString stringWithFormat:@"%dm ago", (int)(delta / 60)];
    if (delta < 86400) {
        NSCalendar *cal = [NSCalendar currentCalendar];
        NSDate *startOfToday = [cal startOfDayForDate:[NSDate date]];
        if ([d compare:startOfToday] != NSOrderedAscending) {
            return [[self timeOnlyFormatter] stringFromDate:d];
        }
        return [NSString stringWithFormat:@"%dh ago", (int)(delta / 3600)];
    }
    if (delta < 86400 * 7)
        return [NSString stringWithFormat:@"%dd ago", (int)(delta / 86400)];
    return [[self dayMonthFormatter] stringFromDate:d];
}

+ (NSString *)stringForDate:(NSDate *)d {
    if (!d)
        return @"";
    NSString *mode = [SPKUtils getStringPref:@"dm_log_date_format"];
    if (![mode isEqualToString:@"absolute"])
        return [self relativeStringForDate:d];
    return [[self shortFormatter] stringFromDate:d];
}

@end
