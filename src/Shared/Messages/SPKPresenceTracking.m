#import "SPKPresenceTracking.h"

#import "../../Features/Messages/BackgroundNotification.h"
#import "../../InstagramHeaders.h"
#import "../../Networking/SPKInstagramAPI.h"
#import "../../Utils.h"
#import "../Account/SPKAccountManager.h"
#import "../ActionButton/ActionButtonLookupUtils.h"
#import "../AutoSave/SPKAutoSaveFilter.h"
#import "../Avatars/SPKAvatarCache.h"
#import "../UI/SPKDialog.h"
#import "../UI/SPKNotificationCenter.h"
#import "SPKDirectHiddenChats.h"
#import "SPKDirectSeenContext.h"
#import "SPKDirectUserResolver.h"

// The same thing about the same person is said once a minute at most.
static const NSTimeInterval kSPKPresenceCooldown = 60.0;
static const NSTimeInterval kSPKPresenceReadCooldown = 5.0;
// Older events are Instagram repeating itself.
static const NSTimeInterval kSPKPresenceStartupDelay = 15.0;
static const NSTimeInterval kSPKPresenceTypingMaxAge = 15.0;
static const NSTimeInterval kSPKPresenceReadMaxAge = 20.0;
static const NSUInteger kSPKPresenceOwnMessagesPerChat = 200;

#pragma mark - List

static SPKAutoSaveFilterConfig *SPKPresenceFilterConfig(void) {
    static SPKAutoSaveFilterConfig *config;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        config = [SPKAutoSaveFilterConfig new];
        config.enabledKey = @"msgs_presence_notifications";
        config.includedKey = @"msgs_presence_included";
        config.identityField = @"pk";
        config.sortField = @"username";
        config.subjectPlural = @"People";
        config.ruleNotificationIdentifier = kSPKNotificationPresenceUserRule;
        config.alwaysAccountScopedLists = YES;
    });
    return config;
}

BOOL SPKPresenceNotificationsEnabled(void) {
    return SPKAutoSaveFilterEnabled(SPKPresenceFilterConfig());
}

BOOL SPKPresenceAppliesToUser(NSString *pk) {
    return SPKAutoSaveFilterApplies(SPKPresenceFilterConfig(), pk);
}

NSUInteger SPKPresencePeopleCount(void) {
    return SPKAutoSaveFilterList(SPKPresenceFilterConfig()).count;
}

static NSString *SPKPresenceCountText(NSUInteger count) {
    return count == 1 ? @"1 person" : [NSString stringWithFormat:@"%lu people", (unsigned long)count];
}

// Adds the person, or removes them. YES when they are now in the list.
static BOOL SPKPresenceToggleUser(NSDictionary *user) {
    return SPKAutoSaveFilterToggleEntry(SPKPresenceFilterConfig(), @{
        @"pk" : SPKStringFromValue(user[@"pk"]) ?: @"",
        @"username" : SPKAutoSaveFilterNormalizedUsername(user[@"username"]) ?: @"",
        @"fullName" : SPKStringFromValue(user[@"fullName"]) ?: @"",
        @"profilePicUrl" : SPKStringFromValue(user[@"profilePicUrl"]) ?: @"",
    });
}

static NSDictionary *SPKPresenceEntry(NSString *pk) {
    for (NSDictionary *entry in SPKAutoSaveFilterList(SPKPresenceFilterConfig())) {
        if ([SPKStringFromValue(entry[@"pk"]) isEqualToString:pk])
            return entry;
    }
    return nil;
}

static NSString *SPKPresenceUsername(NSString *pk) {
    NSString *username = SPKStringFromValue(SPKPresenceEntry(pk)[@"username"]);
    return username.length > 0 ? username : spkDirectUserResolverUsernameForPK(pk);
}

