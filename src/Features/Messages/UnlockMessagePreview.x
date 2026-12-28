#import "../../InstagramHeaders.h"
#import "../../Utils.h"
#import "../../Shared/Messages/SPKDirectInboxMenu.h"
#import <objc/runtime.h>

// Shows Instagram's paid message preview above the menu of a chat, without marking it as seen.

// Instagram leaves this much on both sides of its own preview.
static CGFloat const kSPKMessagePreviewMargin = 16.0;
static char kSPKMessagePreviewChatKey;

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

static UIViewController *SPKMessagePreviewController(NSString *threadId, id session) {
    Class previewClass = %c(_TtC39IGDirectLightweightThreadViewController39IGDirectLightweightThreadViewController);
    if (!session || ![previewClass instancesRespondToSelector:@selector(initWithUserSession:threadId:shouldApplyThreadTheme:onLoadCompletion:)])
        return nil;
    _TtC39IGDirectLightweightThreadViewController39IGDirectLightweightThreadViewController *preview = [[previewClass alloc] initWithUserSession:session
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

%hook _TtC24IGDirectInboxContextMenu35IGDirectInboxContextMenuCoordinator

// A tap on the preview opens the chat. Instagram only does it for the previews it built.
- (void)handlePreviewActionFor:(UIContextMenuConfiguration *)configuration animator:(id<UIContextMenuInteractionCommitAnimating>)animator {
    %orig;
    IGDirectInboxThreadCellViewModel *chat = objc_getAssociatedObject(animator.previewViewController, &kSPKMessagePreviewChatKey);
    if (!chat)
        return;
    id opener = [self threadOpener];
    [animator addCompletion:^{
        if (chat.threadKey && [opener respondsToSelector:@selector(handleThreadNavigationFrom:threadSubtype:)])
            [opener handleThreadNavigationFrom:chat.threadKey threadSubtype:chat.threadMetadata.threadSubtype];
    }];
}

%end

%end

void SPKInstallUnlockMessagePreviewHooksIfEnabled(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKUnlockMessagePreviewHooks);
        SPKDirectInboxMenuSetPreviewSource(^UIContextMenuContentPreviewProvider(SPKDirectThreadContext *context, id viewModel, id coordinator) {
            if (!SPKUnlockMessagePreviewEnabled())
                return nil;
            CGFloat side = [coordinator collectionView].bounds.size.width - 2.0 * kSPKMessagePreviewMargin;
            return ^UIViewController * {
                UIViewController *preview = SPKMessagePreviewController(context.threadId, [SPKUtils activeUserSession]);
                if (side > 0.0)
                    preview.preferredContentSize = CGSizeMake(side, side);
                if (preview)
                    objc_setAssociatedObject(preview, &kSPKMessagePreviewChatKey, viewModel, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                return preview;
            };
        });
        SPKDirectInboxMenuRegisterTransformer(@"message_preview", 0, ^UIMenu *(SPKDirectThreadContext *context, id viewModel, UIMenu *menu) {
            return SPKUnlockMessagePreviewEnabled() ? SPKMessagePreviewMenuByRemovingUpsell(menu) : menu;
        });
        SPKDirectInboxMenuInstallHooksIfNeeded();
    });
}
