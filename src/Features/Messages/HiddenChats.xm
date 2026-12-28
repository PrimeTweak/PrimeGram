#import <UIKit/UIKit.h>
#import <UserNotifications/UserNotifications.h>
#import <objc/runtime.h>
#import <substrate.h>


#import "../../AssetUtils.h"
#import "../../InstagramHeaders.h"
#import "../../Shared/Messages/SPKDirectHiddenChats.h"
#import "../../Shared/Messages/SPKDirectHiddenChatsLockManager.h"
#import "../../Shared/Messages/SPKDirectInboxMenu.h"
#import "../../Shared/Messages/SPKDirectSeenContext.h"
#import "../../Utils.h"

// Hidden chats leave the inbox until its title is held. The search still finds them.


// The inbox on screen, updated when a chat is hidden or shown.
static __weak UIViewController *SPKHiddenChatsVisibleInbox;

// The unread chats among the hidden ones, taken off the badge.
static NSUInteger SPKHiddenChatsUnreadCount = 0;

// Changes with each update, so an inbox behind another screen refreshes when it comes back.
static NSUInteger SPKHiddenChatsGeneration = 0;
static NSUInteger SPKHiddenChatsRenderedGeneration = 0;

#pragma mark - Inbox list filtering

static BOOL SPKHiddenChatsViewModelIsThreadCell(id viewModel) {
    if (!viewModel)
        return NO;
    // A chat is recognized by having a number.
    return [viewModel respondsToSelector:@selector(threadId)];
}

static BOOL SPKHiddenChatsViewModelIsUnread(id viewModel) {
    if ([viewModel respondsToSelector:@selector(isUnseen)] &&
        ((BOOL (*)(id, SEL))objc_msgSend)(viewModel, @selector(isUnseen)))
        return YES;
    if ([viewModel respondsToSelector:@selector(hasUnseenMessages)])
        return ((BOOL (*)(id, SEL))objc_msgSend)(viewModel, @selector(hasUnseenMessages));
    return NO;
}

/// The number first, then the people, which takes longer.
static BOOL SPKHiddenChatsViewModelIsHidden(id viewModel) {
    NSString *threadId = nil;
    @try {
        threadId = ((NSString *(*)(id, SEL))objc_msgSend)(viewModel, @selector(threadId));
    } @catch (__unused NSException *exception) {
        threadId = nil;
    }
    if ([threadId isKindOfClass:[NSString class]] && SPKDirectHiddenChatListContainsThreadId(threadId))
        return YES;

    SPKDirectThreadContext *context = SPKDirectThreadContextFromInboxViewModel(viewModel);
    if (context.threadId.length == 0)
        return NO;
    return SPKDirectHiddenChatListContainsContext(context);
}

// The latest message among hidden and visible chats, to know which one has just arrived.
static NSTimeInterval SPKHiddenChatsNewestHiddenActivity;
static NSTimeInterval SPKHiddenChatsNewestVisibleActivity;
static NSUInteger SPKHiddenChatsFilterPassCount;

static NSTimeInterval SPKHiddenChatsViewModelActivity(id viewModel) {
    if (![viewModel respondsToSelector:@selector(mostRecentMessageActivityDate)])
        return 0;
    id date = ((id (*)(id, SEL))objc_msgSend)(viewModel, @selector(mostRecentMessageActivityDate));
    return [date isKindOfClass:[NSDate class]] ? ((NSDate *)date).timeIntervalSinceReferenceDate : 0;
}

static NSArray *SPKHiddenChatsFilterInboxObjects(NSArray *objects) {
    if (![objects isKindOfClass:[NSArray class]] || objects.count == 0)
        return objects;
    if (!SPKDirectHiddenChatsShouldFilterInbox()) {
        // The chats are visible, so the badge counts them.
        SPKHiddenChatsUnreadCount = 0;
        SPKHiddenChatsRenderedGeneration = SPKHiddenChatsGeneration;
        return objects;
    }

    NSMutableArray *filtered = [NSMutableArray arrayWithCapacity:objects.count];
    NSUInteger unread = 0;
    NSTimeInterval newestHidden = 0;
    NSTimeInterval newestVisible = 0;
    for (id object in objects) {
        if (!SPKHiddenChatsViewModelIsThreadCell(object)) {
            [filtered addObject:object];
            continue;
        }
        if (!SPKHiddenChatsViewModelIsHidden(object)) {
            newestVisible = MAX(newestVisible, SPKHiddenChatsViewModelActivity(object));
            [filtered addObject:object];
            continue;
        }
        newestHidden = MAX(newestHidden, SPKHiddenChatsViewModelActivity(object));
        if (SPKHiddenChatsViewModelIsUnread(object))
            unread++;
    }

    SPKHiddenChatsUnreadCount = unread;
    SPKHiddenChatsRenderedGeneration = SPKHiddenChatsGeneration;
    SPKHiddenChatsNewestHiddenActivity = newestHidden;
    SPKHiddenChatsNewestVisibleActivity = newestVisible;
    SPKHiddenChatsFilterPassCount++;
    return filtered.copy;
}

