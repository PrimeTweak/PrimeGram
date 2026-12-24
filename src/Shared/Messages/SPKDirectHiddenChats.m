#import "SPKDirectHiddenChats.h"

#import "../../AssetUtils.h"
#import "../../InstagramHeaders.h"
#import "../../Shared/UI/SPKNotificationCenter.h"
#import "../../Shared/UI/SPKUserListViewController.h"
#import "../../Utils.h"
#import "SPKDirectAddThreadPrompt.h"
#import "SPKDirectHiddenChatsLockManager.h"
#import "SPKDirectUserResolver.h"

#import "../../Networking/SPKInstagramAPI.h"

#import "../Gallery/SPKGalleryLockViewController.h"

NSNotificationName const SPKDirectHiddenChatsDidChangeNotification = @"SPKDirectHiddenChatsDidChangeNotification";

static NSString *const kSPKHiddenChatsListKey = @"msgs_hidden_chats_list";

// The list, in memory. Read again when the account changes.
static NSArray<NSDictionary *> *SPKHiddenChatsCache;
static NSSet<NSString *> *SPKHiddenChatIdsCache;
static NSString *SPKHiddenChatsCachedKey;
static BOOL SPKHiddenChatsRevealed = NO;

#pragma mark - Value helpers

static NSString *SPKHiddenChatsString(id value) {
    if ([value isKindOfClass:[NSString class]])
        return (NSString *)value;
    if ([value isKindOfClass:[NSNumber class]])
        return [(NSNumber *)value stringValue];
    return nil;
}

static NSArray<NSString *> *SPKHiddenChatsUserPKs(NSArray *users) {
    if (![users isKindOfClass:[NSArray class]])
        return @[];
    NSMutableArray<NSString *> *pks = [NSMutableArray array];
    for (id user in users) {
        NSString *pk = [user isKindOfClass:[NSDictionary class]] ? SPKHiddenChatsString(((NSDictionary *)user)[@"pk"]) : nil;
        if (pk.length > 0 && ![pks containsObject:pk])
            [pks addObject:pk];
    }
    return [pks sortedArrayUsingSelector:@selector(compare:)];
}

BOOL SPKDirectHiddenChatsEnabled(void) {
    return [SPKUtils getBoolPref:@"msgs_hidden_chats"];
}

#pragma mark - Store

static NSArray<NSDictionary *> *SPKHiddenChatListFromRawValue(id rawStored) {
    NSArray *stored = [rawStored isKindOfClass:[NSArray class]] ? rawStored : nil;
    NSMutableArray<NSDictionary *> *threads = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];

    for (id value in stored ?: @[]) {
        NSDictionary *dict = [value isKindOfClass:[NSDictionary class]] ? value : nil;
        NSString *threadId = SPKHiddenChatsString(dict[@"threadId"]);
        if (threadId.length == 0 || [seen containsObject:threadId])
            continue;
        [seen addObject:threadId];

        NSMutableDictionary *entry = [NSMutableDictionary dictionary];
        entry[@"threadId"] = threadId;
        entry[@"threadName"] = SPKHiddenChatsString(dict[@"threadName"]) ?: @"";
        entry[@"isGroup"] = @([dict[@"isGroup"] respondsToSelector:@selector(boolValue)] ? [dict[@"isGroup"] boolValue] : NO);
        entry[@"users"] = [dict[@"users"] isKindOfClass:[NSArray class]] ? dict[@"users"] : @[];
        if (dict[@"addedAt"])
            entry[@"addedAt"] = dict[@"addedAt"];
        NSString *groupPhotoUrl = SPKHiddenChatsString(dict[@"groupPhotoUrl"]);
        if (groupPhotoUrl.length)
            entry[@"groupPhotoUrl"] = groupPhotoUrl;
        // Remembers what was muted here, so a chat muted before stays muted. Messages and calls
        // are apart.
        for (NSString *flagKey in @[ @"spk_muted", @"spk_muted_calls" ]) {
            if ([dict[flagKey] respondsToSelector:@selector(boolValue)] && [dict[flagKey] boolValue])
                entry[flagKey] = @(YES);
        }
        [threads addObject:entry.copy];
    }

    return threads.copy;
}

