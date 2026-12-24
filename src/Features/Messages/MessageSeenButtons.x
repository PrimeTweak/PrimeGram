#import <objc/message.h>
#import <objc/runtime.h>
#import <substrate.h>

#import "../../AssetUtils.h"
#import "../../InstagramHeaders.h"
#import "../../Shared/Messages/SPKDirectAutoSave.h"
#import "../../Shared/Messages/SPKDirectInboxMenu.h"
#import "../../Shared/Messages/SPKDirectSeenContext.h"
#import "../../Shared/Messages/SPKPresenceTracking.h"
#import "../../Shared/Stories/SPKStoryContext.h"
#import "../../Shared/UI/SPKChrome.h"
#import "../../Tweak.h"
#import "../../Utils.h"
#import "DeletedMessagesLog/SPKDeletedMessagesViewController.h"
#import "DirectSeenReceiptGuard.h"
#import "MessageSeenButtons.h"

NSNotificationName const SPKMessageSeenButtonPositionDidChangeNotification = @"SPKMessageSeenButtonPositionDidChangeNotification";

#ifdef __cplusplus
extern "C" {
#endif
#ifdef __cplusplus
}
#endif

@interface UIViewController (SPKRefreshNavigationBar)
- (void)refreshRightBarButtonItems;
- (void)updateThreadNavigationBar;
@end

static NSString *const kSPKSeenMessagesBarIconResource = @"eye";
static const void *kSPKDirectThreadIdAssocKey = &kSPKDirectThreadIdAssocKey;
static NSInteger kSPKSeenAutoBypassCount = 0;
static NSMutableDictionary<NSString *, NSNumber *> *SPKSeenAutoLastTriggerTimes = nil;
static __weak id SPKDirectActiveMarkSeenTarget = nil;
static NSString *SPKDirectActiveMarkSeenThreadId = nil;

static id SPKKVCObject(id target, NSString *key);
static id SPKFindDirectMarkSeenTarget(id root, NSMutableSet<NSValue *> *visited);

static inline BOOL SPKDirectManualSeenRulesEnabled(void) {
    return [SPKUtils getBoolPref:@"msgs_manual_seen"] || SPKDirectManualSeenThreadCount(NO) > 0;
}

static inline BOOL SPKDirectSeenHooksNeeded(void) {
    return SPKDirectManualSeenRulesEnabled() ||
           [SPKUtils getBoolPref:@"msgs_manual_visual_seen"] ||
           [SPKUtils getBoolPref:@"msgs_advance_visual_on_seen"];
}
static inline BOOL SPKAutoSeenOnSendEnabled(void) {
    return SPKDirectManualSeenRulesEnabled() && [SPKUtils getBoolPref:@"msgs_seen_on_send"];
}

static inline BOOL SPKAutoSeenOnReplyEnabled(void) {
    return SPKDirectManualSeenRulesEnabled() && [SPKUtils getBoolPref:@"msgs_seen_on_reply"];
}

static inline BOOL SPKAutoSeenOnReactionEnabled(void) {
    return SPKDirectManualSeenRulesEnabled() && [SPKUtils getBoolPref:@"msgs_seen_on_reaction"];
}

static inline BOOL SPKAutoSeenOnTypingEnabled(void) {
    return SPKDirectManualSeenRulesEnabled() && [SPKUtils getBoolPref:@"msgs_seen_on_typing"];
}

static BOOL SPKValueIsPresent(id value) {
    if (!value || value == (id)kCFNull)
        return NO;
    if ([value isKindOfClass:[NSString class]])
        return [(NSString *)value length] > 0;
    if ([value isKindOfClass:[NSArray class]])
        return [(NSArray *)value count] > 0;
    if ([value isKindOfClass:[NSDictionary class]])
        return [(NSDictionary *)value count] > 0;
    return YES;
}

// Searches the chat for the object that can do this.
static id SPKFindDirectSeenResponder(id root, SEL selector, NSMutableSet<NSValue *> *visited) {
    if (!root)
        return nil;

    NSValue *pointerValue = [NSValue valueWithNonretainedObject:root];
    if ([visited containsObject:pointerValue])
        return nil;
    [visited addObject:pointerValue];

    if ([root respondsToSelector:selector])
        return root;

    if ([root isKindOfClass:[UIView class]]) {
        id target = SPKFindDirectSeenResponder([SPKUtils nearestViewControllerForView:(UIView *)root], selector, visited);
        if (target)
            return target;
    }

    for (NSString *selectorName in @[
             @"object",
             @"value",
             @"containingViewController",
             @"presentingViewController",
             @"currentThread"
         ]) {
        SEL accessor = NSSelectorFromString(selectorName);
        if (![root respondsToSelector:accessor])
            continue;

        id candidate = ((id (*)(id, SEL))objc_msgSend)(root, accessor);
        id target = SPKFindDirectSeenResponder(candidate, selector, visited);
        if (target)
            return target;
    }

    if ([root isKindOfClass:[UIViewController class]]) {
        UIViewController *viewController = (UIViewController *)root;
        id parentTarget = SPKFindDirectSeenResponder(viewController.parentViewController, selector, visited);
        if (parentTarget)
            return parentTarget;

        id presentingTarget = SPKFindDirectSeenResponder(viewController.presentingViewController, selector, visited);
        if (presentingTarget)
            return presentingTarget;

        id navigationTarget = SPKFindDirectSeenResponder(viewController.navigationController, selector, visited);
        if (navigationTarget)
            return navigationTarget;

        for (UIViewController *child in [(UIViewController *)root childViewControllers]) {
            id target = SPKFindDirectSeenResponder(child, selector, visited);
            if (target)
                return target;
        }
    }

    for (NSString *key in @[
        @"_lastSeenMessageTracker", @"lastSeenMessageTracker", @"_messageListViewController",
        @"messageListViewController", @"_threadViewFeatureDelegateContainer",
        @"threadViewFeatureDelegateContainer", @"_threadViewControllerFeatureDelegate",
        @"threadViewControllerFeatureDelegate", @"_threadViewFeatureDelegate",
        @"threadViewFeatureDelegate", @"_featureDelegate", @"featureDelegate",
        @"_threadViewController", @"threadViewController", @"_containingViewController",
        @"containingViewController", @"_stateProvider", @"stateProvider", @"_delegate",
        @"delegate", @"messageListController", @"messageList"
    ]) {
        id candidate = [key hasPrefix:@"_"] ? [SPKUtils getIvarForObj:root name:key.UTF8String] : SPKKVCObject(root, key);
        id target = SPKFindDirectSeenResponder(candidate, selector, visited);
        if (target)
            return target;
    }

    return nil;
}

