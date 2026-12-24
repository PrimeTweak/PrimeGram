#import "../../InstagramHeaders.h"
#import "../../Shared/ActionButton/ActionButtonLookupUtils.h"
#import "../../Shared/Messages/SPKPresenceTracking.h"

// What Instagram shows for a person of the list, read before it changes.
static NSNumber *SPKPresenceShownState(IGPresenceManager *manager, NSString *pk) {
    if (pk.length == 0 || !SPKPresenceNotificationsEnabled() || !SPKPresenceAppliesToUser(pk))
        return nil;
    @try {
        id active = [manager.presenceStatesByUserPk[pk] valueForKey:@"isActive"];
        return [active isKindOfClass:NSNumber.class] ? active : nil;
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

// Collects everyone typing in `node`, which can be one status, a list or a dictionary of them.
static void SPKPresenceCollectTyping(id node, NSString *threadID, NSMutableDictionary<NSString *, NSDictionary *> *found) {
    if ([node isKindOfClass:%c(IGDirectTypingStatus)]) {
        IGDirectTypingStatus *status = node;
        NSString *pk = SPKStringFromValue(status.userPk);
        if (!status.isActive || pk.length == 0)
            return;
        NSString *chat = SPKStringFromValue(status.threadId) ?: threadID ?: @"";
        found[[NSString stringWithFormat:@"%@:%@", chat, pk]] = @{
            @"pk" : pk,
            @"threadId" : chat,
            @"sentDate" : [status.sentDate isKindOfClass:NSDate.class] ? status.sentDate : NSDate.date,
        };
    } else if ([node isKindOfClass:NSDictionary.class]) {
        [(NSDictionary *)node enumerateKeysAndObjectsUsingBlock:^(id key, id value, __unused BOOL *stop) {
            // The first dictionary is sorted by chat, the next ones by person.
            SPKPresenceCollectTyping(value, threadID ?: SPKStringFromValue(key), found);
        }];
    } else if ([node isKindOfClass:NSArray.class] || [node isKindOfClass:NSSet.class]) {
        for (id value in (id<NSFastEnumeration>)node)
            SPKPresenceCollectTyping(value, threadID, found);
    }
}

%group SPKPresenceNotificationsHooks

// Someone comes online or leaves. Instagram receives it one way or the other.
%hook IGPresenceManager
- (void)presenceRealtimeDataProvider:(id)provider didReceiveUpdateForUserPk:(id)userPk isActive:(BOOL)isActive lastActivityAtMs:(double)lastActivity capabilities:(unsigned long long)capabilities correlationId:(id)correlation isCloseFriend:(BOOL)isCloseFriend {
    NSString *pk = SPKStringFromValue(userPk);
    NSNumber *shown = SPKPresenceShownState(self, pk);
    %orig;
    SPKPresenceHandleUpdate(pk, isActive, shown);
}

- (void)_unifiedPresenceDidReceiveRealtimeUpdateForUserPk:(id)userPk isActive:(BOOL)isActive lastActivityAtMs:(double)lastActivity capabilities:(unsigned long long)capabilities correlationId:(id)correlation {
    NSString *pk = SPKStringFromValue(userPk);
    NSNumber *shown = SPKPresenceShownState(self, pk);
    %orig;
    SPKPresenceHandleUpdate(pk, isActive, shown);
}
%end

// Every change of who is typing goes through here.
%hook IGDirectTypingStatusService
- (void)setThreadIdToTypingStatuses:(NSDictionary *)statuses {
    %orig;
    if (!SPKPresenceNotificationsEnabled())
        return;
    NSMutableDictionary<NSString *, NSDictionary *> *typing = [NSMutableDictionary dictionary];
    SPKPresenceCollectTyping(statuses, nil, typing);
    SPKPresenceHandleTyping(typing);
}

// Asked for one chat, sometimes just before the change is stored above.
- (id)updatedTypingStatusesForThreadId:(id)threadID {
    id statuses = %orig;
    if (!SPKPresenceNotificationsEnabled())
        return statuses;
    NSMutableDictionary<NSString *, NSDictionary *> *typing = [NSMutableDictionary dictionary];
    SPKPresenceCollectTyping(self.threadIdToTypingStatuses, nil, typing);
    SPKPresenceCollectTyping(statuses, SPKStringFromValue(threadID), typing);
    SPKPresenceHandleTyping(typing);
    return statuses;
}
%end

%end

void SPKInstallPresenceNotificationsHooksIfNeeded(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKPresenceNotificationsHooks);
        SPKPresenceNoteStreamStarted();
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification
                                                        object:nil
                                                         queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *note) {
                                                        SPKPresenceNoteStreamStarted();
                                                    }];
    });
}