static void SPKHiddenChatsUpdateCaches(NSArray<NSDictionary *> *threads) {
    SPKHiddenChatsCache = [threads copy] ?: @[];
    NSMutableSet<NSString *> *threadIds = [NSMutableSet set];
    for (NSDictionary *entry in SPKHiddenChatsCache) {
        NSString *threadId = SPKHiddenChatsString(entry[@"threadId"]);
        if (threadId.length > 0)
            [threadIds addObject:threadId];
    }
    SPKHiddenChatIdsCache = threadIds.copy;
}

NSArray<NSDictionary *> *SPKDirectHiddenChatList(void) {
    NSString *effectiveKey = SPKEffectivePreferenceKey(kSPKHiddenChatsListKey);
    if (!SPKHiddenChatsCache || ![effectiveKey isEqualToString:SPKHiddenChatsCachedKey]) {
        SPKHiddenChatsCachedKey = effectiveKey;
        SPKHiddenChatsUpdateCaches(SPKHiddenChatListFromRawValue(SPKPreferenceObjectForKey(kSPKHiddenChatsListKey)));
    }
    return SPKHiddenChatsCache;
}

NSUInteger SPKDirectHiddenChatCount(void) {
    return SPKDirectHiddenChatList().count;
}

static void SPKHiddenChatSetList(NSArray<NSDictionary *> *threads) {
    NSArray *normalized = SPKHiddenChatListFromRawValue(threads);
    SPKPreferenceSetObject(normalized, kSPKHiddenChatsListKey);
    SPKHiddenChatsCachedKey = SPKEffectivePreferenceKey(kSPKHiddenChatsListKey);
    SPKHiddenChatsUpdateCaches(normalized);
    [[NSNotificationCenter defaultCenter] postNotificationName:SPKDirectHiddenChatsDidChangeNotification object:nil];
}

BOOL SPKDirectHiddenChatListContainsThreadId(NSString *threadId) {
    NSString *normalized = SPKHiddenChatsString(threadId);
    if (normalized.length == 0)
        return NO;
    // The list of the current account.
    (void)SPKDirectHiddenChatList();
    return [SPKHiddenChatIdsCache containsObject:normalized];
}

BOOL SPKDirectHiddenChatListContainsParticipants(NSArray<NSString *> *userPKs, BOOL isGroup) {
    if (userPKs.count == 0)
        return NO;
    NSArray<NSString *> *sorted = [userPKs sortedArrayUsingSelector:@selector(compare:)];
    for (NSDictionary *entry in SPKDirectHiddenChatList()) {
        if ([entry[@"isGroup"] boolValue] != isGroup)
            continue;
        NSArray<NSString *> *storedPKs = SPKHiddenChatsUserPKs(entry[@"users"]);
        if (storedPKs.count > 0 && [storedPKs isEqualToArray:sorted])
            return YES;
    }
    return NO;
}

BOOL SPKDirectHiddenChatListContainsContext(SPKDirectThreadContext *context) {
    if (!context)
        return NO;
    if (SPKDirectHiddenChatListContainsThreadId(context.threadId))
        return YES;
    // The number of a chat can change, not its people.
    return SPKDirectHiddenChatListContainsParticipants(SPKHiddenChatsUserPKs(context.users), context.isGroup);
}

#pragma mark - Native mute

// Notifications come from Instagram's servers, so the chat is muted there: messages and calls.

static NSString *const kSPKHiddenChatsMutedFlagKey = @"spk_muted";
static NSString *const kSPKHiddenChatsCallsMutedFlagKey = @"spk_muted_calls";

static BOOL SPKHiddenChatsNativeMuteEnabled(void) {
    return SPKDirectHiddenChatsEnabled() && [SPKUtils getBoolPref:@"msgs_hidden_chats_mute_notifications"];
}