static id SPKFindDirectMarkSeenTarget(id root, NSMutableSet<NSValue *> *visited) {
    return SPKFindDirectSeenResponder(root, @selector(markLastMessageAsSeen), visited);
}

static BOOL SPKMarkDirectThreadMessagesAsSeen(id controller) {
    id target = SPKFindDirectMarkSeenTarget(controller, [NSMutableSet set]);
    SPKDirectThreadContext *context = SPKDirectThreadContextFromSource(controller);
    if (!target &&
        SPKDirectActiveMarkSeenTarget &&
        SPKDirectActiveMarkSeenThreadId.length > 0 &&
        context.threadId.length > 0 &&
        [SPKDirectActiveMarkSeenThreadId isEqualToString:context.threadId]) {
        target = SPKFindDirectMarkSeenTarget(SPKDirectActiveMarkSeenTarget, [NSMutableSet set]);
    }
    if (!target) {
        return NO;
    }

    kSPKSeenAutoBypassCount++;
    SPKDirectSeenReceiptGuardAllow();
    @try {
        ((void (*)(id, SEL))objc_msgSend)(target, @selector(markLastMessageAsSeen));
    } @catch (NSException *exception) {
        if (kSPKSeenAutoBypassCount > 0)
            kSPKSeenAutoBypassCount--;
        SPKLog(@"Messages", @"Could not mark a chat as seen: %@", exception);
        return NO;
    }

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (kSPKSeenAutoBypassCount > 0) {
            kSPKSeenAutoBypassCount--;
        }
    });

    return YES;
}

static BOOL SPKSeenAutoShouldTrigger(id source, NSString *reason) {
    if (!source || reason.length == 0)
        return NO;

    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (!SPKSeenAutoLastTriggerTimes) {
        SPKSeenAutoLastTriggerTimes = [NSMutableDictionary dictionary];
    }

    NSString *key = [NSString stringWithFormat:@"%@:%p", reason, source];
    NSNumber *lastTrigger = SPKSeenAutoLastTriggerTimes[key];
    if (lastTrigger && (now - lastTrigger.doubleValue) < 0.75) {
        return NO;
    }

    SPKSeenAutoLastTriggerTimes[key] = @(now);
    return YES;
}

static void SPKTriggerAutoSeenForSource(id source, NSString *reason) {
    if (!SPKDirectManualSeenAppliesToSource(source) || !SPKSeenAutoShouldTrigger(source, reason))
        return;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        SPKMarkDirectThreadMessagesAsSeen(source);
    });
}

void SPKMarkDirectThreadSeenAfterOutgoingMessage(id source, BOOL isReply) {
    if (isReply) {
        if (!SPKAutoSeenOnReplyEnabled())
            return;
        SPKTriggerAutoSeenForSource(source, @"reply");
        return;
    }

    if (!SPKAutoSeenOnSendEnabled())
        return;
    SPKTriggerAutoSeenForSource(source, @"send");
}

void SPKMarkDirectThreadSeenAfterReaction(id source) {
    if (!SPKAutoSeenOnReactionEnabled())
        return;
    SPKTriggerAutoSeenForSource(source, @"reaction");
}

// The other person of a chat. nil for a group.
static void SPKDirectResolveChatPartner(SPKDirectThreadContext *context, NSString **outPK, NSString **outName) {
    if (outPK)
        *outPK = nil;
    if (outName)
        *outName = nil;
    if (!context || context.isGroup)
        return;

    NSArray<NSDictionary *> *users = context.users;
    if (![users isKindOfClass:NSArray.class] || users.count == 0)
        return;

    // The number of this account, left out of the list.
    NSString *currentPk = nil;
    @try {
        for (UIWindow *w in UIApplication.sharedApplication.windows) {
            id session = nil;
            @try {
                session = [w valueForKey:@"userSession"];
            } @catch (__unused id e) {
            }
            id user = session ? [session valueForKey:@"user"] : nil;
            for (NSString *key in @[ @"pk", @"instagramUserID", @"instagramUserId", @"userID", @"userId" ]) {
                id v = nil;
                @try {
                    v = [user valueForKey:key];
                } @catch (__unused id e) {
                }
                if ([v isKindOfClass:NSString.class] && [v length]) {
                    currentPk = v;
                    break;
                }
                if ([v isKindOfClass:NSNumber.class]) {
                    currentPk = [v stringValue];
                    break;
                }
            }
            if (currentPk.length)
                break;
        }
    } @catch (__unused id e) {
    }

    NSMutableArray<NSDictionary *> *others = [NSMutableArray array];
    for (NSDictionary *u in users) {
        if (![u isKindOfClass:NSDictionary.class])
            continue;
        NSString *pk = [u[@"pk"] isKindOfClass:NSString.class] ? u[@"pk"] : nil;
        if (!pk.length)
            continue;
        if (currentPk.length && [pk isEqualToString:currentPk])
            continue;
        [others addObject:u];
    }

    // Only for a chat between two people.
    if (others.count != 1)
        return;

    NSDictionary *partner = others.firstObject;
    NSString *pk = [partner[@"pk"] isKindOfClass:NSString.class] ? partner[@"pk"] : nil;
    NSString *username = [partner[@"username"] isKindOfClass:NSString.class] ? partner[@"username"] : nil;
    NSString *fullName = [partner[@"fullName"] isKindOfClass:NSString.class] ? partner[@"fullName"] : nil;
    if (outPK)
        *outPK = pk;
    if (outName)
        *outName = username.length ? username : fullName;
}

