#import <objc/message.h>
#import <objc/runtime.h>
#import <os/lock.h>
#import <substrate.h>

#import "../../Shared/Messages/SPKDirectSeenContext.h"
#import "../../Shared/UI/SPKNotificationCenter.h"
#import "../../Utils.h"
#import "DirectSeenReceiptGuard.h"

// Every read receipt goes through here. One that was not asked for is dropped, and a message
// says so.

static const NSTimeInterval kSPKSeenReceiptGuardAllowDuration = 2.0;
static const NSTimeInterval kSPKSeenReceiptGuardNotifyInterval = 60.0;
static NSString *const kSPKSeenReceiptGuardAnyThread = @"*";

static os_unfair_lock SPKSeenReceiptGuardLock = OS_UNFAIR_LOCK_INIT;
static CFAbsoluteTime SPKSeenReceiptGuardAllowedUntil = 0;
static NSMutableDictionary<NSString *, NSNumber *> *SPKSeenReceiptGuardLastNotified = nil;

// For every chat: the chat of the receipt cannot always be compared with the one on screen.
void SPKDirectSeenReceiptGuardAllow(void) {
    os_unfair_lock_lock(&SPKSeenReceiptGuardLock);
    SPKSeenReceiptGuardAllowedUntil = CFAbsoluteTimeGetCurrent() + kSPKSeenReceiptGuardAllowDuration;
    os_unfair_lock_unlock(&SPKSeenReceiptGuardLock);
}

static BOOL SPKSeenReceiptGuardIsAllowed(void) {
    os_unfair_lock_lock(&SPKSeenReceiptGuardLock);
    BOOL allowed = SPKSeenReceiptGuardAllowedUntil > CFAbsoluteTimeGetCurrent();
    os_unfair_lock_unlock(&SPKSeenReceiptGuardLock);
    return allowed;
}

// When the option is on, every chat except the listed ones; when off, only the listed ones.
static BOOL SPKSeenReceiptGuardCoversThreadId(NSString *threadId) {
    BOOL manualSeenEnabled = [SPKUtils getBoolPref:@"msgs_manual_seen"];
    if (threadId.length == 0 || SPKDirectManualSeenThreadCount(manualSeenEnabled) == 0)
        return manualSeenEnabled;
    BOOL listed = SPKDirectManualSeenListContainsThreadId(threadId, manualSeenEnabled);
    return manualSeenEnabled ? !listed : listed;
}

// YES for a read receipt. Reactions and other updates pass through here too.
static BOOL SPKSeenReceiptGuardIsReceipt(id update) {
    return [SPKUtils getIvarForObj:update name:"_markSeen_type"] != nil;
}

// Finds the number of the chat.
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
static BOOL SPKSeenReceiptGuardShouldBlock(id update, id threadKey) {
    if (!SPKSeenReceiptGuardIsReceipt(update))
        return NO;
    NSString *threadId = SPKSeenReceiptGuardThreadId(threadKey);
    // For an unknown chat, the general setting decides.
    if (!SPKSeenReceiptGuardCoversThreadId(threadId))
        return NO;
    if (SPKSeenReceiptGuardIsAllowed())
        return NO;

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
    if (SPKSeenReceiptGuardShouldBlock(update, threadKey))
        return nil;
    return SPKSeenReceiptGuardOrigSendUpdate(self, _cmd, update, messageId, threadKey, clientContext, sentDate, productType, foaLogger, igdLogger, isTAMMessage,
                                             isInstamadillo, isInstamadilloTTLC);
}

static id (*SPKSeenReceiptGuardOrigSendBatch)(id, SEL, id, id, id, id) = NULL;

static id SPKSeenReceiptGuardSendBatch(id self, SEL _cmd, id update, id messageIds, id threadKey, id clientContexts) {
    if (SPKSeenReceiptGuardShouldBlock(update, threadKey))
        return nil;
    return SPKSeenReceiptGuardOrigSendBatch(self, _cmd, update, messageIds, threadKey, clientContexts);
}

void SPKInstallDirectSeenReceiptGuardIfNeeded(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        Class service = NSClassFromString(@"IGDirectOutgoingUpdateService");
        SEL single = NSSelectorFromString(@"sendMessageUpdate:messageId:threadKey:originalMessageClientContext:sentDate:productType:foaS2SLogger:igdS2SLogger:isTAMMessage:isInstamadillo:isInstamadilloTTLC:");
        SEL batch = NSSelectorFromString(@"sendBatchMessageUpdate:messageIds:threadKey:messageClientContexts:");
        if (service && class_getInstanceMethod(service, single))
            MSHookMessageEx(service, single, (IMP)SPKSeenReceiptGuardSendUpdate, (IMP *)&SPKSeenReceiptGuardOrigSendUpdate);
        if (service && class_getInstanceMethod(service, batch))
            MSHookMessageEx(service, batch, (IMP)SPKSeenReceiptGuardSendBatch, (IMP *)&SPKSeenReceiptGuardOrigSendBatch);
    });
}
