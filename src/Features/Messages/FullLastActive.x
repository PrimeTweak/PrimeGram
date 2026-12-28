// Shows the exact time in the header of a chat, "Active at 1:15 AM" instead of "Active 2h ago".
// Instagram already has that time. Nothing shows when the activity status is off.

#import "../../InstagramHeaders.h"
#import "../../Utils.h"
#import <objc/runtime.h>
#import <objc/message.h>

// For five minutes, Instagram says "Active now", which is kept.
static const NSTimeInterval kSPKActiveNowWindow = 300.0;

// On unless the format is "off".
static BOOL SPKLastActiveEnabled(void) {
    NSString *style = [SPKUtils getStringPref:@"msgs_last_active_format"] ?: @"off";
    return ![style isEqualToString:@"off"];
}

// One formatter per format.
static NSDateFormatter *SPKLastActiveFormatter(NSString *format) {
    static NSMutableDictionary<NSString *, NSDateFormatter *> *cache = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cache = [NSMutableDictionary dictionary];
    });
    @synchronized(cache) {
        NSDateFormatter *df = cache[format];
        if (!df) {
            df = [NSDateFormatter new];
            df.dateFormat = format;
            cache[format] = df;
        }
        return df;
    }
}

// The time alone, or with the date, depending on the setting.
static NSString *SPKFormattedLastActive(NSDate *date) {
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDate *now = [NSDate date];
    BOOL sameDay = [cal isDate:date inSameDayAsDate:now];
    BOOL sameYear = [cal component:NSCalendarUnitYear fromDate:date] ==
                    [cal component:NSCalendarUnitYear fromDate:now];

    // Follows the region and the clock of the phone.
    NSString *time = [SPKUtils spk_localizedTimeComponent];
    NSString *format;
    NSString *style = [SPKUtils getStringPref:@"msgs_last_active_format"] ?: @"smart";
    if ([style isEqualToString:@"smart"] && sameDay) {
        // Today: the time is enough.
        format = [@"'at' " stringByAppendingString:time];
    } else if (sameYear) {
        format = [NSString stringWithFormat:@"%@ 'at' %@",
                  [SPKUtils spk_localizedDateComponentIncludingYear:NO], time];
    } else {
        format = [NSString stringWithFormat:@"%@ 'at' %@",
                  [SPKUtils spk_localizedDateComponentIncludingYear:YES], time];
    }

    NSString *body = [SPKLastActiveFormatter(format) stringFromDate:date];
    if (!body.length)
        return nil;
    return [@"Active " stringByAppendingString:body];
}

// Finds the date where Instagram keeps it. The text stays the same when it is not found.
static NSDate *SPKCoerceDate(id value) {
    if ([value isKindOfClass:[NSDate class]])
        return value;
    if ([value isKindOfClass:[NSNumber class]]) {
        double t = [value doubleValue];
        if (t > 1e12)
            t /= 1000.0;  // milliseconds
        if (t > 1e6)
            return [NSDate dateWithTimeIntervalSince1970:t];
    }
    return nil;
}

static NSDate *SPKValueForKeyPathSafely(id object, NSString *key) {
    if (!object)
        return nil;
    @try {
        return SPKCoerceDate([object valueForKey:key]);
    } @catch (__unused NSException *e) {
    }
    return nil;
}

static NSDate *SPKLastActiveDateForTitleView(IGDirectLeftAlignedTitleView *titleView) {
    // Where Instagram itself reads it
    if ([titleView respondsToSelector:@selector(delegate)]) {
        id delegate = [titleView delegate];
        if (delegate) {
            // Instagram has two bars for the top of a chat, and names it differently in each.
            id stateProvider = [SPKUtils getIvarForObj:delegate name:"_stateProvider"]
                                   ?: [SPKUtils getIvarForObj:delegate name:"stateProvider"];
            SEL vmSel = NSSelectorFromString(@"viewModel");
            if ([stateProvider respondsToSelector:vmSel]) {
                id viewModel = ((id (*)(id, SEL))objc_msgSend)(stateProvider, vmSel);
                NSDate *date = SPKValueForKeyPathSafely(viewModel, @"lastActiveTime");
                if (date)
                    return date;
            }
        }
    }

    // In the title's own data
    NSDate *date = SPKValueForKeyPathSafely(titleView.titleViewModel, @"lastActiveTime");
    if (date)
        return date;
    if ([titleView respondsToSelector:@selector(_currentSubtitleViewModel)])
        date = SPKValueForKeyPathSafely([titleView _currentSubtitleViewModel], @"lastActiveTime");
    return date;
}

// The new text, with Instagram's font and color. nil keeps Instagram's text.
static NSAttributedString *SPKFormattedPresenceAttributedString(NSAttributedString *orig, NSDate *date) {
    if (!date)
        return nil;
    // Still "Active now".
    if ([[NSDate date] timeIntervalSinceDate:date] < kSPKActiveNowWindow)
        return nil;

    NSString *formatted = SPKFormattedLastActive(date);
    if (!formatted.length)
        return nil;

    NSDictionary *attrs = orig.length > 0 ? [orig attributesAtIndex:0 effectiveRange:NULL] : nil;
    NSAttributedString *replacement = [[NSAttributedString alloc] initWithString:formatted attributes:attrs];
    if ([replacement isEqualToAttributedString:orig])
        return nil;
    return replacement;
}

static void SPKRewriteLastActiveSubtitle(IGDirectLeftAlignedTitleView *titleView) {
    if (!SPKLastActiveEnabled())
        return;
    if (![titleView respondsToSelector:@selector(_currentSubtitleViewModel)])
        return;

    id subtitle = [titleView _currentSubtitleViewModel];
    if (!subtitle)
        return;

    NSDate *date = SPKLastActiveDateForTitleView(titleView);
    if (!date)
        return;

    @try {
        id current = [subtitle valueForKey:@"text"];
        if (![current isKindOfClass:[NSAttributedString class]])
            return;
        NSAttributedString *replacement = SPKFormattedPresenceAttributedString(current, date);
        if (!replacement)
            return;

        [subtitle setValue:replacement forKey:@"text"];

        // Instagram can have drawn its text already, so it is replaced on screen too.
        Ivar labelIvar = class_getInstanceVariable([titleView class], "_subtitleLabel");
        if (labelIvar) {
            UILabel *label = object_getIvar(titleView, labelIvar);
            if ([label isKindOfClass:[UILabel class]])
                label.attributedText = replacement;
        }
    } @catch (__unused NSException *e) {
    }
}

%group SPKFullLastActiveHooks

%hook IGDirectLeftAlignedTitleView

- (void)setTitleViewModel:(id)titleViewModel {
    %orig;
    SPKRewriteLastActiveSubtitle(self);
}

- (void)animationCoordinatorDidUpdate:(id)coordinator {
    %orig;
    SPKRewriteLastActiveSubtitle(self);
}

- (void)layoutSubviews {
    %orig;
    SPKRewriteLastActiveSubtitle(self);
}

%end

%end

void SPKInstallFullLastActiveHooksIfEnabled(void) {
    if (!SPKLastActiveEnabled())
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKFullLastActiveHooks);
    });
}