static NSArray<UIMenuElement *> *SPKDirectSeenButtonMenuChildren(id source) {
    NSMutableArray<UIMenuElement *> *children = [NSMutableArray array];
    SPKDirectThreadContext *context = SPKDirectThreadContextFromSource(source);
    NSString *toggleTitle = SPKDirectCurrentThreadRuleActionTitle(context);
    if (toggleTitle.length > 0) {
        BOOL applies = SPKDirectManualSeenAppliesToSource(context);
        UIImage *toggleImage = [SPKAssetUtils menuIconNamed:applies ? @"eye_off" : @"eye"];
        UIAction *toggleAction = [UIAction actionWithTitle:toggleTitle
                                                     image:toggleImage
                                                identifier:nil
                                                   handler:^(__unused UIAction *action) {
                                                       NSString *title = nil;
                                                       NSString *subtitle = nil;
                                                       if (!SPKDirectToggleCurrentThreadRule(context, &title, &subtitle)) {
                                                           SPKNotify(kSPKNotificationDirectThreadSeenRule, @"Chat not found", nil, @"error_filled", SPKNotificationToneError);
                                                           return;
                                                       }
                                                       SPKNotify(kSPKNotificationDirectThreadSeenRule, title, subtitle, @"circle_check_filled", SPKNotificationToneSuccess);
                                                       dispatch_async(dispatch_get_main_queue(), ^{
                                                           if ([source respondsToSelector:@selector(refreshRightBarButtonItems)]) {
                                                               [source refreshRightBarButtonItems];
                                                           } else if ([source respondsToSelector:@selector(updateThreadNavigationBar)]) {
                                                               [source updateThreadNavigationBar];
                                                           }
                                                       });
                                                   }];
        [children addObject:toggleAction];
    }

    // Only when auto-save is on and the chat is known.
    NSString *autoSaveTitle = [SPKUtils getBoolPref:@"msgs_auto_save"]
                                  ? SPKDirectAutoSaveCurrentThreadActionTitle(context)
                                  : nil;
    if (autoSaveTitle.length > 0) {
        BOOL autoSaveApplies = SPKDirectAutoSaveAppliesToCurrentThread(context);
        UIImage *autoSaveImage = [SPKAssetUtils menuIconNamed:autoSaveApplies ? @"download_off" : @"download"];
        UIAction *autoSaveAction = [UIAction actionWithTitle:autoSaveTitle
                                                       image:autoSaveImage
                                                  identifier:nil
                                                     handler:^(__unused UIAction *action) {
                                                         SPKDirectPresentAutoSaveThreadRuleToggle(context);
                                                     }];
        [children addObject:autoSaveAction];
    }

    // Only when activity notifications are on, for a chat between two people.
    NSString *activityTitle = SPKPresenceChatActionTitle(context);
    if (activityTitle.length > 0) {
        UIImage *activityImage = [SPKAssetUtils menuIconNamed:SPKPresenceAppliesToChat(context) ? @"notification_off" : @"notification"];
        [children addObject:[UIAction actionWithTitle:activityTitle
                                                image:activityImage
                                           identifier:nil
                                              handler:^(__unused UIAction *action) {
                                                  SPKPresenceToggleChat(context);
                                              }]];
    }

    UIImage *logImage = [SPKAssetUtils menuIconNamed:@"channels"];
    NSString *partnerPK = nil;
    NSString *partnerName = nil;
    SPKDirectResolveChatPartner(context, &partnerPK, &partnerName);
    // A group opens on its own messages too.
    NSString *threadId = context.threadId;
    UIAction *logAction = [UIAction actionWithTitle:@"Deleted messages"
                                              image:logImage
                                         identifier:nil
                                            handler:^(__unused UIAction *action) {
                                                if (threadId.length || partnerPK.length) {
                                                    [SPKDeletedMessagesViewController presentForThreadId:threadId senderPK:partnerPK senderName:partnerName fromViewController:nil];
                                                } else {
                                                    // Unknown chat: opens the whole list.
                                                    [SPKDeletedMessagesViewController presentFromViewController:nil];
                                                }
                                            }];
    [children addObject:logAction];

    UIImage *settingsImage = [SPKAssetUtils menuIconNamed:@"settings"];
    UIAction *settingsAction = [UIAction actionWithTitle:@"Messages settings"
                                                   image:settingsImage
                                              identifier:nil
                                                 handler:^(__unused UIAction *action) {
                                                     SPKNotify(kSPKNotificationOpenTopicSettings, @"Opened settings", nil, @"settings", SPKNotificationToneForIconResource(@"settings"));
                                                     [SPKUtils showSettingsForTopicTitle:@"Messages"];
                                                 }];
    [children addObject:settingsAction];

    return children;
}

// Built each time it opens, since its titles depend on the chat.
static UIMenu *SPKDirectSeenButtonMenu(id source) {
    __weak id weakSource = source;
    UIDeferredMenuElement *deferred =
        [UIDeferredMenuElement elementWithUncachedProvider:^(void (^completion)(NSArray<UIMenuElement *> *)) {
            completion(SPKDirectSeenButtonMenuChildren(weakSource) ?: @[]);
        }];
    return [UIMenu menuWithTitle:@"" children:@[ deferred ]];
}

static void SPKDirectRememberActiveThreadContextForController(id controller) {
    SPKDirectThreadContext *context = SPKDirectThreadContextFromSource(controller);
    if (context.threadId.length == 0) {
        return;
    }

    objc_setAssociatedObject(controller, kSPKDirectThreadIdAssocKey, context.threadId, OBJC_ASSOCIATION_COPY_NONATOMIC);
    SPKDirectSetActiveThreadContext(context);

    id markTarget = SPKFindDirectMarkSeenTarget(controller, [NSMutableSet set]);
    if (markTarget) {
        SPKDirectActiveMarkSeenTarget = markTarget;
        SPKDirectActiveMarkSeenThreadId = [context.threadId copy];
    }
}

static void SPKDirectClearActiveThreadContextForController(id controller) {
    NSString *threadId = objc_getAssociatedObject(controller, kSPKDirectThreadIdAssocKey);
    SPKDirectThreadContext *activeContext = SPKDirectActiveThreadContext();
    if (threadId.length == 0) {
        return;
    }
    if (activeContext.threadId.length == 0) {
        return;
    }
    if (![activeContext.threadId isEqualToString:threadId]) {
        return;
    }

    SPKDirectSetActiveThreadContext(nil);
    if ([SPKDirectActiveMarkSeenThreadId isEqualToString:threadId]) {
        SPKDirectActiveMarkSeenTarget = nil;
        SPKDirectActiveMarkSeenThreadId = nil;
    }
    objc_setAssociatedObject(controller, kSPKDirectThreadIdAssocKey, nil, OBJC_ASSOCIATION_ASSIGN);
}

