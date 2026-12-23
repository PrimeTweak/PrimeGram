#import <objc/message.h>

#import "../../Shared/Messages/SPKDirectReflection.h"
#import "../../Utils.h"

static id SPKExactStoryTimeMatch(id item, NSString *mediaID) {
    return mediaID && [SPKDirectStringValue(SPKDirectValueForSelectorNamed(item, @"mediaId")) isEqualToString:mediaID] ? item : nil;
}

// When the story shown by `header` was posted.
static NSDate *SPKExactStoryTimeDate(id header, id viewModel) {
    id context = SPKDirectValueForSelectorNamed(header, @"_currentStoryItemContext");
    NSString *mediaID = SPKDirectStringValue(SPKDirectValueForSelectorNamed(viewModel, @"mediaId"));
    id item = SPKExactStoryTimeMatch(SPKDirectValueForSelectorNamed(context, @"storyItem"), mediaID);
    NSArray *items = item ? nil : SPKDirectValueForSelectorNamed(context, @"items");
    if ([items isKindOfClass:NSArray.class]) {
        for (id candidate in items) {
            item = SPKExactStoryTimeMatch(candidate, mediaID);
            if (item)
                break;
        }
    }
    NSDate *date = SPKDirectValueForSelectorNamed(item, @"takenAtDate");
    return [date isKindOfClass:NSDate.class] ? date : nil;
}

// Hours and minutes for a story, the day for a highlight. nil under a minute.
static NSString *SPKExactStoryTimeText(NSDate *date) {
    NSTimeInterval age = -date.timeIntervalSinceNow;
    if (age < 60.0)
        return nil;
    if (age >= 24.0 * 60.0 * 60.0)
        return [NSDateFormatter localizedStringFromDate:date dateStyle:NSDateFormatterMediumStyle timeStyle:NSDateFormatterNoStyle];

    static NSDateComponentsFormatter *formatter;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        formatter = [NSDateComponentsFormatter new];
        formatter.allowedUnits = NSCalendarUnitHour | NSCalendarUnitMinute;
        formatter.unitsStyle = NSDateComponentsFormatterUnitsStyleAbbreviated;
    });
    return [formatter stringFromTimeInterval:age];
}

%group SPKExactStoryTimeHooks

%hook IGStoryFullscreenHeaderView
- (void)configureWithViewModel:(id)viewModel attributionViews:(id)attributionViews userSession:(id)userSession module:(id)module followController:(id)followController {
    SEL setter = @selector(setTimeText:);
    if ([SPKUtils getBoolPref:@"stories_exact_time"] && [viewModel respondsToSelector:setter] &&
        SPKDirectStringValue(SPKDirectValueForSelectorNamed(viewModel, @"timeText"))) {
        NSDate *date = SPKExactStoryTimeDate(self, viewModel);
        NSString *text = date ? SPKExactStoryTimeText(date) : nil;
        if (text)
            ((void (*)(id, SEL, id))objc_msgSend)(viewModel, setter, text);
    }
    %orig;
}
%end

%end

void SPKInstallExactStoryTimeHooksIfEnabled(void) {
    if (![SPKUtils getBoolPref:@"stories_exact_time"])
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKExactStoryTimeHooks);
    });
}