// "@name", or the full name when it is preferred.
static NSString *SPKPresenceName(NSString *pk, BOOL prefersFullName) {
    NSString *username = SPKPresenceUsername(pk);
    NSString *fullName = SPKStringFromValue(SPKPresenceEntry(pk)[@"fullName"]);
    NSString *handle = username.length > 0 ? [@"@" stringByAppendingString:username] : nil;
    fullName = fullName.length > 0 ? fullName : nil;
    return (prefersFullName ? fullName ?: handle : handle ?: fullName) ?: @"Someone";
}

#pragma mark - Instagram's chats

static id SPKPresenceValue(id object, NSString *path) {
    @try {
        return [object valueForKeyPath:path];
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

// A chat Instagram has in memory. Main thread only.
static id SPKPresenceThread(NSString *threadID) {
    if (threadID.length == 0)
        return nil;
    id threads = SPKPresenceValue([SPKUtils activeUserSession], @"directRepo.publishedThreadSet.threadsByThreadId");
    return [threads isKindOfClass:NSDictionary.class] ? threads[threadID] : nil;
}

// The name of a group, or nil for a chat between two people. Main thread only.
static NSString *SPKPresenceGroupName(NSString *threadID) {
    id thread = SPKPresenceThread(threadID);
    if (![SPKPresenceValue(thread, @"metadata.isGroup") boolValue])
        return nil;
    NSString *name = SPKStringFromValue(SPKPresenceValue(thread, @"displayName"));
    return name.length > 0 ? name : @"Group chat";
}

#pragma mark - Messages shown

// A banner while Instagram is on screen, otherwise an iOS notification.
static void SPKPresenceAnnounce(NSString *identifier, NSString *icon, NSString *pk, NSString *event, NSString *threadID) {
    if (SPKDirectHiddenChatsSuppressesNotification(threadID, pk))
        return;
    dispatch_async(dispatch_get_main_queue(), ^{
        NSString *groupName = SPKPresenceGroupName(threadID);
        if (UIApplication.sharedApplication.applicationState == UIApplicationStateActive) {
            NSString *title = [NSString stringWithFormat:@"%@ %@", SPKPresenceName(pk, NO), event];
            __block BOOL announced = NO;
            void (^announce)(UIImage *) = ^(UIImage *picture) {
                if (announced)
                    return;
                announced = YES;
                SPKNotifyWithAction(identifier, title, groupName, icon, picture, SPKNotificationToneInfo, @"Open", ^{
                    [SPKUtils openInstagramProfileForUser:nil pk:pk username:SPKPresenceUsername(pk) fromViewController:topMostController()];
                });
            };
            // Their picture, unless it takes too long to load.
            [[SPKAvatarCache shared] avatarForPK:pk urlString:SPKPresenceEntry(pk)[@"profilePicUrl"] completion:announce];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
                announce(nil);
            });
        } else if ([SPKUtils getBoolPref:@"msgs_presence_background_notification"]) {
            NSString *body = [[event substringToIndex:1].uppercaseString stringByAppendingString:[event substringFromIndex:1]];
            SPKBackgroundNotificationPost(SPKPresenceName(pk, YES), groupName, body, groupName ? threadID : nil);
        }
    });
}

#pragma mark - What is already known

static NSTimeInterval sStreamStartedAt;
// Read and written on SPKPresenceQueue only.
static NSMutableDictionary<NSString *, NSNumber *> *sOnline;          // person: last known state
static NSMutableDictionary<NSString *, NSNumber *> *sAnnounced;       // person: last state announced
static NSMutableDictionary<NSString *, NSDate *> *sAnnouncedDates;    // event: when it was announced
static NSMutableSet<NSString *> *sTyping;                             // chat and person
static NSMutableDictionary<NSString *, NSString *> *sLastRead;        // chat and person: message
static NSMutableDictionary<NSString *, NSMutableOrderedSet<NSString *> *> *sOwnMessages; // chat: messages

static void SPKPresenceForgetState(void) {
    sOnline = [NSMutableDictionary dictionary];
    sAnnounced = [NSMutableDictionary dictionary];
    sAnnouncedDates = [NSMutableDictionary dictionary];
    sTyping = [NSMutableSet set];
    sLastRead = [NSMutableDictionary dictionary];
    sOwnMessages = [NSMutableDictionary dictionary];
}

