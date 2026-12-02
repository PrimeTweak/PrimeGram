#import <objc/message.h>
#import <objc/runtime.h>
#import <os/lock.h>
#import <substrate.h>

#import "../../Shared/Messages/SPKDirectSeenContext.h"
#import "../../Shared/UI/SPKNotificationCenter.h"
#import "../../Utils.h"
#import "DirectSeenReceiptGuard.h"

// Every read receipt leaves through IGDirectOutgoingUpdateService as an update with its
// mark-seen field set. A receipt for a chat that manual seen covers is dropped unless Sparkle
// opened a window for it just before; a dropped receipt is logged with its caller and shown once.

static const NSTimeInterval kSPKSeenReceiptGuardAllowDuration = 2.0;
static const NSTimeInterval kSPKSeenReceiptGuardNotifyInterval = 60.0;
static NSString *const kSPKSeenReceiptGuardAnyThread = @"*";

static os_unfair_lock SPKSeenReceiptGuardLock = OS_UNFAIR_LOCK_INIT;
static CFAbsoluteTime SPKSeenReceiptGuardAllowedUntil = 0;
static NSString *SPKSeenReceiptGuardAllowedThreadId = nil;
static NSMutableDictionary<NSString *, NSNumber *> *SPKSeenReceiptGuardLastNotified = nil;

// The window covers every chat: the receipt's chat id comes from Instagram's thread key,
// and a mismatch with the chat Sparkle resolved must never block the eye button.
void SPKDirectSeenReceiptGuardAllow(NSString *threadId) {
    os_unfair_lock_lock(&SPKSeenReceiptGuardLock);
    SPKSeenReceiptGuardAllowedUntil = CFAbsoluteTimeGetCurrent() + kSPKSeenReceiptGuardAllowDuration;
    SPKSeenReceiptGuardAllowedThreadId = [threadId copy];
    os_unfair_lock_unlock(&SPKSeenReceiptGuardLock);
}

static BOOL SPKSeenReceiptGuardIsAllowed(NSString *threadId) {
    os_unfair_lock_lock(&SPKSeenReceiptGuardLock);
    BOOL allowed = SPKSeenReceiptGuardAllowedUntil > CFAbsoluteTimeGetCurrent();
    NSString *expected = SPKSeenReceiptGuardAllowedThreadId;
    os_unfair_lock_unlock(&SPKSeenReceiptGuardLock);
    if (allowed && expected.length > 0 && threadId.length > 0 && ![expected isEqualToString:threadId])
        SPKLog(@"Messages", @"[Sparkle SeenGuard] Allowed receipt for another chat expected=%@ thread=%@", expected, threadId);
    return allowed;
}

// Manual seen covers a chat by default when it is on, and only listed chats when it is off.
static BOOL SPKSeenReceiptGuardCoversThreadId(NSString *threadId) {
    BOOL manualSeenEnabled = [SPKUtils getBoolPref:@"msgs_manual_seen"];
    if (threadId.length == 0 || SPKDirectManualSeenThreadCount(manualSeenEnabled) == 0)
        return manualSeenEnabled;
    BOOL listed = SPKDirectManualSeenListContainsThreadId(threadId, manualSeenEnabled);
    return manualSeenEnabled ? !listed : listed;
}

// The update's mark-seen field: set for a read receipt, nil for reactions, unsends and the
// other message updates that share this path.
static BOOL SPKSeenReceiptGuardIsReceipt(id update) {
    return [SPKUtils getIvarForObj:update name:"_markSeen_type"] != nil;
}

// IGDirectThreadKey → IGDirectDjangoThreadIdentifier → server thread id.
static NSString *SPKSeenReceiptGuardThreadId(id threadKey) {
    id identifier = [SPKUtils getIvarForObj:threadKey name:"_djangoThread_identifier"];
    id threadId = [SPKUtils getIvarForObj:identifier name:"_serverThread_threadId"];
    if ([threadId isKindOfClass:NSString.class] && [threadId length] > 0)
        return threadId;
    SEL selector = NSSelectorFromString(@"threadId");
    if ([threadKey respondsToSelector:selector]) {
        threadId = ((id (*)(id, SEL))objc_msgSend)(threadKey, selector);
        if ([threadId isKindOfClass:NSString.class] && [threadId length] > 0)
            return threadId;
    }
    return nil;
}