// A row in the menu of the inbox. All the features share one menu.
static void SPKInstallDirectInboxSeenContextMenuHook(void) {
    SPKDirectInboxMenuRegisterProvider(@"seen", 10, ^NSArray<UIMenuElement *> *(SPKDirectThreadContext *context, id viewModel) {
        NSString *title = SPKDirectCurrentThreadRuleActionTitle(context);
        if (title.length == 0) {
            return nil;
        }
        BOOL applies = SPKDirectManualSeenAppliesToSource(context);
        // The same size as Instagram's icons in this menu.
        UIImage *image = [SPKAssetUtils menuIconNamed:applies ? @"eye_off" : @"eye"
                                            pointSize:kSPKInstagramMenuIconPointSize];
        UIAction *toggleAction = [UIAction actionWithTitle:title
                                                     image:image
                                                identifier:nil
                                                   handler:^(__unused UIAction *action) {
                                                       NSString *notificationTitle = nil;
                                                       NSString *notificationSubtitle = nil;
                                                       if (!SPKDirectToggleCurrentThreadRule(context, &notificationTitle, &notificationSubtitle)) {
                                                           SPKNotify(kSPKNotificationDirectThreadSeenRule, @"Chat not found", nil, @"error_filled", SPKNotificationToneError);
                                                           return;
                                                       }
                                                       SPKNotify(kSPKNotificationDirectThreadSeenRule, notificationTitle, notificationSubtitle, @"circle_check_filled", SPKNotificationToneSuccess);
                                                   }];
        return @[ toggleAction ];
    });
    SPKDirectInboxMenuInstallHooksIfNeeded();
}