static dispatch_queue_t SPKPresenceQueue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        SPKPresenceForgetState();
        queue = dispatch_queue_create("com.primegram.presence", DISPATCH_QUEUE_SERIAL);
    });
    return queue;
}

// NO when the same event was announced a moment ago.
static BOOL SPKPresenceMayAnnounce(NSString *event, NSTimeInterval cooldown) {
    NSDate *last = sAnnouncedDates[event];
    if (last && -last.timeIntervalSinceNow < cooldown)
        return NO;
    sAnnouncedDates[event] = NSDate.date;
    return YES;
}

static BOOL SPKPresenceIsTracked(NSString *pk) {
    return pk.length > 0 && ![pk isEqualToString:SPKAccountManager.currentAccountPK] && SPKPresenceAppliesToUser(pk);
}

#pragma mark - Online and offline

void SPKPresenceNoteStreamStarted(void) {
    sStreamStartedAt = NSDate.date.timeIntervalSince1970;
}

void SPKPresenceHandleUpdate(NSString *pk, BOOL isActive, NSNumber *shownBefore) {
    if (!SPKPresenceNotificationsEnabled() || !SPKPresenceIsTracked(pk))
        return;

    dispatch_async(SPKPresenceQueue(), ^{
        NSNumber *previous = sOnline[pk];
        sOnline[pk] = @(isActive);
        // Seen for the first time: announced only when it changes what Instagram showed, or
        // when nothing says so, once the repeats that follow a launch are over.
        if (!previous) {
            BOOL startingUp = NSDate.date.timeIntervalSince1970 - sStreamStartedAt < kSPKPresenceStartupDelay;
            if (shownBefore ? shownBefore.boolValue == isActive : startingUp)
                return;
        } else if (previous.boolValue == isActive) {
            return;
        }

        NSNumber *announced = sAnnounced[pk];
        if (announced && announced.boolValue == isActive)
            return;
        // Noted even when this half is turned off, so the other half is still announced later.
        if (![SPKUtils getBoolPref:isActive ? @"msgs_presence_notify_online" : @"msgs_presence_notify_offline"]) {
            sAnnounced[pk] = @(isActive);
            return;
        }
        if (!SPKPresenceMayAnnounce([NSString stringWithFormat:@"%d:%@", isActive, pk], kSPKPresenceCooldown))
            return;
        sAnnounced[pk] = @(isActive);
        if (isActive)
            SPKPresenceAnnounce(kSPKNotificationPresenceOnline, @"circle_check", pk, @"is online", nil);
        else
            SPKPresenceAnnounce(kSPKNotificationPresenceOffline, @"circle_xmark", pk, @"went offline", nil);
    });
}

#pragma mark - Typing

void SPKPresenceHandleTyping(NSDictionary<NSString *, NSDictionary *> *typing) {
    if (!SPKPresenceNotificationsEnabled() || ![SPKUtils getBoolPref:@"msgs_presence_notify_typing"])
        return;

    dispatch_async(SPKPresenceQueue(), ^{
        // Whoever is no longer there has stopped, so their next message counts again.
        [sTyping intersectSet:[NSSet setWithArray:typing.allKeys]];
        [typing enumerateKeysAndObjectsUsingBlock:^(NSString *key, NSDictionary *event, __unused BOOL *stop) {
            NSString *pk = event[@"pk"];
            if (!SPKPresenceIsTracked(pk) || [sTyping containsObject:key])
                return;
            [sTyping addObject:key];
            if (-[event[@"sentDate"] timeIntervalSinceNow] > kSPKPresenceTypingMaxAge)
                return;
            if (SPKPresenceMayAnnounce([@"typing:" stringByAppendingString:key], kSPKPresenceCooldown))
                SPKPresenceAnnounce(kSPKNotificationPresenceTyping, @"keyboard", pk, @"is typing", event[@"threadId"]);
        }];
    });
}

#pragma mark - Read

