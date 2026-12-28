// Opens links in Safari instead of Instagram's browser, without the tracking part. A link is
// caught at the tap, when the browser opens, or when it appears.

#import <objc/message.h>
#import <objc/runtime.h>

#import "../../InstagramHeaders.h"
#import "../../Shared/Links/SPKWebLinkOpener.h"
#import "../../Utils.h"

static const void *kSPKBrowserSessionRoutedKey = &kSPKBrowserSessionRoutedKey;
static const void *kSPKBrowserNavigationPendingURLKey = &kSPKBrowserNavigationPendingURLKey;
static const void *kSPKBrowserContainerHandledKey = &kSPKBrowserContainerHandledKey;
static const void *kSPKBrowserSessionMarkedURLKey = &kSPKBrowserSessionMarkedURLKey;

// Found once, to keep the check fast for every screen.
static Class gSPKBrowserNavigationControllerClass = Nil;
static Class gSPKBrowserViewControllerClass = Nil;

// Set while Instagram opens a link that was already answered.
static IGBrowserSession *gSPKBrowserReplaySession = nil;

// Approves one opening only, for one address, since Instagram reuses these objects.
static NSString *SPKBrowserMarkedURL(IGBrowserSession *session) {
    id marked = objc_getAssociatedObject(session, kSPKBrowserSessionMarkedURLKey);
    return [marked isKindOfClass:[NSString class]] ? marked : nil;
}