%group SPKHiddenChatsInboxHooks

%hook IGDirectInboxListAdapterDataSource

- (id)objectsForListAdapter:(id)adapter {
    return SPKHiddenChatsFilterInboxObjects(%orig);
}

%end

%end

#pragma mark - Reveal

static void SPKHiddenChatsToggleReveal(void);
static void SPKHiddenChatsToggleShareReveal(UIView *source);
static void SPKHiddenChatsEndShareReveal(void);
static BOOL SPKHiddenChatsShareRevealCoversController(UIViewController *controller);
static void SPKHiddenChatsScheduleShareRevealCheck(void);
static UIViewController *SPKHiddenChatsRecipientListForView(UIView *view);
static BOOL SPKHiddenChatsShareRevealAvailable(void);

@interface SPKHiddenChatsRevealGestureTarget : NSObject <UIGestureRecognizerDelegate>
@end

@implementation SPKHiddenChatsRevealGestureTarget

+ (instancetype)shared {
    static SPKHiddenChatsRevealGestureTarget *shared;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [self new];
    });
    return shared;
}

/// Refreshes a list right away.
+ (void)spk_reloadListForViewController:(UIViewController *)controller {
    if (!controller)
        return;
    id adapter = nil;
    if ([controller respondsToSelector:@selector(listAdapter)])
        adapter = ((id (*)(id, SEL))objc_msgSend)(controller, @selector(listAdapter));
    if (!adapter)
        adapter = [SPKUtils getIvarForObj:controller name:"_listAdapter"];
    if (!adapter)
        adapter = [SPKUtils getIvarForObj:controller name:"listAdapter"];
    SEL performUpdates = @selector(performUpdatesAnimated:completion:);
    if (![adapter respondsToSelector:performUpdates]) {
        return;
    }
    ((void (*)(id, SEL, BOOL, id))objc_msgSend)(adapter, performUpdates, YES, nil);
}

- (void)spk_handleShareRevealLongPress:(UILongPressGestureRecognizer *)recognizer {
    if (recognizer.state != UIGestureRecognizerStateBegan)
        return;
    SPKHiddenChatsToggleShareReveal(recognizer.view);
}

/// Starts only when there is something to show. Otherwise the button works as usual.
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)recognizer {
    return SPKHiddenChatsShareRevealAvailable() && SPKHiddenChatsRecipientListForView(recognizer.view) != nil;
}

@end

/// Shows or hides them, and says so.
static void SPKHiddenChatsToggleReveal(void) {
    if (!SPKDirectHiddenChatsEnabled())
        return;
    if (SPKDirectHiddenChatCount() == 0 && !SPKDirectHiddenChatsRevealed()) {
        // A message rather than nothing, since no chat is hidden.
        SPKNotify(kSPKNotificationDirectHiddenChat,
                  @"No hidden chats",
                  @"Long-press a chat to hide it",
                  @"eye_off",
                  SPKNotificationToneInfo);
        return;
    }

    if (SPKDirectHiddenChatsRevealed()) {
        SPKDirectSetHiddenChatsRevealed(NO);
        SPKNotify(kSPKNotificationDirectHiddenChat,
                  @"Chats hidden again",
                  nil,
                  @"eye_off",
                  SPKNotificationToneInfo);
        return;
    }

    // The lock is asked to show the chats, never to hide them.
    SPKDirectHiddenChatsAuthenticate(SPKHiddenChatsVisibleInbox, ^(BOOL granted) {
        if (!granted)
            return;
        SPKDirectSetHiddenChatsRevealed(YES);
        SPKNotify(kSPKNotificationDirectHiddenChat,
                  @"Showing hidden chats",
                  nil,
                  @"eye",
                  SPKNotificationToneInfo);
    });
}

#pragma mark - Reveal gesture: Instagram's own title long press

// Holding the title of the inbox.
static void (*SPKHiddenChatsOrigTitleLongPress)(id, SEL, id);