// Remembers which of the two was muted here.
static void SPKHiddenChatsSetMutedFlag(NSString *threadId, NSString *flagKey, BOOL muted) {
    NSMutableArray<NSDictionary *> *threads = [SPKDirectHiddenChatList() mutableCopy];
    for (NSUInteger index = 0; index < threads.count; index++) {
        if (![threads[index][@"threadId"] isEqualToString:threadId])
            continue;
        if ([threads[index][flagKey] boolValue] == muted)
            return;
        NSMutableDictionary *entry = [threads[index] mutableCopy];
        if (muted)
            entry[flagKey] = @(YES);
        else
            [entry removeObjectForKey:flagKey];
        threads[index] = entry.copy;
        SPKHiddenChatSetList(threads);
        return;
    }
}

static BOOL SPKHiddenChatsRequestSucceeded(NSDictionary *response, NSError *error) {
    if (error)
        return NO;
    id status = response[@"status"];
    return ![status isKindOfClass:[NSString class]] || ![(NSString *)status isEqualToString:@"fail"];
}

static void SPKHiddenChatsUnmuteThreadId(NSString *threadId, BOOL messages, BOOL calls) {
    if (threadId.length == 0)
        return;
    if (messages)
        [SPKInstagramAPI setThreadMuted:NO
                               threadId:threadId
                             completion:^(NSDictionary *response, NSError *error) {
                             }];
    if (calls)
        [SPKInstagramAPI setThreadCallsMuted:NO
                                    threadId:threadId
                                  completion:^(NSDictionary *response, NSError *error) {
                                  }];
}

// The answer is always "OK", so it is checked.
static void SPKHiddenChatsMuteCallsThreadId(NSString *threadId) {
    [SPKInstagramAPI
        setThreadCallsMuted:YES
                   threadId:threadId
                 completion:^(NSDictionary *response, NSError *callError) {
                     if (!SPKHiddenChatsRequestSucceeded(response, callError)) {
                         return;
                     }
                     [SPKInstagramAPI fetchThreadMuteStateForThreadId:threadId
                                                           completion:^(NSNumber *recheckedMessages, NSNumber *recheckedCalls, NSError *recheckError) {
                                                               BOOL applied = recheckedCalls != nil && recheckedCalls.boolValue;
                                                               if (applied)
                                                                   SPKHiddenChatsSetMutedFlag(threadId, kSPKHiddenChatsCallsMutedFlagKey, YES);
                                                           }];
                 }];
}

static void SPKHiddenChatsMuteThreadId(NSString *threadId) {
    if (threadId.length == 0 || !SPKHiddenChatsNativeMuteEnabled())
        return;
    [SPKInstagramAPI
        fetchThreadMuteStateForThreadId:threadId
                             completion:^(NSNumber *messagesMuted, NSNumber *callsMuted, NSError *error) {
                                 // Already muted before: left as it is.
                                 if (!(messagesMuted != nil && messagesMuted.boolValue)) {
                                     [SPKInstagramAPI
                                         setThreadMuted:YES
                                               threadId:threadId
                                             completion:^(NSDictionary *response, NSError *muteError) {
                                                 if (!SPKHiddenChatsRequestSucceeded(response, muteError)) {
                                                     // Says that notifications will still come.
                                                     SPKNotify(kSPKNotificationDirectHiddenChat,
                                                               @"Could not mute this chat",
                                                               @"It is hidden, but its notifications still arrive",
                                                               @"error_filled",
                                                               SPKNotificationToneError);
                                                     return;
                                                 }
                                                 SPKHiddenChatsSetMutedFlag(threadId, kSPKHiddenChatsMutedFlagKey, YES);
                                             }];
                                 }

                                 if (callsMuted != nil && callsMuted.boolValue)
                                     return;
                                 // A call rings too.
                                 SPKHiddenChatsMuteCallsThreadId(threadId);
                             }];
}

BOOL SPKDirectHiddenChatsSuppressesNotification(NSString *threadId, NSString *userPK) {
    // With the mute, "typing" messages stay silent too.
    if (!SPKHiddenChatsNativeMuteEnabled() || SPKDirectHiddenChatsRevealed())
        return NO;
    if (SPKDirectHiddenChatListContainsThreadId(threadId))
        return YES;
    NSString *pk = SPKHiddenChatsString(userPK);
    // A person of a hidden group keeps their own notifications.
    return pk.length > 0 && SPKDirectHiddenChatListContainsParticipants(@[ pk ], NO);
}