static void SPKBrowserMarkSession(IGBrowserSession *session, NSString *urlString) {
    if (!session)
        return;
    objc_setAssociatedObject(session, kSPKBrowserSessionRoutedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(session, kSPKBrowserSessionMarkedURLKey, urlString, OBJC_ASSOCIATION_COPY_NONATOMIC);
}

static void SPKBrowserClearSessionMark(IGBrowserSession *session) {
    if (!session)
        return;
    objc_setAssociatedObject(session, kSPKBrowserSessionRoutedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(session, kSPKBrowserSessionMarkedURLKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
}

static void SPKBrowserClearContainerMark(UIViewController *container) {
    if (!container)
        return;
    objc_setAssociatedObject(container, kSPKBrowserContainerHandledKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static id SPKBrowserSessionObject(id session, SEL getter, const char *ivarName) {
    if ([session respondsToSelector:getter])
        return ((id (*)(id, SEL))objc_msgSend)(session, getter);
    Ivar ivar = class_getInstanceVariable([session class], ivarName);
    return ivar ? object_getIvar(session, ivar) : nil;
}

// The address of the link, or nil.
static NSURL *SPKBrowserSessionPickedURL(IGBrowserSession *session) {
    if (!session)
        return nil;
    NSURLRequest *request = SPKBrowserSessionObject(session, NSSelectorFromString(@"urlRequest"), "_urlRequest");
    NSURL *rawURL = [request isKindOfClass:[NSURLRequest class]] ? request.URL : nil;
    id destination = SPKBrowserSessionObject(session, NSSelectorFromString(@"destinationURL"), "_destinationURL");
    NSURL *destinationURL = [destination isKindOfClass:[NSURL class]] ? destination : nil;
    return SPKWebLinkIsWebURL(rawURL) ? rawURL : destinationURL;
}

// The address to open outside, or nil when Instagram's browser is needed, for sign-ins, forms
// and Meta pages.
static NSURL *SPKBrowserSessionReroutableURL(IGBrowserSession *session, NSURL *picked) {
    if (!session)
        return nil;
    id webAuth = SPKBrowserSessionObject(session, @selector(webAuthenticationRequest), "_webAuthenticationRequest");
    id leadForm = SPKBrowserSessionObject(session, @selector(leadGenFormId), "_leadGenFormId");
    id scriptHandler = SPKBrowserSessionObject(session, NSSelectorFromString(@"scriptMessageHandler"), "_scriptMessageHandler");
    if (webAuth || leadForm || scriptHandler) {
        return nil;
    }

    if (!SPKWebLinkIsWebURL(picked))
        return nil;

    NSURL *cleaned = SPKWebLinkCleanedURL(picked);
    if (!SPKWebLinkIsWebURL(cleaned) || SPKWebLinkIsMetaOwnedURL(cleaned)) {
        return nil;
    }
    return cleaned;
}

static UIViewController *SPKBrowserLinkPresenter(UIViewController *candidate) {
    UIViewController *presenter = candidate.view.window ? candidate : topMostController();
    for (NSUInteger depth = 0; depth < 8; depth++) {
        UIViewController *presented = presenter.presentedViewController;
        if (!presented || presented.isBeingDismissed)
            break;
        presenter = presented;
    }
    return presenter;
}

static BOOL SPKBrowserIsKnownContainer(UIViewController *vc) {
    return (gSPKBrowserNavigationControllerClass && [vc isKindOfClass:gSPKBrowserNavigationControllerClass]) ||
           (gSPKBrowserViewControllerClass && [vc isKindOfClass:gSPKBrowserViewControllerClass]);
}

// The address that still needs an answer, or nil to let the browser open.
static NSURL *SPKBrowserRerouteURL(UIViewController *container, NSString *mode) {
    if (objc_getAssociatedObject(container, kSPKBrowserContainerHandledKey))
        return nil;
    IGBrowserSession *session = nil;
    if ([(id)container respondsToSelector:@selector(browserSession)])
        session = [(id)container browserSession];
    if (!session || [mode isEqualToString:SPKWebLinkOpenModeInstagram])
        return nil;
    NSURL *picked = SPKBrowserSessionPickedURL(session);
    NSString *marked = SPKBrowserMarkedURL(session);
    if (marked.length > 0 && picked && [marked isEqualToString:picked.absoluteString]) {
        SPKBrowserClearSessionMark(session);
        objc_setAssociatedObject(container, kSPKBrowserContainerHandledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return nil;
    }
    SPKBrowserClearSessionMark(session);
    NSURL *url = SPKBrowserSessionReroutableURL(session, picked);
    return url;
}

%group SPKBrowserLinkRoutingHooks

%hook IGBrowserController
- (void)presentBrowserWithBrowserSession:(IGBrowserSession *)session viewController:(UIViewController *)controller presentingPanGesture:(id)gesture forceFreshLoad:(BOOL)forceFreshLoad {
    NSString *mode = SPKBrowserLinkOpeningMode();
    // Kept until the question is answered.
    IGBrowserController *spkController = (IGBrowserController *)self;
    // Already answered: Instagram's browser opens.
    if (session && session == gSPKBrowserReplaySession) {
        gSPKBrowserReplaySession = nil;
        %orig;
        return;
    }
    // Every tap asks again.
    SPKBrowserClearSessionMark(session);

    if ([mode isEqualToString:SPKWebLinkOpenModeInstagram] && !SPKWebLinkConfirmationEnabled()) {
        %orig;
        return;
    }

    NSURL *picked = SPKBrowserSessionPickedURL(session);
    NSURL *url = SPKBrowserSessionReroutableURL(session, picked);
    if (!url) {
        %orig;
        return;
    }

    SPKOpenWebLink(url, mode, SPKBrowserLinkPresenter(controller), ^{
        (void)spkController;
        // Lets the browser that opens next pass.
        SPKBrowserMarkSession(session, picked.absoluteString);
        gSPKBrowserReplaySession = session;
        %orig(session, controller, gesture, forceFreshLoad);
        gSPKBrowserReplaySession = nil;
    });
}
%end

// Catches a browser opened another way, before its page loads.
%hook UIViewController
- (void)presentViewController:(UIViewController *)viewControllerToPresent
                     animated:(BOOL)animated
                   completion:(void (^)(void))completion {
    if (SPKBrowserIsKnownContainer(viewControllerToPresent)) {
        NSString *mode = SPKBrowserLinkOpeningMode();
        NSURL *url = SPKBrowserRerouteURL(viewControllerToPresent, mode);
        if (url) {
            UIViewController *presenter = SPKBrowserLinkPresenter((UIViewController *)self);
            SPKOpenWebLink(url, mode, presenter, ^{
                // Lets the approved browser pass.
                objc_setAssociatedObject(viewControllerToPresent, kSPKBrowserContainerHandledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                %orig(viewControllerToPresent, animated, completion);
            });
            return;
        }
    }
    %orig;
}
%end

// Last resort: the browser is hidden, then closed once it has finished opening.
%hook IGBrowserNavigationController
- (void)viewWillAppear:(BOOL)animated {
    IGBrowserNavigationController *browser = (IGBrowserNavigationController *)self;
    IGBrowserSession *session = [browser respondsToSelector:@selector(browserSession)] ? browser.browserSession : nil;
    NSString *mode = SPKBrowserLinkOpeningMode();
    if (objc_getAssociatedObject(self, kSPKBrowserContainerHandledKey) || !browser.isBeingPresented || !session ||
        [mode isEqualToString:SPKWebLinkOpenModeInstagram]) {
        %orig;
        return;
    }
    NSURL *picked = SPKBrowserSessionPickedURL(session);
    NSString *marked = SPKBrowserMarkedURL(session);
    if (marked.length > 0 && picked && [marked isEqualToString:picked.absoluteString]) {
        SPKBrowserClearSessionMark(session);
        objc_setAssociatedObject(self, kSPKBrowserContainerHandledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        %orig;
        return;
    }
    SPKBrowserClearSessionMark(session);
    NSURL *url = SPKBrowserSessionReroutableURL(session, picked);
    if (url) {
        objc_setAssociatedObject(self, kSPKBrowserNavigationPendingURLKey, url, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        browser.view.hidden = YES;
    }
    %orig;
}

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    NSURL *url = objc_getAssociatedObject(self, kSPKBrowserNavigationPendingURLKey);
    if (!url)
        return;
    objc_setAssociatedObject(self, kSPKBrowserNavigationPendingURLKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    UINavigationController *browser = (UINavigationController *)self;
    UIViewController *presenter = browser.presentingViewController;
    NSString *mode = SPKBrowserLinkOpeningMode();
    [browser dismissViewControllerAnimated:NO completion:^{
        browser.view.hidden = NO;
        SPKOpenWebLink(url, mode, SPKBrowserLinkPresenter(presenter), ^{
            // Only after choosing Instagram.
            objc_setAssociatedObject(browser, kSPKBrowserContainerHandledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [SPKBrowserLinkPresenter(presenter) presentViewController:browser animated:YES completion:nil];
        });
    }];
}

// Forgotten when the browser closes, so the next link asks again.
- (void)viewDidDisappear:(BOOL)animated {
    %orig;
    UIViewController *vc = (UIViewController *)self;
    if (vc.isBeingDismissed || vc.isMovingFromParentViewController) {
        IGBrowserNavigationController *browser = (IGBrowserNavigationController *)self;
        IGBrowserSession *session = [browser respondsToSelector:@selector(browserSession)] ? browser.browserSession : nil;
        SPKBrowserClearSessionMark(session);
        SPKBrowserClearContainerMark(self);
    }
}
%end

%end

// The same, for a browser without its frame.
%group SPKBrowserViewControllerHooks

%hook IGBrowserViewController
- (void)viewDidDisappear:(BOOL)animated {
    %orig;
    if (((UIViewController *)self).isBeingDismissed || ((UIViewController *)self).isMovingFromParentViewController) {
        IGBrowserSession *session = [(id)self respondsToSelector:@selector(browserSession)] ? [(id)self browserSession] : nil;
        SPKBrowserClearSessionMark(session);
        SPKBrowserClearContainerMark((UIViewController *)self);
    }
}
%end

%end

extern "C" void SPKInstallBrowserLinkRoutingHooksIfNeeded(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        Class controllerClass = NSClassFromString(@"IGBrowserController");
        Class navigationClass = NSClassFromString(@"IGBrowserNavigationController");
        Class browserVCClass = NSClassFromString(@"IGBrowserViewController");
        if (!controllerClass || !navigationClass) {
            return;
        }
        gSPKBrowserNavigationControllerClass = navigationClass;
        gSPKBrowserViewControllerClass = browserVCClass;
        %init(SPKBrowserLinkRoutingHooks,
              IGBrowserController = controllerClass,
              IGBrowserNavigationController = navigationClass);
        if (browserVCClass)
            %init(SPKBrowserViewControllerHooks, IGBrowserViewController = browserVCClass);
    });
}