static void SPKHiddenChatsTitleLongPress(id self, SEL _cmd, id recognizer) {
    SPKHiddenChatsOrigTitleLongPress(self, _cmd, recognizer);
    if ([recognizer isKindOfClass:[UIGestureRecognizer class]] &&
        ((UIGestureRecognizer *)recognizer).state != UIGestureRecognizerStateBegan)
        return;
    SPKHiddenChatsToggleReveal();
}

static void SPKHiddenChatsInstallTitleLongPressHook(void) {
    Class headerClass = SPKResolveIGClass(@"IGDirectInboxNavigationHeaderView.IGDirectInboxNavigationHeaderView");
    SEL selector = NSSelectorFromString(@"titleLabelLongPressed:");
    if (headerClass && class_getInstanceMethod(headerClass, selector))
        MSHookMessageEx(headerClass, selector, (IMP)SPKHiddenChatsTitleLongPress, (IMP *)&SPKHiddenChatsOrigTitleLongPress);
}

#pragma mark - Inbox lifecycle

static void SPKHiddenChatsNoteInboxAppeared(UIViewController *inbox) {
    SPKHiddenChatsVisibleInbox = inbox;
    if (SPKDirectHiddenChatsEnabled() && SPKHiddenChatsRenderedGeneration != SPKHiddenChatsGeneration)
        [SPKHiddenChatsRevealGestureTarget spk_reloadListForViewController:inbox];
}

/// Opening a chat keeps them visible; leaving the inbox hides them again.
static void SPKHiddenChatsNoteInboxDisappeared(UIViewController *inbox) {
    if (SPKHiddenChatsVisibleInbox == inbox)
        SPKHiddenChatsVisibleInbox = nil;
    UINavigationController *navigation = inbox.navigationController;
    if (navigation && navigation.topViewController != inbox && [navigation.viewControllers containsObject:inbox])
        return;
    SPKDirectHiddenChatsNoteLeftInbox();
}

%group SPKHiddenChatsRevealHooks

%hook IGDirectInboxSwiftViewController

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    SPKHiddenChatsNoteInboxAppeared(self);
}

- (void)viewDidDisappear:(BOOL)animated {
    %orig;
    SPKHiddenChatsNoteInboxDisappeared(self);
}

%end

%end

#pragma mark - Notification suppression

/// YES when a notification is about a hidden chat.
static BOOL SPKHiddenChatsPayloadNamesHiddenThread(id value, NSUInteger depth) {
    if (depth > 3 || !value)
        return NO;

    if ([value isKindOfClass:[NSString class]]) {
        NSString *string = (NSString *)value;
        if (string.length < 8)
            return NO;
        for (NSDictionary *entry in SPKDirectHiddenChatList()) {
            NSString *threadId = [entry[@"threadId"] isKindOfClass:[NSString class]] ? entry[@"threadId"] : nil;
            if (threadId.length >= 8 && [string rangeOfString:threadId].location != NSNotFound)
                return YES;
        }
        return NO;
    }
    if ([value isKindOfClass:[NSDictionary class]]) {
        for (id nested in ((NSDictionary *)value).allValues) {
            if (SPKHiddenChatsPayloadNamesHiddenThread(nested, depth + 1))
                return YES;
        }
        return NO;
    }
    if ([value isKindOfClass:[NSArray class]]) {
        for (id nested in (NSArray *)value) {
            if (SPKHiddenChatsPayloadNamesHiddenThread(nested, depth + 1))
                return YES;
        }
    }
    return NO;
}

static BOOL SPKHiddenChatsShouldSuppressNotification(UNNotificationRequest *request) {
    if (!SPKDirectHiddenChatsEnabled() || ![SPKUtils getBoolPref:@"msgs_hidden_chats_mute_notifications"])
        return NO;
    if (SPKDirectHiddenChatCount() == 0)
        return NO;
    return SPKHiddenChatsPayloadNamesHiddenThread(request.content.userInfo, 0);
}

%group SPKHiddenChatsNotificationHooks

%hook UNUserNotificationCenter

- (void)addNotificationRequest:(UNNotificationRequest *)request withCompletionHandler:(void (^)(NSError *error))completionHandler {
    // The option is checked first, since this can run off the main thread.
    if (!SPKHiddenChatsShouldSuppressNotification(request)) {
        %orig;
        return;
    }

    // Dropped, without an error.
    if (completionHandler)
        completionHandler(nil);
}

%end

%end

#pragma mark - Badge exclusion

static unsigned long long SPKHiddenChatsAdjustedCount(unsigned long long count) {
    if (!SPKDirectHiddenChatsEnabled() || ![SPKUtils getBoolPref:@"msgs_hidden_chats_exclude_badge"])
        return count;
    if (SPKHiddenChatsUnreadCount == 0 || SPKDirectHiddenChatsRevealed())
        return count;
    return count > SPKHiddenChatsUnreadCount ? count - SPKHiddenChatsUnreadCount : 0;
}