// Message numbers grow with time. Any other form is only compared for equality.
static NSComparisonResult SPKPresenceCompareMessages(NSString *left, NSString *right) {
    NSCharacterSet *notDigits = NSCharacterSet.decimalDigitCharacterSet.invertedSet;
    if ([left isEqualToString:right])
        return NSOrderedSame;
    if ([left rangeOfCharacterFromSet:notDigits].location != NSNotFound || [right rangeOfCharacterFromSet:notDigits].location != NSNotFound)
        return NSOrderedDescending;
    if (left.length != right.length)
        return left.length < right.length ? NSOrderedAscending : NSOrderedDescending;
    return [left compare:right options:NSLiteralSearch];
}

static NSString *SPKPresenceMessageID(id message, NSString *senderPK) {
    if (![SPKStringFromValue(SPKPresenceValue(message, @"metadata.senderPk")) isEqualToString:senderPK])
        return nil;
    return SPKStringFromValue(SPKPresenceValue(message, @"metadata.serverId"));
}

// Remembers the messages the account sends, since Instagram may drop them from memory.
static void SPKPresenceNoteOwnMessages(id messageUpdate, NSString *chatKey, NSString *ownerPK) {
    for (NSString *list in @[ @"insertMessages", @"replaceMessages_messages" ]) {
        id messages = SPKPresenceValue(messageUpdate, list);
        if (![messages isKindOfClass:NSArray.class])
            continue;
        for (id message in (NSArray *)messages) {
            NSString *messageID = SPKPresenceMessageID(message, ownerPK);
            if (messageID.length == 0)
                continue;
            NSMutableOrderedSet<NSString *> *known = sOwnMessages[chatKey] ?: [NSMutableOrderedSet orderedSet];
            [known addObject:messageID];
            if (known.count > kSPKPresenceOwnMessagesPerChat)
                [known removeObjectAtIndex:0];
            sOwnMessages[chatKey] = known;
        }
    }
}

// YES when a message of the account sits after `previous`, up to `messageID`.
static BOOL SPKPresenceReadOwnMessage(NSString *threadID, NSString *chatKey, NSString *ownerPK, NSString *previous, NSString *messageID) {
    BOOL (^isRead)(NSString *) = ^BOOL(NSString *candidate) {
        return SPKPresenceCompareMessages(candidate, messageID) != NSOrderedDescending &&
               (!previous || SPKPresenceCompareMessages(candidate, previous) == NSOrderedDescending);
    };
    for (NSString *candidate in sOwnMessages[chatKey]) {
        if (isRead(candidate))
            return YES;
    }
    // Sent before the app was opened: looked up in the chat itself.
    __block id messages = nil;
    dispatch_sync(dispatch_get_main_queue(), ^{
        messages = SPKPresenceValue(SPKPresenceThread(threadID), @"publishedMessageSet.messagesByServerId");
    });
    if (![messages isKindOfClass:NSDictionary.class])
        return NO;
    for (id message in [(NSDictionary *)messages allValues]) {
        NSString *candidate = SPKPresenceMessageID(message, ownerPK);
        if (candidate.length > 0 && isRead(candidate))
            return YES;
    }
    return NO;
}

