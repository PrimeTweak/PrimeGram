#import "../../InstagramHeaders.h"
#import "../../Utils.h"
#import "../../Shared/Messages/SPKDirectInboxMenu.h"
#import <objc/runtime.h>

// Opens Instagram's paid message preview, which shows a chat without marking it as seen.

static inline BOOL SPKUnlockMessagePreviewEnabled(void) {
    return [SPKUtils getBoolPref:@"msgs_unlock_preview"];
}

static UIMenu *SPKMessagePreviewMenuByRemovingUpsell(UIMenu *menu) {
    NSMutableArray<UIMenuElement *> *filteredChildren = [menu.children mutableCopy];
    NSMutableArray<UIAction *> *subtitledActions = [NSMutableArray array];
    for (UIMenuElement *element in menu.children ?: @[]) {
        if ([element isKindOfClass:[UIAction class]] && ((UIAction *)element).subtitle.length > 0)
            [subtitledActions addObject:(UIAction *)element];
    }

    // The row that sells the subscription is the only one with a second line. It is removed
    // when there is exactly one.
    if (subtitledActions.count != 1)
        return menu;

    [filteredChildren removeObjectIdenticalTo:subtitledActions.firstObject];
    return [menu menuByReplacingChildren:filteredChildren];
}

// Keeps the preview from marking the chat as seen.
static void SPKMessagePreviewBypassSeenState(id preview) {
    Ivar ivar = class_getInstanceVariable(object_getClass(preview), "bypassSeenStateUpdate");
    if (!ivar) {
        return;
    }
    *((uint8_t *)(__bridge void *)preview + ivar_getOffset(ivar)) = 1;
}

/// The preview, or nil to let Instagram build its own.
static id SPKMessagePreviewController(id threadId, id session) {
    if (!SPKUnlockMessagePreviewEnabled())
        return nil;

    Class previewClass = NSClassFromString(@"_TtC39IGDirectLightweightThreadViewController39IGDirectLightweightThreadViewController");
    if (!previewClass)
        return nil;

    if (![previewClass instancesRespondToSelector:@selector(initWithUserSession:threadId:shouldApplyThreadTheme:onLoadCompletion:)])
        return nil;
    id preview = [[previewClass alloc] initWithUserSession:session
                                                  threadId:threadId
                                    shouldApplyThreadTheme:YES
                                          onLoadCompletion:nil];
    if (!preview)
        return nil;

    if ([preview respondsToSelector:@selector(setShouldHideHeader:)])
        [preview setShouldHideHeader:YES];
    SPKMessagePreviewBypassSeenState(preview);
    if ([preview respondsToSelector:@selector(setShouldSkipScrollToNewMessagesSeparator:)])
        [preview setShouldSkipScrollToNewMessagesSeparator:YES];
    return preview;
}

%group SPKUnlockMessagePreviewHooks

%hook _TtC29IGConsumerSubsDirectChatPeeks35IGDirectInboxChatPeekPreviewHandler

- (id)previewViewControllerForThreadId:(id)threadId userSession:(id)session containerWidth:(double)width experience:(id)experience {
    return SPKMessagePreviewController(threadId, session) ?: %orig;
}

%end

// Who can use the preview.
%hook _TtC29IGConsumerSubsDirectChatPeeks39IGConsumerSubsDirectChatPeekEligibility

+ (BOOL)isChatPeekFeatureEligibleWithSession:(id)session experience:(id)experience {
    if (SPKUnlockMessagePreviewEnabled()) {
        return YES;
    }
    return %orig;
}

// The offer to subscribe.
+ (BOOL)isUpsellEligibleWithSession:(id)session {
    if (SPKUnlockMessagePreviewEnabled()) {
        return NO;
    }
    return %orig;
}

+ (BOOL)isThreadEligibleForPreview:(id)preview {
    if (SPKUnlockMessagePreviewEnabled()) {
        return YES;
    }
    return %orig;
}

%end

// The explanation shown the first time.
%hook _TtC29IGConsumerSubsDirectChatPeeks37IGConsumerSubsDirectChatPeekNuxHelper

+ (BOOL)shouldShowNuxOnTapWithLauncherSet:(id)set userSession:(id)session {
    if (SPKUnlockMessagePreviewEnabled()) {
        return NO;
    }
    return %orig;
}

%end

// The inbox asks here too.
%hook IGDirectInboxFeatureManager

- (BOOL)_isChatPeekEligibleForThreadId:(id)threadId experience:(id)experience {
    if (SPKUnlockMessagePreviewEnabled()) {
        return YES;
    }
    return %orig;
}

%end

%end

void SPKInstallUnlockMessagePreviewHooksIfEnabled(void) {
    // Nothing to do without this feature.
    if (NSClassFromString(@"_TtC29IGConsumerSubsDirectChatPeeks39IGConsumerSubsDirectChatPeekEligibility") == nil) {
        return;
    }

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKUnlockMessagePreviewHooks);
        SPKDirectInboxMenuRegisterTransformer(@"message_preview", 0, ^UIMenu *(SPKDirectThreadContext *context, id viewModel, UIMenu *menu) {
            return SPKUnlockMessagePreviewEnabled() ? SPKMessagePreviewMenuByRemovingUpsell(menu) : menu;
        });
        SPKDirectInboxMenuInstallHooksIfNeeded();
    });
}
