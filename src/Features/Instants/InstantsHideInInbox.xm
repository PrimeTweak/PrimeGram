// Hides the Instants at the top of the inbox. The option is read each time.

#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#import "../../InstagramHeaders.h"
#import "../../Utils.h"

static NSString *const kSPKInstantsHideInInboxPref = @"instants_hide_in_inbox";

static NSString *const kSPKInstantsHideInInboxDidChangeNotification = @"SPKInstantsHideInInboxDidChangeNotification";

static BOOL SPKInstantsHideInInboxEnabled(void) {
    return [SPKUtils getBoolPref:kSPKInstantsHideInInboxPref];
}

// The inboxes seen so far, so a change also reaches one behind the settings. Main thread only.
static NSHashTable<UIViewController *> *SPKInstantsSeenInboxes(void) {
    static NSHashTable *table;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        table = [NSHashTable weakObjectsHashTable];
    });
    return table;
}

static void SPKInstantsRememberInbox(UIViewController *inbox) {
    if (NSThread.isMainThread && inbox)
        [SPKInstantsSeenInboxes() addObject:inbox];
}

// The profile uses the same view, so it is removed only when it is in the inbox.
static void SPKInstantsDetachInboxCard(UIViewController *inbox) {
    if (!inbox.isViewLoaded || ![inbox respondsToSelector:@selector(userSession)])
        return;
    IGUserSession *session = [(id)inbox userSession];
    if (![session respondsToSelector:@selector(quickSnapPresentationManager)])
        return;
    id manager = [session quickSnapPresentationManager];
    if (![manager respondsToSelector:@selector(cardView)])
        return;
    UIView *card = [manager cardView];
    if ([card isKindOfClass:UIView.class] && card.superview && [card isDescendantOfView:inbox.view])
        [card removeFromSuperview];
}

%group SPKInstantsHideInInboxHooks
%hook IGDirectInboxSwiftViewController
- (void)tryShowQuickSnapPeek {
    SPKInstantsRememberInbox(self);
    if (SPKInstantsHideInInboxEnabled())
        return SPKInstantsDetachInboxCard(self);
    %orig;
}
%end
%end

// Places the Instants while the inbox scrolls.
static BOOL SPKInstantsHideFromFeature(IGDirectInboxCameraMediaFeature *feature) {
    UIViewController *inbox = [feature viewControllerForCameraMediaCoordinator];
    SPKInstantsRememberInbox(inbox);
    if (!SPKInstantsHideInInboxEnabled())
        return NO;
    SPKInstantsDetachInboxCard(inbox);
    return YES;
}

%group SPKInstantsHideInInboxFeatureHooks
%hook IGDirectInboxCameraMediaFeature
- (void)tryShowQuickSnapPeek {
    if (!SPKInstantsHideFromFeature(self))
        %orig;
}

- (void)layoutQuickSnapPeekIfNeeded {
    if (!SPKInstantsHideFromFeature(self))
        %orig;
}

- (void)cameraMediaCoordinator_layoutQuickSnapPeekIfNeeded {
    if (!SPKInstantsHideFromFeature(self))
        %orig;
}
%end
%end

// This object has no view: the inbox above takes care of it.
%group SPKInstantsHideInInboxCoordinatorHooks
%hook IGDirectInboxCameraMediaCoordinator
- (void)tryShowQuickSnapPeek {
    if (SPKInstantsHideInInboxEnabled())
        return;
    %orig;
}
%end
%end

%group SPKInstantsHideInInboxGateHooks
%hook IGQuickSnapExperimentationHelper
+ (BOOL)isQuicksnapEnabledInInbox:(id)session {
    if (SPKInstantsHideInInboxEnabled())
        return NO;
    return %orig;
}
%end
%end

extern "C" void SPKInstallInstantsHideInInboxHooksIfEnabled(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        // Nothing to do without this part of the inbox.
        Class inbox = SPKDirectInboxClass();
        if (class_getInstanceMethod(inbox, @selector(tryShowQuickSnapPeek)))
            %init(SPKInstantsHideInInboxHooks, IGDirectInboxSwiftViewController = inbox);

        Class feature = SPKResolveIGClass(@"IGDirectInboxCameraMedia.IGDirectInboxCameraMediaFeature");
        if (class_getInstanceMethod(feature, @selector(layoutQuickSnapPeekIfNeeded)))
            %init(SPKInstantsHideInInboxFeatureHooks, IGDirectInboxCameraMediaFeature = feature);

        Class coordinator = SPKResolveIGClass(@"IGDirectInboxCameraMedia.IGDirectInboxCameraMediaCoordinator");
        if (coordinator && class_getInstanceMethod(coordinator, @selector(tryShowQuickSnapPeek)))
            %init(SPKInstantsHideInInboxCoordinatorHooks, IGDirectInboxCameraMediaCoordinator = coordinator);

        Class helper = SPKResolveIGClass(@"IGQuickSnapExperimentation.IGQuickSnapExperimentationHelper");
        if (helper && class_getClassMethod(helper, @selector(isQuicksnapEnabledInInbox:)))
            %init(SPKInstantsHideInInboxGateHooks, IGQuickSnapExperimentationHelper = helper);

        [[NSNotificationCenter defaultCenter] addObserverForName:kSPKInstantsHideInInboxDidChangeNotification
                                                          object:nil
                                                           queue:NSOperationQueue.mainQueue
                                                      usingBlock:^(__unused NSNotification *note) {
                                                          if (!SPKInstantsHideInInboxEnabled())
                                                              return;
                                                          for (UIViewController *inbox in SPKInstantsSeenInboxes().allObjects)
                                                              SPKInstantsDetachInboxCard(inbox);
                                                      }];

    });
}