%group SPKHiddenChatsBadgeHooks

%hook IGBadgeData

- (unsigned long long)directMessagesServerCalculated {
    return SPKHiddenChatsAdjustedCount(%orig);
}

- (NSNumber *)directMessagesClientCalculated {
    NSNumber *original = %orig;
    if (![original isKindOfClass:[NSNumber class]])
        return original;
    unsigned long long adjusted = SPKHiddenChatsAdjustedCount(original.unsignedLongLongValue);
    return adjusted == original.unsignedLongLongValue ? original : @(adjusted);
}

%end

%end

#pragma mark - Share sheet recipients

// In the share sheet, hidden people are left out of the suggestions. Showing them there lasts
// as long as the sheet.
static BOOL SPKHiddenChatsShareRevealed = NO;

/// Locks again when the share sheet closes, unless the inbox still shows them.
static void SPKHiddenChatsRearmLock(void) {
    if (SPKDirectHiddenChatsRevealed())
        return;
    [[SPKDirectHiddenChatsLockManager sharedManager] lockContent];
}

// The list of people on screen.
static __weak UIViewController *SPKHiddenChatsVisibleRecipientList;

// All of them.
static NSHashTable<UIViewController *> *SPKHiddenChatsVisibleRecipientLists(void) {
    static NSHashTable *lists;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        lists = [NSHashTable weakObjectsHashTable];
    });
    return lists;
}

// The lists where hidden people are shown, to know when the sheet has closed.
static NSHashTable<UIViewController *> *SPKHiddenChatsRevealParticipants(void) {
    static NSHashTable *participants;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        participants = [NSHashTable weakObjectsHashTable];
    });
    return participants;
}

/// The option is read each time.
static BOOL SPKHiddenChatsShareSheetFilterEnabled(void) {
    return SPKDirectHiddenChatsEnabled() && [SPKUtils getBoolPref:@"msgs_hidden_chats_hide_in_share_sheet"];
}

static BOOL SPKHiddenChatsIsRecipientListController(UIViewController *controller) {
    if (!controller)
        return NO;
    for (NSString *name in @[ @"IGDirectRecipientListViewController",
                              @"IGDirectRecipientPickerViewController",
                              @"IGDirectThreadCreationViewController" ]) {
        Class controllerClass = NSClassFromString(name);
        if (controllerClass && [controller isKindOfClass:controllerClass])
            return YES;
    }
    return NO;
}

/// The list a view belongs to.
static UIViewController *SPKHiddenChatsRecipientListForView(UIView *view) {
    UIViewController *controller = [SPKUtils nearestViewControllerForView:view];
    for (NSUInteger depth = 0; controller && depth < 4; depth++, controller = controller.parentViewController) {
        if (SPKHiddenChatsIsRecipientListController(controller))
            return controller;
    }
    return nil;
}

static BOOL SPKHiddenChatsRecipientIsHidden(id recipient) {
    if (![recipient respondsToSelector:@selector(threadID)])
        return NO;
    NSString *threadId = ((NSString *(*)(id, SEL))objc_msgSend)(recipient, @selector(threadID));
    if ([threadId isKindOfClass:[NSString class]] && SPKDirectHiddenChatListContainsThreadId(threadId))
        return YES;

    // Some suggestions have no chat number, so the people are compared.
    if (![recipient respondsToSelector:@selector(users)])
        return NO;
    NSArray *users = ((NSArray *(*)(id, SEL))objc_msgSend)(recipient, @selector(users));
    if (![users isKindOfClass:[NSArray class]] || users.count == 0)
        return NO;
    NSMutableArray<NSString *> *pks = [NSMutableArray arrayWithCapacity:users.count];
    for (id user in users) {
        NSString *pk = [SPKUtils pkFromIGUser:user];
        if (pk.length > 0)
            [pks addObject:pk];
    }
    if (pks.count == 0)
        return NO;
    BOOL isGroup = [recipient respondsToSelector:@selector(isGroupThread)] &&
                   ((BOOL (*)(id, SEL))objc_msgSend)(recipient, @selector(isGroupThread));
    return SPKDirectHiddenChatListContainsParticipants(pks, isGroup);
}

/// The text in the search field.
static const void *kSPKHiddenChatsSearchQueryKey = &kSPKHiddenChatsSearchQueryKey;