void SPKDirectHiddenChatsSyncNativeMute(BOOL mute) {
    for (NSDictionary *entry in SPKDirectHiddenChatList()) {
        NSString *threadId = SPKHiddenChatsString(entry[@"threadId"]);
        if (threadId.length == 0)
            continue;
        if (mute) {
            SPKHiddenChatsMuteThreadId(threadId);
            continue;
        }
        BOOL messages = [entry[kSPKHiddenChatsMutedFlagKey] boolValue];
        BOOL calls = [entry[kSPKHiddenChatsCallsMutedFlagKey] boolValue];
        if (!messages && !calls)
            continue;
        SPKHiddenChatsUnmuteThreadId(threadId, messages, calls);
        SPKHiddenChatsSetMutedFlag(threadId, kSPKHiddenChatsMutedFlagKey, NO);
        SPKHiddenChatsSetMutedFlag(threadId, kSPKHiddenChatsCallsMutedFlagKey, NO);
    }
}

// Hides a chat, from the menu or from the list.
static void SPKHiddenChatsHideThreadEntry(NSDictionary *entry) {
    NSString *threadId = SPKHiddenChatsString(entry[@"threadId"]);
    if (threadId.length == 0)
        return;

    NSMutableArray<NSDictionary *> *threads = [SPKDirectHiddenChatList() mutableCopy];
    NSMutableDictionary *merged = [entry mutableCopy];
    merged[@"addedAt"] = @([[NSDate date] timeIntervalSince1970]);

    NSInteger existingIndex = -1;
    for (NSInteger idx = 0; idx < (NSInteger)threads.count; idx++) {
        if ([threads[idx][@"threadId"] isEqualToString:threadId]) {
            existingIndex = idx;
            break;
        }
    }
    if (existingIndex >= 0) {
        threads[existingIndex] = merged.copy;
    } else {
        [threads addObject:merged.copy];
    }
    SPKHiddenChatSetList(threads);
    SPKHiddenChatsMuteThreadId(threadId);
}

void SPKDirectHideThreadWithContext(SPKDirectThreadContext *context) {
    NSDictionary *entry = SPKDirectThreadEntryFromContext(context);
    if (SPKHiddenChatsString(entry[@"threadId"]).length == 0) {
        return;
    }
    SPKHiddenChatsHideThreadEntry(entry);
}

void SPKDirectUnhideThreadId(NSString *threadId) {
    NSString *normalized = SPKHiddenChatsString(threadId);
    if (normalized.length == 0)
        return;
    NSMutableArray<NSDictionary *> *threads = [SPKDirectHiddenChatList() mutableCopy];
    BOOL restoresMessageMute = NO;
    BOOL restoresCallMute = NO;
    for (NSDictionary *entry in threads) {
        if (![entry[@"threadId"] isEqualToString:normalized])
            continue;
        restoresMessageMute = [entry[kSPKHiddenChatsMutedFlagKey] boolValue];
        restoresCallMute = [entry[kSPKHiddenChatsCallsMutedFlagKey] boolValue];
    }
    [threads filterUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSDictionary *entry, NSDictionary *bindings) {
                 return ![entry[@"threadId"] isEqualToString:normalized];
             }]];
    SPKHiddenChatSetList(threads);
    if (restoresMessageMute || restoresCallMute)
        SPKHiddenChatsUnmuteThreadId(normalized, restoresMessageMute, restoresCallMute);
}

#pragma mark - Reveal state

SPKDirectHiddenChatsRevealReset SPKDirectHiddenChatsRevealResetMode(void) {
    NSString *mode = [SPKUtils getStringPref:@"msgs_hidden_chats_reveal_reset"];
    if ([mode isEqualToString:@"background"])
        return SPKDirectHiddenChatsRevealResetBackgrounded;
    if ([mode isEqualToString:@"never"])
        return SPKDirectHiddenChatsRevealResetNever;
    return SPKDirectHiddenChatsRevealResetLeavingInbox;
}

