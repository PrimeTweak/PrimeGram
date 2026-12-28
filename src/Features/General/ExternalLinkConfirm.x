#import "../../Utils.h"
#import "../../Shared/Links/SPKWebLinkOpener.h"

// Asks before a link leaves Instagram, and shows the real address rather than the text that was
// tapped. The links that open in its own browser are asked in SPKWebLinkOpener.

// Links to Instagram itself open without asking.
static BOOL SPKLinkNeedsConfirmation(NSURL *url) {
    if (!url)
        return NO;
    NSString *scheme = url.scheme.lowercaseString;
    if (![scheme isEqualToString:@"http"] && ![scheme isEqualToString:@"https"])
        return NO;
    NSString *host = url.host.lowercaseString;
    if (!host.length)
        return NO;
    for (NSString *own in @[ @"instagram.com", @"facebook.com", @"threads.net", @"threads.com" ]) {
        if ([host isEqualToString:own] || [host hasSuffix:[@"." stringByAppendingString:own]])
            return NO;
    }
    return YES;
}

%group SPKExternalLinkConfirmHooks

// Every link that leaves the app goes through here.
%hook UIApplication

- (void)openURL:(NSURL *)url options:(NSDictionary *)options completionHandler:(void (^)(BOOL success))completion {
    if ([SPKUtils isOpeningAnsweredURL] || !SPKWebLinkConfirmationEnabled() || !SPKLinkNeedsConfirmation(url)) {
        %orig;
        return;
    }

    [SPKUtils showConfirmation:^{
        [SPKUtils openAnsweredURL:url options:options completion:completion];
    }
        cancelHandler:^{
            if (completion)
                completion(NO);
        }
        title:@"Open this link"
        message:url.absoluteString];
}

%end

%end

void SPKInstallExternalLinkConfirmHooksIfNeeded(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKExternalLinkConfirmHooks);
    });
}