/// Given by Instagram, since the field on screen can look empty.
static void SPKHiddenChatsNoteSearchQuery(id controller, id text) {
    NSString *query = [text isKindOfClass:[NSString class]] ? text : nil;
    objc_setAssociatedObject(controller, kSPKHiddenChatsSearchQueryKey, query.length > 0 ? query : nil,
                             OBJC_ASSOCIATION_COPY_NONATOMIC);
}

static NSString *SPKHiddenChatsRecipientSearchText(id controller) {
    NSString *recorded = objc_getAssociatedObject(controller, kSPKHiddenChatsSearchQueryKey);
    if (recorded.length > 0)
        return recorded;
    id searchBar = [SPKUtils getIvarForObj:controller name:"_searchBar"] ?: [SPKUtils getIvarForObj:controller name:"searchBar"];
    if ([searchBar respondsToSelector:@selector(text)]) {
        id text = ((id (*)(id, SEL))objc_msgSend)(searchBar, @selector(text));
        if ([text isKindOfClass:[NSString class]])
            return text;
    }
    // A new message keeps its text elsewhere.
    id query = [SPKUtils getIvarForObj:controller name:"_currSearchQuery"];
    return [query isKindOfClass:[NSString class]] ? query : nil;
}

static NSArray *SPKHiddenChatsFilterRecipientObjects(id controller, NSArray *objects) {
    if (![objects isKindOfClass:[NSArray class]] || objects.count == 0)
        return objects;
    if (SPKHiddenChatsShareRevealed) {
        if (![controller isKindOfClass:[UIViewController class]] ||
            SPKHiddenChatsShareRevealCoversController(controller)) {
            // The search keeps the hidden people visible.
            if ([controller isKindOfClass:[UIViewController class]])
                [SPKHiddenChatsRevealParticipants() addObject:controller];
            return objects;
        }
        // Another sheet has opened: they are hidden again.
        SPKHiddenChatsEndShareReveal();
    }
    if (!SPKHiddenChatsShareSheetFilterEnabled() || !SPKDirectHiddenChatsShouldFilterInbox())
        return objects;
    if (SPKHiddenChatsRecipientSearchText(controller).length > 0)
        return objects;

    NSMutableArray *filtered = [NSMutableArray arrayWithCapacity:objects.count];
    for (id object in objects) {
        id recipient = nil;
        if ([object respondsToSelector:@selector(recipient)])
            recipient = ((id (*)(id, SEL))objc_msgSend)(object, @selector(recipient));
        if (recipient && SPKHiddenChatsRecipientIsHidden(recipient))
            continue;
        [filtered addObject:object];
    }
    return filtered.copy;
}

// The sheet where they were shown.
static __weak UIViewController *SPKHiddenChatsShareRevealPresentation;
static BOOL SPKHiddenChatsShareRevealScoped = NO;

/// The sheet that holds a screen, or nil.
static UIViewController *SPKHiddenChatsPresentationForController(UIViewController *controller) {
    UIViewController *outermost = controller;
    for (NSUInteger depth = 0; depth < 8 && outermost.parentViewController; depth++)
        outermost = outermost.parentViewController;
    return outermost.presentingViewController ? outermost : nil;
}

/// YES for a screen in that sheet, or opened from it, such as its search.
static BOOL SPKHiddenChatsShareRevealCoversController(UIViewController *controller) {
    if (!SPKHiddenChatsShareRevealScoped)
        return YES;
    UIViewController *presentation = SPKHiddenChatsShareRevealPresentation;
    if (!presentation || !presentation.presentingViewController)
        return NO;
    UIViewController *node = SPKHiddenChatsPresentationForController(controller);
    // Goes up only: going down could loop for a long time.
    for (NSUInteger depth = 0; depth < 8 && node; depth++) {
        if (node == presentation)
            return YES;
        node = SPKHiddenChatsPresentationForController(node.presentingViewController);
    }
    return NO;
}

/// YES when a long press in the share sheet has something to show.
static BOOL SPKHiddenChatsShareRevealAvailable(void) {
    if (!SPKHiddenChatsShareSheetFilterEnabled())
        return NO;
    return SPKHiddenChatsShareRevealed || SPKDirectHiddenChatCount() > 0;
}