BOOL SPKDirectHiddenChatsRevealed(void) {
    return SPKHiddenChatsRevealed;
}

void SPKDirectSetHiddenChatsRevealed(BOOL revealed) {
    if (SPKHiddenChatsRevealed == revealed)
        return;
    SPKHiddenChatsRevealed = revealed;
    if (!revealed) {
        // Hidden again: the lock too.
        [[SPKDirectHiddenChatsLockManager sharedManager] lockContent];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:SPKDirectHiddenChatsDidChangeNotification object:nil];
}

void SPKDirectHiddenChatsNoteLeftInbox(void) {
    if (SPKDirectHiddenChatsRevealResetMode() == SPKDirectHiddenChatsRevealResetLeavingInbox)
        SPKDirectSetHiddenChatsRevealed(NO);
}

void SPKDirectHiddenChatsNoteBackgrounded(void) {
    // Leaving the app hides them, unless the choice is "never".
    if (SPKDirectHiddenChatsRevealResetMode() != SPKDirectHiddenChatsRevealResetNever)
        SPKDirectSetHiddenChatsRevealed(NO);
}

BOOL SPKDirectHiddenChatsShouldFilterInbox(void) {
    if (!SPKDirectHiddenChatsEnabled() || SPKHiddenChatsRevealed)
        return NO;
    return SPKDirectHiddenChatCount() > 0;
}

#pragma mark - Menu action

NSString *SPKDirectHiddenChatsMenuActionTitle(SPKDirectThreadContext *context) {
    if (context.threadId.length == 0)
        return nil;
    return SPKDirectHiddenChatListContainsContext(context)
               ? @"Unhide chat"
               : @"Hide chat";
}

static void SPKHiddenChatsNotifyToggle(SPKDirectThreadContext *context, BOOL hidden) {
    NSString *name = SPKDirectHandleNameForThreadContext(context) ?: @"Unknown chat";
    SPKNotify(kSPKNotificationDirectHiddenChat,
              hidden ? [NSString stringWithFormat:@"Hid %@", name]
                     : [NSString stringWithFormat:@"Unhid %@", name],
              hidden ? @"Hold the inbox title to reveal" : nil,
              hidden ? @"messages_off" : @"messages",
              SPKNotificationToneInfo);
}

void SPKDirectHiddenChatsToggleThread(SPKDirectThreadContext *context) {
    if (context.threadId.length == 0) {
        return;
    }

    // Asks both ways, since it can be a mistake.
    BOOL hidden = SPKDirectHiddenChatListContainsContext(context);
    NSString *name = SPKDirectHandleNameForThreadContext(context) ?: @"Unknown chat";
    NSString *threadId = context.threadId;

    void (^toggle)(void) = ^{
        if (hidden)
            SPKDirectUnhideThreadId(threadId);
        else
            SPKDirectHideThreadWithContext(context);
        SPKHiddenChatsNotifyToggle(context, !hidden);
    };

    NSString *title = hidden ? @"Unhide this chat" : @"Hide this chat";
    NSString *format = hidden ? @"%@ will show in your inbox again, even when your hidden chats are concealed."
                              : @"%@ will be removed from your inbox until you reveal your hidden chats.";
    [SPKUtils showConfirmation:toggle title:title message:[NSString stringWithFormat:format, name]];
}

#pragma mark - Hidden chats list

@interface SPKDirectHiddenChatsViewController : SPKUserListViewController
@property (nonatomic, assign) BOOL spk_locked;
@property (nonatomic, assign) BOOL spk_promptShown;
@end

@implementation SPKDirectHiddenChatsViewController

- (instancetype)init {
    if ((self = [super init])) {
        self.title = @"Hidden chats";
        self.infoText = @"Hidden chats stay out of your inbox. Long-press the inbox title to show them for a while, add one with +, or swipe a row to unhide it.";
        self.showsAddButton = YES;
        // The list has the same lock. Nothing shows before.
        _spk_locked = [[SPKDirectHiddenChatsLockManager sharedManager] requiresAuthentication];
        [self spk_applyEmptyState];
    }
    return self;
}