static void SPKPresenceHandleRead(id change, NSString *threadID, NSString *chatKey, NSString *ownerPK) {
    NSString *readerPK = SPKStringFromValue(SPKPresenceValue(change, @"markSeenThreadWatermark_userPk"));
    NSString *messageID = SPKStringFromValue(SPKPresenceValue(change, @"markSeenThreadWatermark_messageId"));
    if (readerPK.length == 0 || messageID.length == 0)
        return;

    NSString *key = [NSString stringWithFormat:@"%@:%@", chatKey, readerPK];
    NSString *previous = sLastRead[key];
    if (previous && SPKPresenceCompareMessages(messageID, previous) != NSOrderedDescending)
        return;
    sLastRead[key] = messageID;

    // Another account of the app, or someone who is not in the list.
    if (![ownerPK isEqualToString:SPKAccountManager.currentAccountPK] || !SPKPresenceIsTracked(readerPK))
        return;
    if (![SPKUtils getBoolPref:@"msgs_presence_notify_read"])
        return;
    // The first one can be old: Instagram reloads the inbox at launch.
    id seenAt = SPKPresenceValue(change, @"markSeenThreadWatermark_seenAtTimestamp");
    if (!previous && (![seenAt isKindOfClass:NSDate.class] || fabs([seenAt timeIntervalSinceNow]) > kSPKPresenceReadMaxAge))
        return;
    if (SPKPresenceReadOwnMessage(threadID, chatKey, ownerPK, previous, messageID) &&
        SPKPresenceMayAnnounce([@"read:" stringByAppendingString:key], kSPKPresenceReadCooldown))
        SPKPresenceAnnounce(kSPKNotificationPresenceRead, @"eye", readerPK, @"read your message", threadID);
}

void SPKPresenceHandleThreadUpdates(NSArray *updates, NSString *ownerPK) {
    dispatch_async(SPKPresenceQueue(), ^{
        for (id update in updates) {
            NSString *threadID = SPKStringFromValue(SPKPresenceValue(update, @"threadId"));
            id changes = SPKPresenceValue(update, @"threadUpdates");
            if (threadID.length == 0 || ![changes isKindOfClass:NSArray.class])
                continue;
            NSString *chatKey = [NSString stringWithFormat:@"%@:%@", ownerPK, threadID];
            for (id change in (NSArray *)changes) {
                SPKPresenceNoteOwnMessages(SPKPresenceValue(change, @"messageUpdate"), chatKey, ownerPK);
                SPKPresenceHandleRead(SPKPresenceValue(change, @"threadMetadataUpdate"), threadID, chatKey, ownerPK);
            }
        }
    });
}

#pragma mark - Menu of a chat

// The other person of a chat between two.
static NSDictionary *SPKPresencePartner(SPKDirectThreadContext *context) {
    if (!context || context.isGroup)
        return nil;
    NSMutableArray<NSDictionary *> *others = [NSMutableArray array];
    for (NSDictionary *user in context.users) {
        NSString *pk = SPKStringFromValue(user[@"pk"]);
        if (pk.length > 0 && ![pk isEqualToString:SPKAccountManager.currentAccountPK])
            [others addObject:user];
    }
    return others.count == 1 ? others.firstObject : nil;
}

BOOL SPKPresenceAppliesToChat(SPKDirectThreadContext *context) {
    return SPKPresenceAppliesToUser(SPKStringFromValue(SPKPresencePartner(context)[@"pk"]));
}

NSString *SPKPresenceChatActionTitle(SPKDirectThreadContext *context) {
    if (!SPKPresenceNotificationsEnabled() || !SPKPresencePartner(context))
        return nil;
    return SPKPresenceAppliesToChat(context) ? @"Stop activity notifications" : @"Notify me of activity";
}

void SPKPresenceToggleChat(SPKDirectThreadContext *context) {
    NSDictionary *partner = SPKPresencePartner(context);
    if (!partner)
        return;
    BOOL added = SPKPresenceToggleUser(partner);
    dispatch_async(SPKPresenceQueue(), ^{
        SPKPresenceForgetState();
    });
    SPKNotify(kSPKNotificationPresenceUserRule,
              added ? @"Activity notifications on" : @"Activity notifications off",
              SPKDirectHandleNameForThreadContext(context),
              @"user_check",
              SPKNotificationToneSuccess);
}

#pragma mark - List page

@interface SPKPresencePeopleViewController : SPKAutoSaveFilterListViewController
@end

@implementation SPKPresencePeopleViewController

- (instancetype)init {
    if ((self = [super initWithConfig:SPKPresenceFilterConfig()])) {
        self.showsAddButton = YES;
        self.infoText = @"Only these people send activity notifications. The list belongs to the account you are using.";
        self.emptyTitle = @"No one yet";
        self.emptySubtitle = @"Add someone here, or hold the eye button in their chat.";
    }
    return self;
}

