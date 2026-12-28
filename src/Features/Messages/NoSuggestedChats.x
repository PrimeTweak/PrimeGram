#import "../../InstagramHeaders.h"
#import "../../Utils.h"

// Instagram's number for the header above the suggested channels.
static NSInteger const kSPKInboxSectionSuggestedChannels = 2;

static NSInteger SPKInboxHeaderSection(IGDirectInboxHeaderCellViewModel *header) {
    @try {
        id section = [(id)header.identifier valueForKey:@"sectionType"];
        return [section isKindOfClass:NSNumber.class] ? [section integerValue] : NSNotFound;
    } @catch (__unused NSException *exception) {
        return NSNotFound;
    }
}

%group SPKNoSuggestedChatsHooks

// Hides the suggested channels of the inbox: their header, then the rows that follow it.
%hook _TtC34IGDirectInboxListAdapterDataSource34IGDirectInboxListAdapterDataSource
- (id)objectsForListAdapter:(id)adapter {
    NSArray *objects = %orig;
    if (![SPKUtils getBoolPref:@"msgs_hide_suggested_chats"] || ![objects isKindOfClass:NSArray.class])
        return objects;

    NSMutableArray *kept = [NSMutableArray arrayWithCapacity:objects.count];
    BOOL suggested = NO;
    for (id object in objects) {
        if ([object isKindOfClass:%c(IGDirectInboxHeaderCellViewModel)])
            suggested = SPKInboxHeaderSection(object) == kSPKInboxSectionSuggestedChannels;
        else if (![object isKindOfClass:%c(IGDirectInboxSuggestedThreadCellViewModel)])
            suggested = NO;
        if (!suggested)
            [kept addObject:object];
    }
    return [kept copy];
}
%end

%end

void SPKInstallNoSuggestedChatsHooksIfEnabled(void) {
    if (![SPKUtils getBoolPref:@"msgs_hide_suggested_chats"])
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKNoSuggestedChatsHooks);
    });
}