/// Locks again when the list closes for good.
- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if (!self.isMovingFromParentViewController && !self.isBeingDismissed)
        return;
    if (SPKDirectHiddenChatsRevealed())
        return;
    [[SPKDirectHiddenChatsLockManager sharedManager] lockContent];
}

- (void)spk_applyEmptyState {
    self.emptyTitle = self.spk_locked ? @"Locked"
                                      : @"No hidden chats yet";
    self.emptySubtitle = self.spk_locked ? @"Authenticate to see your hidden chats."
                                         : @"Long-press a chat in your inbox and choose Hide chat.";
}

/// The lock can have been opened just before.
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (!self.spk_locked || [[SPKDirectHiddenChatsLockManager sharedManager] requiresAuthentication])
        return;
    self.spk_locked = NO;
    [self spk_applyEmptyState];
    [self reloadItems];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (!self.spk_locked || self.spk_promptShown)
        return;
    self.spk_promptShown = YES;
    __weak __typeof(self) weakSelf = self;
    SPKDirectHiddenChatsAuthenticate(self, ^(BOOL granted) {
        __strong __typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf)
            return;
        if (!granted) {
            // Cancelled: leaves the page.
            if (strongSelf.navigationController.viewControllers.firstObject != strongSelf)
                [strongSelf.navigationController popViewControllerAnimated:YES];
            else
                [strongSelf dismissViewControllerAnimated:YES completion:nil];
            return;
        }
        strongSelf.spk_locked = NO;
        [strongSelf spk_applyEmptyState];
        [strongSelf reloadItems];
    });
}

- (NSString *)displayNameForEntry:(NSDictionary *)entry {
    return SPKDirectDisplayNameForThreadEntry(entry) ?: @"Unknown chat";
}

- (NSString *)handleNameForEntry:(NSDictionary *)entry {
    return SPKDirectHandleNameForThreadEntry(entry) ?: [self displayNameForEntry:entry];
}

- (NSArray<SPKUserListItem *> *)buildItems {
    if (self.spk_locked)
        return @[];
    NSArray<NSDictionary *> *threads = [SPKDirectHiddenChatList() sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        NSNumber *aAdded = [a[@"addedAt"] respondsToSelector:@selector(compare:)] ? a[@"addedAt"] : @0;
        NSNumber *bAdded = [b[@"addedAt"] respondsToSelector:@selector(compare:)] ? b[@"addedAt"] : @0;
        return [bAdded compare:aAdded];
    }];

    NSMutableArray<SPKUserListItem *> *items = [NSMutableArray array];
    for (NSDictionary *entry in threads) {
        SPKUserListItem *item = [SPKUserListItem new];
        item.representedObject = entry;

        if ([entry[@"isGroup"] boolValue]) {
            item.isGroup = YES;
            item.title = [self displayNameForEntry:entry];
            item.subtitle = SPKDirectParticipantSubtitleForThreadEntry(entry);
            NSString *threadId = [entry[@"threadId"] isKindOfClass:[NSString class]] ? entry[@"threadId"] : nil;
            NSString *groupPhotoUrl = [entry[@"groupPhotoUrl"] isKindOfClass:[NSString class]] ? entry[@"groupPhotoUrl"] : nil;
            // The same picture as in the other lists.
            if (threadId.length)
                item.pk = [@"grp_" stringByAppendingString:threadId];
            item.avatarURLString = groupPhotoUrl;
        } else {
            NSArray *users = [entry[@"users"] isKindOfClass:[NSArray class]] ? entry[@"users"] : @[];
            NSString *pk = nil, *username = nil, *fullName = nil, *profilePicUrl = nil;
            for (NSDictionary *user in users) {
                if (!pk.length && [user[@"pk"] isKindOfClass:[NSString class]])
                    pk = user[@"pk"];
                if (!username.length && [user[@"username"] isKindOfClass:[NSString class]])
                    username = user[@"username"];
                if (!fullName.length && [user[@"fullName"] isKindOfClass:[NSString class]])
                    fullName = user[@"fullName"];
                if (!profilePicUrl.length && [user[@"profilePicUrl"] isKindOfClass:[NSString class]])
                    profilePicUrl = user[@"profilePicUrl"];
                if (pk.length && username.length && fullName.length && profilePicUrl.length)
                    break;
            }
            if (!profilePicUrl.length && pk.length)
                profilePicUrl = spkDirectUserResolverProfilePicURLStringForPK(pk);
            item.title = username.length ? [@"@" stringByAppendingString:username] : [self displayNameForEntry:entry];
            item.subtitle = username.length ? (fullName.length ? fullName : nil) : nil;
            item.pk = pk;
            item.avatarURLString = profilePicUrl;
        }
        [items addObject:item];
    }
    return items;
}

