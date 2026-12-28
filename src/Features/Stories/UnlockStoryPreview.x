#import "../../InstagramHeaders.h"
#import "../../Utils.h"

// Opens Instagram's paid story preview, which shows a story without appearing among its
// viewers. Instagram already has everything; it only checks the subscription.

static inline BOOL SPKUnlockStoryPreviewEnabled(void) {
    return [SPKUtils getBoolPref:@"stories_unlock_preview"];
}

// Replaces the offer to subscribe by the real preview.
static Class SPKStoryPeekModeClass(void) {
    return objc_getClass("_TtC31IGConsumerSubsStoryPeekManaging31IGConsumerSubsStoryPeekModeObjc");
}

static Class SPKStoryPeekDecisionClass(void) {
    Class cls = objc_getClass("_TtC31IGConsumerSubsStoryPeekManaging42IGConsumerSubsStoryPeekEligibilityDecision");
    return [cls instancesRespondToSelector:@selector(initWithIsPeekEligible:isUpsellEligible:)] ? cls : Nil;
}

static id SPKRealStoryPeekMode(id mode) {
    if (!mode || !SPKUnlockStoryPreviewEnabled())
        return mode;
    Class modeClass = SPKStoryPeekModeClass();
    if (!modeClass || ![mode isKindOfClass:modeClass] || ![modeClass respondsToSelector:@selector(peek)])
        return mode;
    id real = [modeClass peek];
    if (!real)
        return mode;
    return real;
}

// Someone else's story, for everyone (0) or for a few people (4). Instagram previews no other
// type.
static BOOL SPKStoryCanBePreviewed(id model) {
    NSNumber *own = [SPKUtils numericValueForObj:model selectorName:@"isCurrentUserReel"];
    NSNumber *type = [SPKUtils numericValueForObj:model selectorName:@"type"];
    return own && !own.boolValue && type && (type.integerValue == 0 || type.integerValue == 4);
}

%group SPKUnlockStoryPreviewHooks

// Instagram has two rows of stories and chooses one for each account. Only this one asks the
// methods below, so it is always the one used.
%hook _TtC28IGStoryTrayControllerFactory28IGStoryTrayControllerFactory
+ (id)makeControllerWithUserSession:(id)session
                     dataController:(id)dataController
                         dataSource:(id)dataSource
                     loggingContext:(id)loggingContext
                    loggingDelegate:(id)loggingDelegate
                         entryPoint:(long long)entryPoint
           traySectionConfiguration:(id)sectionConfiguration
           storyViewerConfiguration:(id)viewerConfiguration
               controllerDataSource:(id)controllerDataSource
                 controllerDelegate:(id)controllerDelegate {
    Class trayClass = objc_getClass("IGStoryTrayController_objc");
    if (!SPKUnlockStoryPreviewEnabled() ||
        ![trayClass instancesRespondToSelector:@selector(initWithUserSession:dataController:dataSource:loggingContext:loggingDelegate:entryPoint:traySectionConfiguration:storyViewerConfiguration:controllerDataSource:controllerDelegate:)])
        return %orig;
    return [[trayClass alloc] initWithUserSession:session
                                   dataController:dataController
                                       dataSource:dataSource
                                   loggingContext:loggingContext
                                  loggingDelegate:loggingDelegate
                                       entryPoint:entryPoint
                         traySectionConfiguration:sectionConfiguration
                         storyViewerConfiguration:viewerConfiguration
                             controllerDataSource:controllerDataSource
                               controllerDelegate:controllerDelegate];
}
%end

%hook _TtC29IGConsumerSubsStoryPeekPlugin30IGConsumerSubsStoryPeekManager

- (void)presentPeekWithReelPK:(id)pk source:(id)source pogPosition:(long long)position peekMode:(id)mode context:(id)context actions:(id)actions presenting:(id)presenting {
    %orig(pk, source, position, SPKRealStoryPeekMode(mode), context, actions, presenting);
}

- (void)presentPeekWithViewModel:(id)model source:(id)source pogPosition:(long long)position peekMode:(id)mode context:(id)context actions:(id)actions presenting:(id)presenting {
    %orig(model, source, position, SPKRealStoryPeekMode(mode), context, actions, presenting);
}

%end

// Instagram stops offering the preview after a few holds, so its answer is only used for the
// other cases.
%hook _TtC23IGConsumerSubsStoryPeek35IGConsumerSubsStoryPeekModeResolver

+ (id)longPressModeForEntryPoint:(long long)point viewModel:(id)model userSession:(id)session {
    if (SPKUnlockStoryPreviewEnabled() && SPKStoryCanBePreviewed(model)) {
        id real = [SPKStoryPeekModeClass() peek];
        if (real)
            return real;
    }
    return SPKRealStoryPeekMode(%orig);
}

+ (id)tapModeForEntryPoint:(long long)point viewModel:(id)model pogPosition:(long long)position userSession:(id)session {
    return SPKRealStoryPeekMode(%orig);
}

%end

// The picture at the top of a post. Without an answer, holding it does nothing.
%hook _TtC35IGFeedItemHeaderControllerStoryPeek46IGConsumerSubsStoryPeekFeedPostHeaderPresenter

- (id)evaluateEligibilityWithReelViewModel:(id)model userSession:(id)session {
    id decision = %orig;
    if (!model || !SPKUnlockStoryPreviewEnabled())
        return decision;
    Class decisionClass = SPKStoryPeekDecisionClass();
    if (!decisionClass)
        return decision;
    if ([decision isKindOfClass:decisionClass] && [decision isPeekEligible])
        return decision;
    return [(_TtC31IGConsumerSubsStoryPeekManaging42IGConsumerSubsStoryPeekEligibilityDecision *)[decisionClass alloc] initWithIsPeekEligible:YES isUpsellEligible:NO];
}

%end

// Any other place.
%hook _TtC23IGConsumerSubsStoryPeek34IGConsumerSubsStoryPeekCoordinator

- (void)launchPeekViewControllerBelow:(id)below viewModel:(id)model story:(id)story peekMode:(id)mode pogPosition:(long long)position from:(id)from gesture:(long long)gesture abortedPeekHandler:(id)handler {
    %orig(below, model, story, SPKRealStoryPeekMode(mode), position, from, gesture, handler);
}

%end

%end

void SPKInstallUnlockStoryPreviewHooksIfEnabled(void) {
    if (!SPKUnlockStoryPreviewEnabled())
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKUnlockStoryPreviewHooks);
    });
}
