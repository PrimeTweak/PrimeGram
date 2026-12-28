#import "SPKWebLinkOpener.h"

#import <SafariServices/SafariServices.h>

#import "../../Utils.h"
#import "../UI/SPKSheet.h"

NSString *const SPKWebLinkOpenModeInstagram = @"instagram";
NSString *const SPKWebLinkOpenModeInApp = @"in_app";
NSString *const SPKWebLinkOpenModeSafari = @"safari";
NSString *const SPKWebLinkOpenModeAsk = @"ask";

NSString *SPKLinkOpeningModeSetting(void) {
    NSString *mode = [SPKUtils getStringPref:@"general_link_opening_mode"];
    return mode.length > 0 ? mode : @"default";
}

NSString *SPKBrowserLinkOpeningMode(void) {
    NSString *mode = SPKLinkOpeningModeSetting();
    return [mode isEqualToString:@"default"] ? SPKWebLinkOpenModeInstagram : mode;
}

NSString *SPKTappableLinkOpeningMode(void) {
    NSString *mode = SPKLinkOpeningModeSetting();
    return [mode isEqualToString:@"default"] ? SPKWebLinkOpenModeInApp : mode;
}

BOOL SPKWebLinkIsWebURL(NSURL *url) {
    NSString *scheme = url.scheme.lowercaseString;
    return url.host.length > 0 && ([scheme isEqualToString:@"http"] || [scheme isEqualToString:@"https"]);
}

static BOOL SPKWebLinkHostMatches(NSString *host, NSArray<NSString *> *domains) {
    NSString *lowered = host.lowercaseString;
    for (NSString *domain in domains) {
        if ([lowered isEqualToString:domain] || [lowered hasSuffix:[@"." stringByAppendingString:domain]])
            return YES;
    }
    return NO;
}

BOOL SPKWebLinkIsMetaOwnedURL(NSURL *url) {
    static NSArray<NSString *> *domains;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        domains = @[ @"instagram.com", @"facebook.com", @"fb.com", @"fb.me", @"meta.com", @"messenger.com", @"threads.net", @"threads.com", @"whatsapp.com" ];
    });
    return url.host.length > 0 && SPKWebLinkHostMatches(url.host, domains);
}

// The real address is inside this one.
static NSURL *SPKWebLinkUnwrappedRedirect(NSURL *url) {
    NSString *host = url.host.lowercaseString;
    if (![host isEqualToString:@"l.instagram.com"] && ![host isEqualToString:@"l.facebook.com"] && ![host isEqualToString:@"lm.facebook.com"])
        return url;
    NSURLComponents *components = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
    for (NSURLQueryItem *item in components.queryItems) {
        if (![item.name isEqualToString:@"u"] || item.value.length == 0)
            continue;
        NSURL *destination = [NSURL URLWithString:item.value];
        return SPKWebLinkIsWebURL(destination) ? destination : url;
    }
    return url;
}

static BOOL SPKWebLinkIsTrackingQueryItem(NSString *name) {
    static NSSet<NSString *> *names;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        names = [NSSet setWithArray:@[ @"fbclid", @"igsh", @"igshid", @"ig_rid", @"ig_mid", @"mibextid", @"gclid", @"aem" ]];
    });
    NSString *lowered = name.lowercaseString;
    return [names containsObject:lowered] || [lowered hasPrefix:@"utm_"];
}

NSURL *SPKWebLinkCleanedURL(NSURL *url) {
    if (!SPKWebLinkIsWebURL(url))
        return url;
    NSURL *destination = SPKWebLinkUnwrappedRedirect(url);
    NSURLComponents *components = [NSURLComponents componentsWithURL:destination resolvingAgainstBaseURL:NO];
    // Kept as written, or a "+" would become a space.
    NSArray<NSURLQueryItem *> *items = components.percentEncodedQueryItems;
    if (items.count == 0)
        return destination;

    NSMutableArray<NSURLQueryItem *> *kept = [NSMutableArray arrayWithCapacity:items.count];
    for (NSURLQueryItem *item in items) {
        if (!SPKWebLinkIsTrackingQueryItem(item.name.stringByRemovingPercentEncoding ?: item.name))
            [kept addObject:item];
    }
    if (kept.count == items.count)
        return destination;
    components.percentEncodedQueryItems = kept.count > 0 ? kept : nil;
    return components.URL ?: destination;
}

static void SPKPresentSafariViewController(NSURL *url, UIViewController *presenter) {
    if (!presenter || !presenter.view.window) {
        [SPKUtils openURL:url];
        return;
    }
    SFSafariViewControllerConfiguration *configuration = [SFSafariViewControllerConfiguration new];
    configuration.entersReaderIfAvailable = NO;
    SFSafariViewController *browser = [[SFSafariViewController alloc] initWithURL:url configuration:configuration];
    browser.dismissButtonStyle = SFSafariViewControllerDismissButtonStyleClose;
    [presenter presentViewController:browser animated:YES completion:nil];
}

BOOL SPKWebLinkConfirmationEnabled(void) {
    return [SPKUtils getBoolPref:@"general_confirm_open_link"];
}

static void SPKOpenConfirmedWebLink(NSURL *url, NSString *mode, UIViewController *presenter, dispatch_block_t instagramHandler) {

    if ([mode isEqualToString:SPKWebLinkOpenModeInstagram] && instagramHandler) {
        instagramHandler();
        return;
    }
    if ([mode isEqualToString:SPKWebLinkOpenModeSafari]) {
        [SPKUtils openURL:url];
        return;
    }
    if (![mode isEqualToString:SPKWebLinkOpenModeAsk] || !presenter) {
        SPKPresentSafariViewController(url, presenter);
        return;
    }

    NSMutableArray<SPKSetting *> *actions = [NSMutableArray arrayWithObjects:
                                                                SPKSheetAction(@"In-app Safari", SPKSettingsIcon(@"compass"), ^{
                                                                    SPKPresentSafariViewController(url, presenter);
                                                                }),
                                                                SPKSheetAction(@"Safari", SPKSettingsIcon(@"external_link"), ^{
                                                                    [SPKUtils openURL:url];
                                                                }),
                                                                nil];
    if (instagramHandler)
        [actions addObject:SPKSheetAction(@"Instagram browser", SPKSettingsIcon(@"web"), instagramHandler)];
    SPKPresentActionSheet(presenter, [@"Open " stringByAppendingString:url.host ?: @"link"], actions);
}

void SPKOpenWebLink(NSURL *url, NSString *mode, UIViewController *presenter, dispatch_block_t instagramHandler) {
    if (!SPKWebLinkIsWebURL(url))
        return;
    // The list of browsers is already a question.
    BOOL asksForBrowser = [mode isEqualToString:SPKWebLinkOpenModeAsk] && presenter;
    if (asksForBrowser || !SPKWebLinkConfirmationEnabled() || SPKWebLinkIsMetaOwnedURL(url)) {
        SPKOpenConfirmedWebLink(url, mode, presenter, instagramHandler);
        return;
    }
    [SPKUtils showConfirmation:^{
        SPKOpenConfirmedWebLink(url, mode, presenter, instagramHandler);
    }
                         title:@"Open this link"
                       message:url.absoluteString];
}