// YES when the receipt must not leave.
static BOOL SPKSeenReceiptGuardShouldBlock(id update, id threadKey, NSString *path) {
    if (!SPKSeenReceiptGuardIsReceipt(update))
        return NO;
    NSString *threadId = SPKSeenReceiptGuardThreadId(threadKey);
    // Without a chat id the global setting decides, as for any chat not listed.
    if (!SPKSeenReceiptGuardCoversThreadId(threadId))
        return NO;
    if (SPKSeenReceiptGuardIsAllowed(threadId)) {
        SPKLog(@"Messages", @"[Sparkle SeenGuard] Receipt sent by Sparkle path=%@ thread=%@", path, threadId ?: @"(unknown)");
        return NO;
    }

    NSArray<NSString *> *stack = [NSThread callStackSymbols];
    SPKLog(@"Messages", @"[Sparkle SeenGuard] BLOCKED receipt path=%@ thread=%@ key=%@ caller=%@", path, threadId ?: @"(unknown)",
           NSStringFromClass([threadKey class]), [[stack subarrayWithRange:NSMakeRange(0, MIN((NSUInteger)12, stack.count))] componentsJoinedByString:@" | "]);

    NSString *notifyKey = threadId ?: kSPKSeenReceiptGuardAnyThread;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    os_unfair_lock_lock(&SPKSeenReceiptGuardLock);
    if (!SPKSeenReceiptGuardLastNotified)
        SPKSeenReceiptGuardLastNotified = [NSMutableDictionary dictionary];
    BOOL notify = now - [SPKSeenReceiptGuardLastNotified[notifyKey] doubleValue] > kSPKSeenReceiptGuardNotifyInterval;
    if (notify)
        SPKSeenReceiptGuardLastNotified[notifyKey] = @(now);
    os_unfair_lock_unlock(&SPKSeenReceiptGuardLock);
    if (notify) {
        dispatch_async(dispatch_get_main_queue(), ^{
            SPKNotify(kSPKNotificationDirectSeenReceiptBlocked, @"Seen receipt blocked", @"Instagram tried to send one on its own",
                      @"eye_off", SPKNotificationToneError);
        });
    }
    return YES;
}

static id (*SPKSeenReceiptGuardOrigSendUpdate)(id, SEL, id, id, id, id, id, long long, id, id, BOOL, BOOL, BOOL) = NULL;

static id SPKSeenReceiptGuardSendUpdate(id self, SEL _cmd, id update, id messageId, id threadKey, id clientContext, id sentDate, long long productType,
                                        id foaLogger, id igdLogger, BOOL isTAMMessage, BOOL isInstamadillo, BOOL isInstamadilloTTLC) {
    if (SPKSeenReceiptGuardShouldBlock(update, threadKey, @"single"))
        return nil;
    return SPKSeenReceiptGuardOrigSendUpdate(self, _cmd, update, messageId, threadKey, clientContext, sentDate, productType, foaLogger, igdLogger, isTAMMessage,
                                             isInstamadillo, isInstamadilloTTLC);
}

static id (*SPKSeenReceiptGuardOrigSendBatch)(id, SEL, id, id, id, id) = NULL;

static id SPKSeenReceiptGuardSendBatch(id self, SEL _cmd, id update, id messageIds, id threadKey, id clientContexts) {
    if (SPKSeenReceiptGuardShouldBlock(update, threadKey, @"batch"))
        return nil;
    return SPKSeenReceiptGuardOrigSendBatch(self, _cmd, update, messageIds, threadKey, clientContexts);
}

void SPKInstallDirectSeenReceiptGuardIfNeeded(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        Class service = NSClassFromString(@"IGDirectOutgoingUpdateService");
        SEL single = NSSelectorFromString(@"sendMessageUpdate:messageId:threadKey:originalMessageClientContext:sentDate:productType:foaS2SLogger:igdS2SLogger:isTAMMessage:isInstamadillo:isInstamadilloTTLC:");
        SEL batch = NSSelectorFromString(@"sendBatchMessageUpdate:messageIds:threadKey:messageClientContexts:");
        BOOL singleHooked = service && class_getInstanceMethod(service, single);
        BOOL batchHooked = service && class_getInstanceMethod(service, batch);
        if (singleHooked)
            MSHookMessageEx(service, single, (IMP)SPKSeenReceiptGuardSendUpdate, (IMP *)&SPKSeenReceiptGuardOrigSendUpdate);
        if (batchHooked)
            MSHookMessageEx(service, batch, (IMP)SPKSeenReceiptGuardSendBatch, (IMP *)&SPKSeenReceiptGuardOrigSendBatch);

        // What the guard reads off each send: an Instagram update that moves it shows up here.
        Class action = NSClassFromString(@"IGDirectMessageOutgoingUpdateAction");
        Class threadKey = NSClassFromString(@"IGDirectThreadKey");
        Class identifier = NSClassFromString(@"IGDirectDjangoThreadIdentifier");
        BOOL markSeenField = action && class_getInstanceVariable(action, "_markSeen_type");
        BOOL threadKeyField = threadKey && class_getInstanceVariable(threadKey, "_djangoThread_identifier");
        BOOL threadIdField = identifier && class_getInstanceVariable(identifier, "_serverThread_threadId");
        SPKLog(@"Messages", @"[Sparkle SeenGuard] Installed single=%d batch=%d markSeen=%d threadKey=%d threadId=%d", singleHooked, batchHooked, markSeenField,
               threadKeyField, threadIdField);
    });
}