- (void)listDidUpdateItemCount:(NSUInteger)count {
    self.title = count > 0 ? SPKPresenceCountText(count) : @"People";
}

- (NSString *)removalDisplayNameForEntry:(NSDictionary *)entry {
    NSString *username = SPKStringFromValue(entry[@"username"]);
    return username.length > 0 ? [@"@" stringByAppendingString:username] : nil;
}

- (NSArray<SPKUserListItem *> *)buildItems {
    NSMutableArray<SPKUserListItem *> *items = [NSMutableArray array];
    for (NSDictionary *entry in SPKAutoSaveFilterList(self.config)) {
        NSString *username = SPKStringFromValue(entry[@"username"]);
        NSString *fullName = SPKStringFromValue(entry[@"fullName"]);
        NSString *picture = SPKStringFromValue(entry[@"profilePicUrl"]);

        SPKUserListItem *item = [SPKUserListItem new];
        item.pk = SPKStringFromValue(entry[@"pk"]);
        item.title = username.length > 0 ? [@"@" stringByAppendingString:username] : @"Unknown user";
        item.subtitle = fullName.length > 0 ? fullName : nil;
        item.avatarURLString = picture.length > 0 ? picture : spkDirectUserResolverProfilePicURLStringForPK(item.pk);
        item.representedObject = entry;
        [items addObject:item];
    }
    return items;
}

- (void)presentError:(NSString *)message {
    [SPKDialog presentFromController:self
                               title:@"Could not add this person"
                             message:message
                             actions:@[ [SPKDialogAction actionWithTitle:@"OK" style:SPKDialogActionStyleCancel handler:nil] ]];
}

- (void)didTapAdd {
    __weak typeof(self) weakSelf = self;
    [SPKDialog presentTextInputFromController:self
                                        title:@"Add user"
                                      message:@"Enter the Instagram username of the person."
                                  placeholder:@"username"
                                  initialText:nil
                              autocapitalized:NO
                                 confirmTitle:@"Add"
                                  cancelTitle:@"Cancel"
                                 confirmStyle:SPKDialogActionStyleDefault
                                 confirmBlock:^(NSString *text) {
                                     [weakSelf addUsername:text];
                                 }
                                  cancelBlock:nil];
}

// Instagram gives the number of the account, which is what its updates carry.
- (void)addUsername:(NSString *)rawUsername {
    NSString *username = [SPKUtils usernameFromUserInput:rawUsername];
    if (username.length == 0) {
        [self presentError:@"Invalid username"];
        return;
    }
    __weak typeof(self) weakSelf = self;
    [SPKInstagramAPI resolveUserForUsername:username
                                 completion:^(NSDictionary *user, NSError *error) {
                                     NSString *pk = [user isKindOfClass:NSDictionary.class] ? SPKStringFromValue(user[@"pk"] ?: user[@"id"]) : nil;
                                     if (error || pk.length == 0) {
                                         [weakSelf presentError:[NSString stringWithFormat:@"User '%@' was not found.", username]];
                                         return;
                                     }
                                     if (SPKPresenceAppliesToUser(pk))
                                         return;
                                     NSString *foundName = SPKStringFromValue(user[@"username"]) ?: username;
                                     SPKPresenceToggleUser(@{
                                         @"pk" : pk,
                                         @"username" : foundName,
                                         @"fullName" : SPKStringFromValue(user[@"full_name"]) ?: @"",
                                         @"profilePicUrl" : SPKStringFromValue(user[@"profile_pic_url"]) ?: @"",
                                     });
                                     SPKNotify(kSPKNotificationPresenceUserRule,
                                               [NSString stringWithFormat:@"Added @%@", foundName],
                                               @"Activity notifications",
                                               @"user_follow",
                                               SPKNotificationToneSuccess);
                                     [weakSelf reloadItems];
                                 }];
}

@end

UIViewController *SPKPresenceListViewController(void) {
    return [SPKPresencePeopleViewController new];
}
