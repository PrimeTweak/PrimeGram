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

// Reads everyone typing right now. `statuses` is what Instagram just gave for one chat.
static void SPKPresenceReadTyping(IGDirectTypingStatusService *service, id statuses, NSString *threadID) {
    if (!service || !SPKPresenceNotificationsEnabled())
        return;
    NSMutableDictionary<NSString *, NSDictionary *> *typing = [NSMutableDictionary dictionary];
    SPKPresenceCollectTyping(service.threadIdToTypingStatuses, nil, typing);
    SPKPresenceCollectTyping(statuses, threadID, typing);
    SPKPresenceHandleTyping(typing);
}

// Told by Instagram each time someone starts or stops typing.
@interface SPKPresenceTypingListener : NSObject
@property (nonatomic, weak) IGDirectTypingStatusService *service;
@end

@implementation SPKPresenceTypingListener

- (void)typingStatusReceiverDidUpdateStatusForThreadId:(__unused NSString *)threadID {
    SPKPresenceReadTyping(self.service, nil, nil);
}

@end

// Adds the listener once. Instagram does not keep its listeners alive, so the service does.
static void SPKPresenceFollowTyping(IGDirectTypingStatusService *service) {
    static char listenerKey;
    if (!service || objc_getAssociatedObject(service, &listenerKey) || ![service respondsToSelector:@selector(addListener:)])
        return;
    SPKPresenceTypingListener *listener = [SPKPresenceTypingListener new];
    listener.service = service;
    objc_setAssociatedObject(service, &listenerKey, listener, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [service addListener:listener];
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

// Instagram asks for the service here as soon as it connects.
%hook IGUserSession
- (id)directTypingStatusReceiver {
    IGDirectTypingStatusService *service = %orig;
    SPKPresenceFollowTyping(service);
    return service;
}
%end

%hook IGDirectTypingStatusService
// Asked for one chat, sometimes just before the listener is told.
- (id)updatedTypingStatusesForThreadId:(id)threadID {
    id statuses = %orig;
    SPKPresenceReadTyping(self, statuses, SPKStringFromValue(threadID));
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