static void SPKHiddenChatsToggleShareReveal(UIView *source) {
    UIViewController *host = SPKHiddenChatsRecipientListForView(source) ?: SPKHiddenChatsVisibleRecipientList;
    if (!host) {
        // In the inbox, holding the title does it.
        return;
    }
    if (!SPKHiddenChatsShareSheetFilterEnabled())
        return;
    if (SPKDirectHiddenChatCount() == 0 && !SPKHiddenChatsShareRevealed) {
        SPKNotify(kSPKNotificationDirectHiddenChat,
                  @"No hidden chats",
                  @"Long-press a chat to hide it",
                  @"eye_off",
                  SPKNotificationToneInfo);
        return;
    }

    if (SPKHiddenChatsShareRevealed) {
        SPKHiddenChatsEndShareReveal();
        [SPKHiddenChatsRevealGestureTarget spk_reloadListForViewController:host];
        SPKNotify(kSPKNotificationDirectHiddenChat,
                  @"Chats hidden again",
                  nil,
                  @"eye_off",
                  SPKNotificationToneInfo);
        return;
    }

    SPKDirectHiddenChatsAuthenticate(host, ^(BOOL granted) {
        if (!granted)
            return;
        SPKHiddenChatsShareRevealed = YES;
        SPKHiddenChatsShareRevealPresentation = SPKHiddenChatsPresentationForController(host);
        SPKHiddenChatsShareRevealScoped = SPKHiddenChatsShareRevealPresentation != nil;
        [SPKHiddenChatsRevealParticipants() addObject:host];
        SPKHiddenChatsScheduleShareRevealCheck();
        [SPKHiddenChatsRevealGestureTarget spk_reloadListForViewController:host];
        SPKNotify(kSPKNotificationDirectHiddenChat,
                  @"Showing hidden chats",
                  @"In this share sheet only",
                  @"eye",
                  SPKNotificationToneInfo);
    });
}

static const NSTimeInterval kSPKHiddenChatsShareRevealGrace = 1.5;

static void SPKHiddenChatsNoteRecipientListAppeared(UIViewController *controller) {
    SPKHiddenChatsVisibleRecipientList = controller;
    [SPKHiddenChatsVisibleRecipientLists() addObject:controller];
}

/// Hides them again for the next share.
static void SPKHiddenChatsEndShareReveal(void) {
    if (!SPKHiddenChatsShareRevealed)
        return;
    SPKHiddenChatsShareRevealed = NO;
    SPKHiddenChatsShareRevealPresentation = nil;
    SPKHiddenChatsShareRevealScoped = NO;
    [SPKHiddenChatsRevealParticipants() removeAllObjects];
    SPKHiddenChatsRearmLock();
}

/// Checks whether the sheet has closed, only while they are visible.
static void SPKHiddenChatsScheduleShareRevealCheck(void) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kSPKHiddenChatsShareRevealGrace * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (!SPKHiddenChatsShareRevealed)
            return;
        if (SPKHiddenChatsShareRevealScoped) {
            UIViewController *presentation = SPKHiddenChatsShareRevealPresentation;
            if (presentation && presentation.presentingViewController) {
                SPKHiddenChatsScheduleShareRevealCheck();
                return;
            }
            SPKHiddenChatsEndShareReveal();
            return;
        }
        if (SPKHiddenChatsRevealParticipants().count > 0) {
            SPKHiddenChatsScheduleShareRevealCheck();
            return;
        }
        SPKHiddenChatsEndShareReveal();
    });
}

static void SPKHiddenChatsNoteRecipientListDisappeared(UIViewController *controller) {
    if (SPKHiddenChatsVisibleRecipientList == controller)
        SPKHiddenChatsVisibleRecipientList = nil;
    [SPKHiddenChatsVisibleRecipientLists() removeObject:controller];
}

static const void *kSPKHiddenChatsShareGestureKey = &kSPKHiddenChatsShareGestureKey;