- (void)listDidUpdateItemCount:(NSUInteger)count {
    if (self.spk_locked) {
        self.title = @"Hidden chats";
        return;
    }
    self.title = count > 0 ? [NSString stringWithFormat:@"%lu hidden", (unsigned long)count] : @"Hidden chats";
}

- (void)didSelectItem:(SPKUserListItem *)item {
    SPKDirectOpenProfileForThreadEntry(item.representedObject);
}

- (void)didTapAdd {
    SPKDirectAddThreadPromptCopy *copy = [SPKDirectAddThreadPromptCopy new];
    copy.promptTitle = @"Hide a chat";
    copy.promptMessage = @"Enter an Instagram username. Group chats can only be hidden from the inbox.";
    copy.confirmTitle = @"Hide this chat";
    copy.errorTitle = @"Unable to hide chat";
    copy.userNotFoundFormat = @"No account found for %@.";
    copy.noThreadFormat = @"You have no chat with %@ yet.";
    copy.unresolvedUserText = @"Could not resolve that account's Instagram ID.";

    __weak __typeof(self) weakSelf = self;
    SPKDirectPresentAddThreadPrompt(self, copy, ^(NSDictionary *entry, NSString *username) {
        NSString *threadId = SPKHiddenChatsString(entry[@"threadId"]);
        if (SPKDirectHiddenChatListContainsThreadId(threadId)) {
            SPKNotify(kSPKNotificationDirectHiddenChat,
                      [NSString stringWithFormat:@"%@ is already hidden",
                                                 [@"@" stringByAppendingString:username]],
                      nil,
                      @"messages_off",
                      SPKNotificationToneInfo);
            return;
        }
        SPKHiddenChatsHideThreadEntry(entry);
        SPKNotify(kSPKNotificationDirectHiddenChat,
                  [NSString stringWithFormat:@"Hid %@", [@"@" stringByAppendingString:username]],
                  @"Hold the inbox title to reveal",
                  @"messages_off",
                  SPKNotificationToneInfo);
        [weakSelf reloadItems];
    });
}

- (void)didDeleteItem:(SPKUserListItem *)item {
    NSDictionary *entry = item.representedObject;
    NSString *threadId = [entry[@"threadId"] isKindOfClass:[NSString class]] ? entry[@"threadId"] : nil;
    if (threadId.length == 0)
        return;
    NSString *name = [self handleNameForEntry:entry];
    SPKDirectUnhideThreadId(threadId);
    SPKNotify(kSPKNotificationDirectHiddenChat,
              [NSString stringWithFormat:@"Unhid %@", name],
              nil,
              @"messages",
              SPKNotificationToneInfo);
    [self reloadItems];
}

@end

void SPKDirectHiddenChatsAuthenticate(UIViewController *presenter, void (^completion)(BOOL granted)) {
    if (!completion)
        return;
    SPKDirectHiddenChatsLockManager *manager = [SPKDirectHiddenChatsLockManager sharedManager];
    if (![manager requiresAuthentication]) {
        completion(YES);
        return;
    }
    UIViewController *host = presenter ?: topMostController();
    if (!host) {
        completion(NO);
        return;
    }
    // Face ID first, then the code.
    [SPKGalleryLockViewController presentUnlockForManager:manager
                                       fromViewController:host
                                               completion:^(BOOL success) {
                                                   completion(success);
                                               }];
}

UIViewController *SPKDirectHiddenChatsListViewController(void) {
    return [SPKDirectHiddenChatsViewController new];
}
