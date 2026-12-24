#import "../../Utils.h"
#import <objc/message.h>
#import <objc/runtime.h>

static id SPKValueForSelectorOrKey(id object, NSString *name) {
    if (!object || name.length == 0)
        return nil;

    SEL selector = NSSelectorFromString(name);
    if ([object respondsToSelector:selector]) {
        return ((id (*)(id, SEL))objc_msgSend)(object, selector);
    }

    @try {
        return [object valueForKey:name];
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static Class SPKFriendMapSectionControllerClass(void) {
    return NSClassFromString(@"_TtC24IGDirectNotesTrayUISwift43IGDirectNotesTrayFriendMapSectionController");
}




static BOOL SPKShouldHideFriendsMapObject(id object) {
    if (![SPKUtils getBoolPref:@"msgs_hide_friends_map"])
        return NO;

    NSString *className = NSStringFromClass([object class]);
    if ([className containsString:@"FriendMap"])
        return YES;

    // The map can be recognized by its note.
    id notePk = SPKValueForSelectorOrKey(object, @"notePk");
    if ([notePk isKindOfClass:[NSString class]] &&
        ([notePk isEqualToString:@"friends_map"] || [notePk isEqualToString:@"friend_map"])) {
        return YES;
    }
    return NO;
}

static NSArray *SPKFilterFriendsMapObjects(NSArray *originalObjs) {
    if (![originalObjs isKindOfClass:[NSArray class]])
        return originalObjs;

    NSMutableArray *filteredObjs = [NSMutableArray arrayWithCapacity:[originalObjs count]];
    for (id obj in originalObjs) {
        if (SPKShouldHideFriendsMapObject(obj)) {
            continue;
        }
        [filteredObjs addObject:obj];
    }

    return [filteredObjs copy];
}

// Or by the object that draws it, whatever its name.
static NSArray *SPKFilterFriendsMapObjectsForDataSource(id dataSource, id adapter, NSArray *originalObjs) {
    BOOL hideFriendMap = [SPKUtils getBoolPref:@"msgs_hide_friends_map"];
    if (!hideFriendMap)
        return originalObjs;
    if (![originalObjs isKindOfClass:[NSArray class]])
        return originalObjs;

    Class friendMapSection = SPKFriendMapSectionControllerClass();
    SEL scSelector = @selector(listAdapter:sectionControllerForObject:);

    BOOL canResolveSection = friendMapSection && adapter &&
                             [dataSource respondsToSelector:scSelector];

    NSMutableArray *filteredObjs = [NSMutableArray arrayWithCapacity:[originalObjs count]];
    for (id obj in originalObjs) {
        if (hideFriendMap && SPKShouldHideFriendsMapObject(obj)) {
            continue;
        }
        if (canResolveSection) {
            @try {
                id sectionController = ((id (*)(id, SEL, id, id))objc_msgSend)(dataSource, scSelector, adapter, obj);
                if (hideFriendMap && friendMapSection && [sectionController isKindOfClass:friendMapSection]) {
                    continue;
                }
            } @catch (__unused NSException *exception) {
            }
        }
        [filteredObjs addObject:obj];
    }

    return [filteredObjs copy];
}

%group SPKHideFriendsMapHooks

%hook IGDirectNotesTrayRowCell
- (id)listAdapterObjects {
    return SPKFilterFriendsMapObjects(%orig());
}
%end

%hook _TtC24IGDirectNotesTrayUISwift42IGDirectNotesTrayCellListAdapterDataSource
- (id)objectsForListAdapter:(id)adapter {
    return SPKFilterFriendsMapObjectsForDataSource(self, adapter, %orig());
}
%end

%hook _TtC24IGDirectNotesTrayUISwift43IGDirectNotesTrayFriendMapSectionController
- (long long)numberOfItems {
    if ([SPKUtils getBoolPref:@"msgs_hide_friends_map"]) {
        return 0;
    }
    return %orig();
}
%end

%end

void SPKInstallHideFriendsMapHooksIfEnabled(void) {
    // Always installed, since the option is read each time.

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKHideFriendsMapHooks,
                       IGDirectNotesTrayRowCell = SPKResolveIGClass(@"IGDirectNotesTrayUISwift.IGDirectNotesTrayRowCell"));
    });
}