/// The long press is on the group button of the search field, which is always there.
static void SPKHiddenChatsInstallShareRevealGesture(UIView *button) {
    if (!button || !SPKDirectHiddenChatsEnabled())
        return;
    // Always added, since the option is read when pressed.
    if (objc_getAssociatedObject(button, kSPKHiddenChatsShareGestureKey))
        return;

    UILongPressGestureRecognizer *recognizer =
        [[UILongPressGestureRecognizer alloc] initWithTarget:[SPKHiddenChatsRevealGestureTarget shared]
                                                      action:@selector(spk_handleShareRevealLongPress:)];
    // The press must not also open a new group.
    recognizer.cancelsTouchesInView = YES;
    recognizer.delegate = [SPKHiddenChatsRevealGestureTarget shared];
    [button addGestureRecognizer:recognizer];
    objc_setAssociatedObject(button, kSPKHiddenChatsShareGestureKey, recognizer, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

%group SPKHiddenChatsShareRevealGestureHooks

%hook IGSearchBarNewGroupFacepileButton

- (void)layoutSubviews {
    %orig;
    SPKHiddenChatsInstallShareRevealGesture((UIView *)self);
}

%end

%end

/// The recent chats of the inbox search. Search results stay complete.
static NSArray *SPKHiddenChatsFilterInboxSearchObjects(id dataSource, NSArray *objects) {
    if (![objects isKindOfClass:[NSArray class]] || objects.count == 0)
        return objects;
    if (SPKHiddenChatsShareRevealed || !SPKHiddenChatsShareSheetFilterEnabled() || !SPKDirectHiddenChatsShouldFilterInbox())
        return objects;
    if ([dataSource respondsToSelector:@selector(queryString)]) {
        NSString *query = ((NSString *(*)(id, SEL))objc_msgSend)(dataSource, @selector(queryString));
        if ([query isKindOfClass:[NSString class]] && query.length > 0)
            return objects;
    }

    NSMutableArray *filtered = [NSMutableArray arrayWithCapacity:objects.count];
    for (id object in objects) {
        id recipient = nil;
        if ([object respondsToSelector:@selector(recipient)])
            recipient = ((id (*)(id, SEL))objc_msgSend)(object, @selector(recipient));
        if (recipient && SPKHiddenChatsRecipientIsHidden(recipient))
            continue;
        [filtered addObject:object];
    }
    return filtered.copy;
}

%group SPKHiddenChatsInboxSearchHooks

%hook IGDirectInboxSearchListAdapterDataSource

- (id)objectsForListAdapter:(id)adapter {
    return SPKHiddenChatsFilterInboxSearchObjects(self, %orig);
}

%end

%end

%group SPKHiddenChatsShareSheetHooks

%hook IGDirectRecipientListViewController

- (id)objectsForListAdapter:(id)adapter {
    return SPKHiddenChatsFilterRecipientObjects(self, %orig);
}

- (void)searchBar:(id)searchBar didChangeSearchText:(id)text {
    %orig;
    SPKHiddenChatsNoteSearchQuery(self, text);
}

- (void)_searchCancelTapped {
    %orig;
    SPKHiddenChatsNoteSearchQuery(self, nil);
}

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    SPKHiddenChatsNoteRecipientListAppeared((UIViewController *)self);
}

- (void)viewDidDisappear:(BOOL)animated {
    %orig;
    SPKHiddenChatsNoteRecipientListDisappeared((UIViewController *)self);
}

%end

%end

%group SPKHiddenChatsThreadCreationHooks

%hook IGDirectThreadCreationViewController

- (id)objectsForListAdapter:(id)adapter {
    return SPKHiddenChatsFilterRecipientObjects(self, %orig);
}

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    SPKHiddenChatsNoteRecipientListAppeared((UIViewController *)self);
}

- (void)viewDidDisappear:(BOOL)animated {
    %orig;
    SPKHiddenChatsNoteRecipientListDisappeared((UIViewController *)self);
}

%end

%end

%group SPKHiddenChatsRecipientPickerHooks

%hook IGDirectRecipientPickerViewController

- (id)objectsForListAdapter:(id)adapter {
    return SPKHiddenChatsFilterRecipientObjects(self, %orig);
}

- (void)searchBar:(id)searchBar didChangeSearchText:(id)text {
    %orig;
    SPKHiddenChatsNoteSearchQuery(self, text);
}

- (void)_searchCancelTapped {
    %orig;
    SPKHiddenChatsNoteSearchQuery(self, nil);
}

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    SPKHiddenChatsNoteRecipientListAppeared((UIViewController *)self);
}

- (void)viewDidDisappear:(BOOL)animated {
    %orig;
    SPKHiddenChatsNoteRecipientListDisappeared((UIViewController *)self);
}

%end

%end

#pragma mark - Inbox haptic

// The vibration of a new message is held for a moment, then dropped when the message is in a
// hidden chat. In doubt, it plays.
static const NSTimeInterval kSPKHiddenChatsHapticDecisionDelay = 0.15;
static void (*SPKHiddenChatsOrigGenerateHaptic)(id, SEL, unsigned long long);

static BOOL SPKHiddenChatsShouldFilterHaptics(void) {
    return SPKDirectHiddenChatsEnabled() && [SPKUtils getBoolPref:@"msgs_hidden_chats_mute_notifications"] &&
           !SPKDirectHiddenChatsRevealed() && SPKDirectHiddenChatCount() > 0;
}