static id SPKKVCObject(id target, NSString *key) {
    if (!target || key.length == 0)
        return nil;

    @try {
        return [target valueForKey:key];
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static void SPKPlayButtonTappedHaptic(void) {
    UISelectionFeedbackGenerator *feedback = [UISelectionFeedbackGenerator new];
    [feedback selectionChanged];
}

#pragma mark - Composer seen bubble

// The seen button can sit above the message field instead of the top. It stays in place and
// hides only while typing.

// Placed by hand, like the rest of the chat: Instagram's messages would disappear with
// automatic layout.

static NSInteger const kSPKThreadSeenBubbleTag = 921346;
static const void *kSPKThreadSeenBubbleComposerBottomKey = &kSPKThreadSeenBubbleComposerBottomKey;
static const void *kSPKThreadSeenKeyboardObserverKey = &kSPKThreadSeenKeyboardObserverKey;
// It can be dragged aside, and comes back when the chat scrolls.
static const void *kSPKThreadSeenBubbleDisplacedKey = &kSPKThreadSeenBubbleDisplacedKey;
static const void *kSPKThreadSeenScrollViewKey = &kSPKThreadSeenScrollViewKey;
// Where the list was when the button was moved.
static const void *kSPKThreadSeenScrollBaselineKey = &kSPKThreadSeenScrollBaselineKey;
static CGFloat const kSPKThreadSeenBubbleSize = 44.0;
// How far to scroll before it comes back.
static CGFloat const kSPKThreadSeenScrollSnapThreshold = 200.0;
static __weak UIViewController *SPKThreadSeenBubbleActiveVC = nil;

static inline BOOL SPKThreadSeenBubbleDisplaced(UIView *container) {
    return [objc_getAssociatedObject(container, kSPKThreadSeenBubbleDisplacedKey) boolValue];
}

static inline void SPKSetThreadSeenBubbleDisplaced(UIView *container, BOOL displaced) {
    objc_setAssociatedObject(container, kSPKThreadSeenBubbleDisplacedKey,
                             displaced ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    // A new start for the next time.
    if (!displaced)
        objc_setAssociatedObject(container, kSPKThreadSeenScrollBaselineKey, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// "top" or "bottom".
static inline BOOL SPKThreadSeenButtonAtBottom(void) {
    return [[SPKUtils getStringPref:@"msgs_seen_button_position"] isEqualToString:@"bottom"];
}

static inline BOOL SPKThreadSeenBubbleEnabled(void) {
    return SPKDirectManualSeenRulesEnabled() && SPKThreadSeenButtonAtBottom();
}

static UIView *SPKThreadComposerView(UIViewController *controller) {
    if (![controller respondsToSelector:@selector(composerView)])
        return nil;
    id view = ((id (*)(id, SEL))objc_msgSend)(controller, @selector(composerView));
    // The message field.
    return [view isKindOfClass:[UIView class]] ? view : nil;
}

static NSUInteger SPKThreadComposerTextLength(UIViewController *controller) {
    if (![controller respondsToSelector:@selector(composerText)])
        return 0;
    id text = ((id (*)(id, SEL))objc_msgSend)(controller, @selector(composerText));
    if ([text isKindOfClass:[NSString class]])
        return [(NSString *)text length];
    if ([text isKindOfClass:[NSAttributedString class]])
        return [(NSAttributedString *)text length];
    return 0;
}

static SPKChromeButton *SPKThreadSeenBubbleInnerButton(UIView *container) {
    for (UIView *subview in container.subviews) {
        if ([subview isKindOfClass:[SPKChromeButton class]])
            return (SPKChromeButton *)subview;
    }
    return nil;
}

// The same blur as the message field. It disappears from screenshots; a shadow would not, so
// there is none.

// The blur of the message field, or nil.
static UIVisualEffect *SPKThreadComposerBlurEffect(UIViewController *controller) {
    UIView *composer = SPKThreadComposerView(controller);
    if (!composer)
        return nil;

    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:composer];
    while (queue.count > 0) {
        UIView *view = queue.firstObject;
        [queue removeObjectAtIndex:0];
        if ([view isKindOfClass:[UIVisualEffectView class]]) {
            UIVisualEffect *effect = ((UIVisualEffectView *)view).effect;
            if ([effect isKindOfClass:[UIBlurEffect class]])
                return effect;
        }
        [queue addObjectsFromArray:view.subviews];
    }
    return nil;
}

static void SPKApplyThreadSeenBubbleMaterial(UIViewController *controller, UIView *container) {
    SPKChromeButton *inner = SPKThreadSeenBubbleInnerButton(container);
    if (!inner)
        return;
    UIVisualEffect *composerEffect = SPKThreadComposerBlurEffect(controller);
    // Belongs to the button, so it follows the menu's animation.
    inner.bubbleEffect = composerEffect ?: [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterial];
}

// The button, when it is there.
static UIView *SPKThreadSeenBubbleContainer(UIViewController *controller) {
    if (!controller || !controller.isViewLoaded)
        return nil;
    UIView *container = [controller.view viewWithTag:kSPKThreadSeenBubbleTag];
    if (!container || !SPKThreadSeenBubbleInnerButton(container))
        return nil;
    return container;
}

// The view that holds GIFs, stickers and photos over the chat. The button hides while it is
// there.
static Class SPKThreadHalfSheetHostClass(void) {
    static Class cls;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cls = NSClassFromString(@"_TtC36IGDirectThreadViewHalfSheetPresenter42IGDirectThreadViewHalfSheetPassthroughView")
                  ?: NSClassFromString(@"IGDirectThreadViewHalfSheetPresenter.IGDirectThreadViewHalfSheetPassthroughView");
    });
    return cls;
}

static BOOL SPKThreadSeenBubbleCoveredBySheet(UIViewController *controller) {
    Class hostClass = SPKThreadHalfSheetHostClass();
    if (!hostClass)
        return NO;
    for (UIView *view in controller.view.subviews) {
        if ([view isKindOfClass:hostClass] && !view.hidden && view.alpha > 0.01)
            return YES;
    }
    return NO;
}

static void SPKUpdateThreadSeenBubbleVisibility(UIViewController *controller, BOOL animated) {
    UIView *container = SPKThreadSeenBubbleContainer(controller);
    if (!container)
        return;

    // Hidden only while typing or while such a sheet is open.
    BOOL visible = SPKThreadComposerTextLength(controller) == 0 && !SPKThreadSeenBubbleCoveredBySheet(controller);

    CGFloat target = visible ? 1.0 : 0.0;
    container.userInteractionEnabled = visible;
    if (ABS(container.alpha - target) < 0.01)
        return;

    if (animated) {
        [UIView animateWithDuration:0.2
                              delay:0.0
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseInOut
                         animations:^{
                             container.alpha = target;
                         }
                         completion:nil];
    } else {
        container.alpha = target;
    }
}

// Instagram's "back to the latest message" button, which uses the same place: the seen button
// goes above it.
static UIView *SPKThreadJumpToPresentButton(UIViewController *controller, CGFloat composerTop) {
    Class buttonClass = NSClassFromString(@"IGDSMediaIconButton");
    if (!buttonClass)
        return nil;

    UIView *root = controller.view;
    CGFloat width = CGRectGetWidth(root.bounds);
    UIView *best = nil;
    CGFloat bestBottom = -CGFLOAT_MAX;
    NSMutableArray<UIView *> *queue = [root.subviews mutableCopy];
    while (queue.count > 0) {
        UIView *view = queue.lastObject;
        [queue removeLastObject];
        // It is never inside the list, where messages have similar buttons.
        if ([view isKindOfClass:[UIScrollView class]])
            continue;
        if ([view isKindOfClass:buttonClass]) {
            CGRect frame = [root convertRect:view.bounds fromView:view];
            // The closest to the message field.
            if (CGRectGetMidX(frame) > width * 0.6 &&
                CGRectGetWidth(frame) <= 64.0 && CGRectGetHeight(frame) <= 64.0 &&
                CGRectGetMaxY(frame) <= composerTop + 6.0 &&
                CGRectGetMaxY(frame) > bestBottom) {
                best = view;
                bestBottom = CGRectGetMaxY(frame);
            }
        }
        [queue addObjectsFromArray:view.subviews];
    }
    return best;
}

// On the right, just above the message field, and following the keyboard.
static void SPKLayoutThreadSeenBubble(UIViewController *controller) {
    UIView *container = SPKThreadSeenBubbleContainer(controller);
    if (!container)
        return;

    UIView *root = controller.view;
    // Moved aside: stays there until the chat scrolls.
    if (SPKThreadSeenBubbleDisplaced(container)) {
        [root bringSubviewToFront:container];
        return;
    }

    CGRect bounds = root.bounds;
    UIEdgeInsets safe = root.safeAreaInsets;
    CGFloat size = kSPKThreadSeenBubbleSize;
    CGFloat margin = 12.0;
    CGFloat gap = 10.0;

    // The message field follows the keyboard, or the bottom of the screen.
    CGFloat defaultBottom = CGRectGetHeight(bounds) - safe.bottom;
    NSNumber *trackedBottom = objc_getAssociatedObject(container, kSPKThreadSeenBubbleComposerBottomKey);
    CGFloat composerBottom = trackedBottom ? trackedBottom.doubleValue : defaultBottom;
    if (composerBottom <= CGRectGetHeight(bounds) * 0.4 || composerBottom > defaultBottom)
        composerBottom = defaultBottom;

    CGFloat composerHeight = 52.0;
    UIView *composer = SPKThreadComposerView(controller);
    if (composer && [composer isDescendantOfView:root])
        composerHeight = MAX(composerHeight, CGRectGetHeight(composer.bounds));
    CGFloat composerTop = composerBottom - composerHeight;

    // GIFs and photos also lift the message field, without the keyboard, so its real position
    // is read too. It can only move the button up.
    if (composer && composer.window) {
        CGRect composerFrame = [root convertRect:composer.bounds fromView:composer];
        CGFloat actualTop = CGRectGetMinY(composerFrame);
        if (CGRectGetHeight(composerFrame) > 0.0 &&
            actualTop > CGRectGetHeight(bounds) * 0.2 &&
            actualTop < CGRectGetHeight(bounds)) {
            composerTop = MIN(composerTop, actualTop);
        }
    }

    CGFloat x = CGRectGetWidth(bounds) - safe.right - margin - size;
    CGFloat baseTop = composerTop;

    // Only when that button is above the message field.
    UIView *jumpButton = SPKThreadJumpToPresentButton(controller, composerTop);
    if (jumpButton) {
        CGRect jumpFrame = [root convertRect:jumpButton.bounds fromView:jumpButton];
        if (CGRectGetMinY(jumpFrame) < baseTop) {
            baseTop = CGRectGetMinY(jumpFrame);
            x = CGRectGetMidX(jumpFrame) - size / 2.0;
        }
    }

    CGFloat y = baseTop - gap - size;
    CGRect frame = CGRectMake(x, y, size, size);
    if (!CGRectEqualToRect(container.frame, frame))
        container.frame = frame;
    [root bringSubviewToFront:container];
}

// Follows the keyboard with the same animation.
static void SPKEnsureThreadSeenKeyboardObserver(UIViewController *controller) {
    if (objc_getAssociatedObject(controller, kSPKThreadSeenKeyboardObserverKey))
        return;

    __weak UIViewController *weakController = controller;
    id token = [[NSNotificationCenter defaultCenter]
        addObserverForName:UIKeyboardWillChangeFrameNotification
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *note) {
                    UIViewController *strong = weakController;
                    if (!strong || !SPKThreadSeenBubbleEnabled())
                        return;
                    UIView *container = SPKThreadSeenBubbleContainer(strong);
                    if (!container)
                        return;

                    // Comes back to its place, or the keyboard would hide it.
                    SPKSetThreadSeenBubbleDisplaced(container, NO);

                    UIView *root = strong.view;
                    CGFloat composerBottom = CGRectGetHeight(root.bounds) - root.safeAreaInsets.bottom;
                    NSValue *endValue = note.userInfo[UIKeyboardFrameEndUserInfoKey];
                    if ([endValue isKindOfClass:[NSValue class]]) {
                        CGRect keyboardEnd = [root convertRect:endValue.CGRectValue fromView:nil];
                        composerBottom = CGRectGetMinY(keyboardEnd);
                    }
                    objc_setAssociatedObject(container, kSPKThreadSeenBubbleComposerBottomKey, @(composerBottom), OBJC_ASSOCIATION_RETAIN_NONATOMIC);

                    double duration = [note.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
                    NSInteger curve = [note.userInfo[UIKeyboardAnimationCurveUserInfoKey] integerValue];
                    // Once more after the animation, when everything has its final place.
                    void (^settle)(BOOL) = ^(__unused BOOL finished) {
                        UIViewController *settled = weakController;
                        if (!settled || !SPKThreadSeenBubbleEnabled())
                            return;
                        // A smooth correction, if any.
                        [UIView animateWithDuration:0.2
                                              delay:0.0
                                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseOut
                                         animations:^{
                                             SPKLayoutThreadSeenBubble(settled);
                                         }
                                         completion:nil];
                        SPKUpdateThreadSeenBubbleVisibility(settled, YES);
                    };

                    if (duration > 0.0) {
                        [UIView animateWithDuration:duration
                                              delay:0.0
                                            options:(UIViewAnimationOptions)((NSUInteger)curve << 16) | UIViewAnimationOptionBeginFromCurrentState
                                         animations:^{
                                             SPKLayoutThreadSeenBubble(strong);
                                         }
                                         completion:settle];
                    } else {
                        SPKLayoutThreadSeenBubble(strong);
                        settle(YES);
                    }
                    // Hides first when the keyboard is for a sheet's search.
                    SPKUpdateThreadSeenBubbleVisibility(strong, YES);
                }];
    objc_setAssociatedObject(controller, kSPKThreadSeenKeyboardObserverKey, token, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void SPKRemoveThreadSeenKeyboardObserver(UIViewController *controller) {
    id token = objc_getAssociatedObject(controller, kSPKThreadSeenKeyboardObserverKey);
    if (token) {
        [[NSNotificationCenter defaultCenter] removeObserver:token];
        objc_setAssociatedObject(controller, kSPKThreadSeenKeyboardObserverKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

// The list of messages, the largest one of the chat. Only a scroll by hand brings the button
// back.
static UIScrollView *SPKThreadMessageScrollView(UIViewController *controller) {
    UIScrollView *best = nil;
    CGFloat bestArea = 0.0;
    NSMutableArray<UIView *> *queue = [controller.view.subviews mutableCopy];
    while (queue.count > 0) {
        UIView *view = queue.lastObject;
        [queue removeLastObject];
        if ([view isKindOfClass:[UIScrollView class]]) {
            CGFloat area = CGRectGetWidth(view.bounds) * CGRectGetHeight(view.bounds);
            if (area > bestArea) {
                bestArea = area;
                best = (UIScrollView *)view;
            }
        }
        [queue addObjectsFromArray:view.subviews];
    }
    return best;
}

static void SPKEnsureThreadSeenScrollWatcher(UIViewController *controller) {
    if (objc_getAssociatedObject(controller, kSPKThreadSeenScrollViewKey))
        return;
    UIScrollView *scrollView = SPKThreadMessageScrollView(controller);
    if (!scrollView)
        return;
    [scrollView.panGestureRecognizer addTarget:controller action:@selector(spk_threadSeenScrollPanned:)];
    objc_setAssociatedObject(controller, kSPKThreadSeenScrollViewKey, scrollView, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void SPKRemoveThreadSeenScrollWatcher(UIViewController *controller) {
    UIScrollView *scrollView = objc_getAssociatedObject(controller, kSPKThreadSeenScrollViewKey);
    if (scrollView) {
        [scrollView.panGestureRecognizer removeTarget:controller action:@selector(spk_threadSeenScrollPanned:)];
        objc_setAssociatedObject(controller, kSPKThreadSeenScrollViewKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

// Brings the button back.
static void SPKSnapThreadSeenBubbleHome(UIViewController *controller) {
    UIView *container = SPKThreadSeenBubbleContainer(controller);
    if (!container || !SPKThreadSeenBubbleDisplaced(container))
        return;
    SPKSetThreadSeenBubbleDisplaced(container, NO);
    [UIView animateWithDuration:0.3
                          delay:0.0
         usingSpringWithDamping:0.8
          initialSpringVelocity:0.0
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{
                         SPKLayoutThreadSeenBubble(controller);
                     }
                     completion:nil];
}

static void SPKInstallThreadSeenBubble(UIViewController *controller, BOOL refreshMenu) {
    if (!controller || !controller.isViewLoaded)
        return;

    UIView *root = controller.view;
    UIView *container = [root viewWithTag:kSPKThreadSeenBubbleTag];

    if (!SPKThreadSeenBubbleEnabled() || !SPKDirectShouldShowSeenButtonForSource(controller)) {
        [container removeFromSuperview];
        return;
    }

    SPKChromeButton *inner = container ? SPKThreadSeenBubbleInnerButton(container) : nil;
    if (!inner) {
        [container removeFromSuperview];
        CGFloat size = kSPKThreadSeenBubbleSize;
        container = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, size, size)];
        container.tag = kSPKThreadSeenBubbleTag;
        container.translatesAutoresizingMaskIntoConstraints = YES;
        // No shadow: it would remain in screenshots.

        // The blur belongs to the button, so it disappears from screenshots.
        inner = [[SPKChromeButton alloc] initWithDiameter:size];
        [inner setIconResource:kSPKSeenMessagesBarIconResource pointSize:24.0];
        inner.iconTint = UIColor.labelColor;
        inner.bubbleColor = UIColor.clearColor;
        inner.showsMenuAsPrimaryAction = NO;
        inner.clipsToBounds = NO;
        inner.menuWillDisplayHandler = ^{ SPKPlayButtonTappedHaptic(); };
        [inner addTarget:controller action:@selector(spk_didTapThreadSeenBubble:) forControlEvents:UIControlEventTouchUpInside];
        [container addSubview:inner];
        // Automatic layout only inside the button.
        [NSLayoutConstraint activateConstraints:@[
            [inner.leadingAnchor constraintEqualToAnchor:container.leadingAnchor],
            [inner.topAnchor constraintEqualToAnchor:container.topAnchor],
        ]];

        // A tap marks as seen; a drag moves the button.
        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:controller action:@selector(spk_threadSeenBubblePanned:)];
        [container addGestureRecognizer:pan];

        [root addSubview:container];
        refreshMenu = YES;
    }

    // Follows the light or dark mode.
    SPKApplyThreadSeenBubbleMaterial(controller, container);

    if (refreshMenu && inner)
        inner.menu = SPKDirectSeenButtonMenu(controller);

    SPKLayoutThreadSeenBubble(controller);
    SPKUpdateThreadSeenBubbleVisibility(controller, NO);
}

// Moves the button in the open chat when the setting changes.
static void SPKReconcileThreadSeenPlacement(UIViewController *controller) {
    if (!controller || !controller.isViewLoaded)
        return;

    // Draws the top of the chat again.
    if ([controller respondsToSelector:@selector(refreshRightBarButtonItems)])
        [controller performSelector:@selector(refreshRightBarButtonItems)];
    else if ([controller respondsToSelector:@selector(updateThreadNavigationBar)])
        [controller performSelector:@selector(updateThreadNavigationBar)];

    if (SPKThreadSeenBubbleEnabled()) {
        SPKThreadSeenBubbleActiveVC = controller;
        UIView *existing = SPKThreadSeenBubbleContainer(controller);
        if (existing)
            SPKSetThreadSeenBubbleDisplaced(existing, NO);
        SPKInstallThreadSeenBubble(controller, YES);
        SPKEnsureThreadSeenKeyboardObserver(controller);
        SPKEnsureThreadSeenScrollWatcher(controller);
        SPKUpdateThreadSeenBubbleVisibility(controller, NO);
    } else {
        // Removes the lower button.
        SPKInstallThreadSeenBubble(controller, NO);
    }
}

%group SPKMessageSeenButtonHooks

%hook IGTallNavigationBarView
- (void)setRightBarButtonItems:(NSArray<UIBarButtonItem *> *)items {
    NSMutableArray *new_items = [[items filteredArrayUsingPredicate:
                                            [NSPredicate predicateWithBlock:^BOOL(UIBarButtonItem *value, NSDictionary *_) {
                                                if ([value.accessibilityIdentifier isEqualToString:@"spk-seen-btn"]) {
                                                    return false;
                                                }
                                                if ([SPKUtils getBoolPref:@"msgs_hide_reels_blend"]) {
                                                    return ![value.accessibilityIdentifier isEqualToString:@"blend-button"];
                                                }

                                                return true;
                                            }]] mutableCopy];

    // The button at the top, unless it was moved down.
    if (SPKDirectManualSeenRulesEnabled() && !SPKThreadSeenButtonAtBottom()) {
        UIViewController *nearestVC = [SPKUtils nearestViewControllerForView:self];
        Class directThreadClass = NSClassFromString(@"IGDirectThreadViewController");
        if (directThreadClass && [nearestVC isKindOfClass:directThreadClass] && SPKDirectShouldShowSeenButtonForSource(nearestVC)) {
            SPKChromeButton *chromeButton = nil;
            UIBarButtonItem *seenButton = SPKChromeBarButtonItem(self, @selector(seenButtonHandler:), &chromeButton);
            [chromeButton setIconResource:kSPKSeenMessagesBarIconResource pointSize:24.0];
            seenButton.accessibilityIdentifier = @"spk-seen-btn";
            chromeButton.bubbleColor = UIColor.clearColor;
            chromeButton.iconTint = UIColor.labelColor;
            chromeButton.menu = SPKDirectSeenButtonMenu(nearestVC);
            chromeButton.showsMenuAsPrimaryAction = NO;
            chromeButton.menuWillDisplayHandler = ^{ SPKPlayButtonTappedHaptic(); };
            [new_items addObject:seenButton];
        }
    }

    %orig([new_items copy]);
}

%new - (void)seenButtonHandler:(UIBarButtonItem *)sender {
SPKPlayButtonTappedHaptic();
UIViewController *nearestVC = [SPKUtils nearestViewControllerForView:self];
if ([nearestVC isKindOfClass:%c(IGDirectThreadViewController)]) {
    if (SPKMarkDirectThreadMessagesAsSeen(nearestVC)) {
        SPKNotify(kSPKNotificationThreadMessagesMarkSeen, @"Marked messages as seen", nil, @"circle_check_filled", SPKNotificationToneSuccess);
    } else {
        SPKNotify(kSPKNotificationThreadMessagesMarkSeen, @"Unable to mark messages as seen", nil, @"error_filled", SPKNotificationToneError);
    }
}
}
%end

%hook IGDirectThreadViewController
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    if (!SPKDirectSeenHooksNeeded())
        return;
    SPKDirectRememberActiveThreadContextForController(self);
}

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    if (!SPKDirectSeenHooksNeeded())
        return;
    SPKDirectRememberActiveThreadContextForController(self);
    // The open chat, needed when the setting changes.
    SPKThreadSeenBubbleActiveVC = self;
    if (SPKThreadSeenBubbleEnabled()) {
        // In its usual place at first.
        UIView *existing = SPKThreadSeenBubbleContainer(self);
        if (existing)
            SPKSetThreadSeenBubbleDisplaced(existing, NO);
        SPKInstallThreadSeenBubble(self, YES);
        SPKEnsureThreadSeenKeyboardObserver(self);
        SPKEnsureThreadSeenScrollWatcher(self);
        SPKUpdateThreadSeenBubbleVisibility(self, NO);
    }
}

- (void)viewDidLayoutSubviews {
    %orig;
    // Moves the button only.
    if (SPKThreadSeenBubbleEnabled()) {
        SPKLayoutThreadSeenBubble(self);
        // A sheet opens or closes without the keyboard.
        SPKUpdateThreadSeenBubbleVisibility(self, YES);
    }
}

// Hides while typing, and comes back when the field is empty.
- (void)composer:(id)composer didChangeToText:(id)text mode:(id)mode {
    %orig;
    if (SPKThreadSeenBubbleEnabled())
        SPKUpdateThreadSeenBubbleVisibility(self, YES);
    // Marks as seen when typing starts, once.
    if (SPKAutoSeenOnTypingEnabled() && SPKThreadComposerTextLength(self) > 0)
        SPKTriggerAutoSeenForSource(self, @"typing");
}

%new - (void)spk_didTapThreadSeenBubble:(UIButton *)sender {
SPKPlayButtonTappedHaptic();
if (SPKMarkDirectThreadMessagesAsSeen(self)) {
    SPKNotify(kSPKNotificationThreadMessagesMarkSeen, @"Marked messages as seen", nil, @"circle_check_filled", SPKNotificationToneSuccess);
} else {
    SPKNotify(kSPKNotificationThreadMessagesMarkSeen, @"Unable to mark messages as seen", nil, @"error_filled", SPKNotificationToneError);
}
// Stays in place after a tap.
}

// Follows the finger, and stays where it is dropped.
%new - (void)spk_threadSeenBubblePanned:(UIPanGestureRecognizer *)pan {
    UIView *container = SPKThreadSeenBubbleContainer(self);
    if (!container)
        return;
    UIView *root = self.view;
    switch (pan.state) {
        case UIGestureRecognizerStateBegan:
        case UIGestureRecognizerStateChanged: {
            SPKSetThreadSeenBubbleDisplaced(container, YES);
            CGPoint t = [pan translationInView:root];
            CGPoint c = container.center;
            c.x += t.x;
            c.y += t.y;
            // Never outside the screen.
            UIEdgeInsets safe = root.safeAreaInsets;
            CGFloat half = CGRectGetWidth(container.bounds) / 2.0;
            CGFloat minX = safe.left + half;
            CGFloat maxX = CGRectGetWidth(root.bounds) - safe.right - half;
            CGFloat minY = safe.top + half;
            CGFloat maxY = CGRectGetHeight(root.bounds) - safe.bottom - half;
            c.x = MAX(minX, MIN(maxX, c.x));
            c.y = MAX(minY, MIN(maxY, c.y));
            container.center = c;
            [pan setTranslation:CGPointZero inView:root];
            [root bringSubviewToFront:container];
            break;
        }
        default:
            break;
    }
}

// Comes back after enough scrolling, counted on the list itself since a finger starts from zero
// each time.
%new - (void)spk_threadSeenScrollPanned:(UIPanGestureRecognizer *)pan {
    UIView *container = SPKThreadSeenBubbleContainer(self);
    if (!container || !SPKThreadSeenBubbleDisplaced(container))
        return;
    UIScrollView *scrollView = [pan.view isKindOfClass:[UIScrollView class]]
                                   ? (UIScrollView *)pan.view : nil;
    if (!scrollView)
        return;
    CGFloat offset = scrollView.contentOffset.y;
    NSNumber *baseline = objc_getAssociatedObject(container, kSPKThreadSeenScrollBaselineKey);
    if (!baseline) {
        // The first movement: notes the position.
        objc_setAssociatedObject(container, kSPKThreadSeenScrollBaselineKey, @(offset),
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (fabs(offset - baseline.doubleValue) > kSPKThreadSeenScrollSnapThreshold)
        SPKSnapThreadSeenBubbleHome(self);
}

- (void)viewDidDisappear:(BOOL)animated {
    if (!SPKDirectSeenHooksNeeded()) {
        %orig;
        return;
    }
    if (self.isMovingFromParentViewController || self.isBeingDismissed || self.parentViewController == nil) {
        SPKDirectClearActiveThreadContextForController(self);
        if (SPKThreadSeenBubbleActiveVC == self)
            SPKThreadSeenBubbleActiveVC = nil;
        SPKRemoveThreadSeenScrollWatcher(self);
    }
    %orig;
}

- (void)dealloc {
    if (SPKDirectSeenHooksNeeded()) {
        SPKDirectClearActiveThreadContextForController(self);
    }
    SPKRemoveThreadSeenKeyboardObserver(self);
    SPKRemoveThreadSeenScrollWatcher(self);
    %orig;
}
%end

// When a chat is marked as seen
%hook IGDirectThreadViewListAdapterDataSource
- (BOOL)shouldUpdateLastSeenMessage {
    if (!SPKDirectManualSeenRulesEnabled())
        return %orig;
    if (SPKDirectManualSeenAppliesToSource(self)) {
        if (kSPKSeenAutoBypassCount > 0) {
            return %orig;
        }
        return false;
    }

    return %orig;
}
%end

%hook IGDirectMessageSenderFeatureController
- (void)sendMessageWithText:(id)text
                       quotedMessageId:(id)quotedMessageId
                      powerupsMetadata:(id)powerupsMetadata
          animatedEmojiCharacterRanges:(id)animatedEmojiCharacterRanges
                   imageGlyphLocations:(id)imageGlyphLocations
                messageSentSpeedMarker:(id)messageSentSpeedMarker
                  localSendSpeedMarker:(id)localSendSpeedMarker
                          foaLSSLogger:(id)foaLSSLogger
                          foaS2SLogger:(id)foaS2SLogger
                          igdS2SLogger:(id)igdS2SLogger
                        e2eloggerLogId:(id)e2eloggerLogId
    richTextFormatActionButtonsPressed:(id)richTextFormatActionButtonsPressed
                expressiveTextMetadata:(id)expressiveTextMetadata {
    BOOL isReply = SPKValueIsPresent(quotedMessageId);
    %orig;
    SPKMarkDirectThreadSeenAfterOutgoingMessage(self, isReply);
}

%end

%end

void SPKInstallMessageSeenButtonHooksIfNeeded(void) {
    if (!SPKDirectManualSeenRulesEnabled() && ![SPKUtils getBoolPref:@"msgs_hide_reels_blend"])
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKMessageSeenButtonHooks,
              IGDirectThreadViewListAdapterDataSource = SPKResolveIGClass(@"IGDirectThreadViewListAdapterDataSource.IGDirectThreadViewListAdapterDataSource"));
        SPKInstallDirectInboxSeenContextMenuHook();
        SPKInstallDirectSeenReceiptGuardIfNeeded();

        // Updates the open chat when the setting changes.
        [[NSNotificationCenter defaultCenter] addObserverForName:SPKMessageSeenButtonPositionDidChangeNotification
                                                          object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:^(__unused NSNotification *note) {
            UIViewController *active = SPKThreadSeenBubbleActiveVC;
            if (active)
                SPKReconcileThreadSeenPlacement(active);
        }];
    });
}