static void SPKHiddenChatsGenerateHaptic(id self, SEL _cmd, unsigned long long style) {
    if (!SPKHiddenChatsShouldFilterHaptics()) {
        SPKHiddenChatsOrigGenerateHaptic(self, _cmd, style);
        return;
    }

    NSTimeInterval hiddenBefore = SPKHiddenChatsNewestHiddenActivity;
    NSTimeInterval visibleBefore = SPKHiddenChatsNewestVisibleActivity;
    NSUInteger passBefore = SPKHiddenChatsFilterPassCount;
    __strong id helper = self;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kSPKHiddenChatsHapticDecisionDelay * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
                       BOOL diffed = SPKHiddenChatsFilterPassCount != passBefore;
                       BOOL hiddenAdvanced = SPKHiddenChatsNewestHiddenActivity > hiddenBefore;
                       BOOL visibleAdvanced = SPKHiddenChatsNewestVisibleActivity > visibleBefore;
                       // Two messages arrived and one is in a visible chat: it plays.
                       if (diffed && hiddenAdvanced && !visibleAdvanced) {
                           return;
                       }
                       SPKHiddenChatsOrigGenerateHaptic(helper, _cmd, style);
                   });
}

static void SPKHiddenChatsInstallHapticHook(void) {
    Class helper = SPKResolveIGClass(@"IGDirectInAppNotificationService.IGDirectInboxHapticFeedbackHelper");
    SEL selector = NSSelectorFromString(@"generate:");
    if (!helper || !class_getInstanceMethod(helper, selector)) {
        return;
    }
    MSHookMessageEx(helper, selector, (IMP)SPKHiddenChatsGenerateHaptic, (IMP *)&SPKHiddenChatsOrigGenerateHaptic);
}

#pragma mark - Installation

extern "C" void SPKInstallHiddenChatsHooksIfEnabled(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        SPKDirectInboxMenuRegisterProvider(@"hidden_chats", 0, ^NSArray<UIMenuElement *> *(SPKDirectThreadContext *context, id viewModel) {
            if (!SPKDirectHiddenChatsEnabled())
                return nil;
            NSString *title = SPKDirectHiddenChatsMenuActionTitle(context);
            if (title.length == 0)
                return nil;

            BOOL hidden = SPKDirectHiddenChatListContainsContext(context);
            // Another icon than the eye, already used by the row below.
            UIAction *action = [UIAction actionWithTitle:title
                                                   image:[SPKAssetUtils menuIconNamed:hidden ? @"messages" : @"messages_off"
                                                                            pointSize:kSPKInstagramMenuIconPointSize]
                                              identifier:nil
                                                 handler:^(__unused UIAction *menuAction) {
                                                     SPKDirectHiddenChatsToggleThread(context);
                                                 }];
            return @[ action ];
        });
        SPKDirectInboxMenuInstallHooksIfNeeded();
        SPKHiddenChatsInstallHapticHook();
        SPKHiddenChatsInstallTitleLongPressHook();

        %init(SPKHiddenChatsInboxHooks,
              IGDirectInboxListAdapterDataSource = SPKResolveIGClass(@"IGDirectInboxListAdapterDataSource.IGDirectInboxListAdapterDataSource"));
        Class inbox = SPKDirectInboxClass();
        if (inbox)
            %init(SPKHiddenChatsRevealHooks, IGDirectInboxSwiftViewController = inbox);
        if (NSClassFromString(@"IGSearchBarNewGroupFacepileButton"))
            %init(SPKHiddenChatsShareRevealGestureHooks);
        if (NSClassFromString(@"IGDirectInboxSearchListAdapterDataSource"))
            %init(SPKHiddenChatsInboxSearchHooks);
        if (NSClassFromString(@"IGDirectRecipientListViewController"))
            %init(SPKHiddenChatsShareSheetHooks);
        if (NSClassFromString(@"IGDirectThreadCreationViewController"))
            %init(SPKHiddenChatsThreadCreationHooks);
        if (NSClassFromString(@"IGDirectRecipientPickerViewController"))
            %init(SPKHiddenChatsRecipientPickerHooks);
        %init(SPKHiddenChatsNotificationHooks);
        %init(SPKHiddenChatsBadgeHooks);

        [[NSNotificationCenter defaultCenter] addObserverForName:SPKDirectHiddenChatsDidChangeNotification
                                                          object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:^(__unused NSNotification *notification) {
                                                          SPKHiddenChatsGeneration++;
                                                          // The list updates right away.
                                                          [SPKHiddenChatsRevealGestureTarget spk_reloadListForViewController:SPKHiddenChatsVisibleInbox];
                                                      }];

        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidEnterBackgroundNotification
                                                          object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:^(__unused NSNotification *notification) {
                                                          SPKDirectHiddenChatsNoteBackgrounded();
                                                          // Hidden again when the app closes.
                                                          SPKHiddenChatsEndShareReveal();
                                                      }];
    });
}
