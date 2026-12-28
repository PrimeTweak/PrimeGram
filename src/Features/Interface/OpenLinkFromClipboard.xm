#import <objc/runtime.h>
#import <limits.h>

#import "../../InstagramHeaders.h"
#import "../../Networking/SPKInstagramAPI.h"
#import "../../Shared/Navigation/SPKTabConfiguration.h"
#import "../../Shared/Navigation/SPKTabHold.h"
#import "../../Shared/UI/SPKNotificationCenter.h"
#import "../../Utils.h"

extern "C" void SPKBeginSavedTabRoutingBypass(void);
extern "C" void SPKEndSavedTabRoutingBypass(void);
FOUNDATION_EXPORT BOOL SPKOpenPostPushMediaURL(NSURL *url,
                                               UIViewController *presentingVC,
                                               void (^fallback)(void),
                                               void (^onDismiss)(void));

static NSString *SPKStringFromClipboardMediaValue(id value) {
    if ([value isKindOfClass:[NSString class]])
        return [(NSString *)value length] > 0 ? value : nil;
    if ([value isKindOfClass:[NSNumber class]])
        return [(NSNumber *)value stringValue];
    return nil;
}

static NSString *SPKClipboardMediaShortcode(NSURL *url) {
    if (!url || ![url.scheme.lowercaseString hasPrefix:@"http"])
        return nil;

    NSArray<NSString *> *components = url.pathComponents;
    for (NSUInteger index = 0; index + 1 < components.count; index++) {
        NSString *component = components[index].lowercaseString;
        if ([component isEqualToString:@"p"] ||
            [component isEqualToString:@"reel"] ||
            [component isEqualToString:@"reels"] ||
            [component isEqualToString:@"tv"]) {
            NSString *shortcode = components[index + 1];
            return shortcode.length > 0 ? shortcode : nil;
        }
    }
    return nil;
}

static NSString *SPKClipboardMediaPKFromShortcode(NSString *shortcode) {
    if (shortcode.length == 0)
        return nil;

    static NSString *alphabet = @"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
    unsigned long long value = 0;
    for (NSUInteger index = 0; index < shortcode.length; index++) {
        NSRange digitRange = [alphabet rangeOfString:[shortcode substringWithRange:NSMakeRange(index, 1)]];
        if (digitRange.location == NSNotFound || value > (ULLONG_MAX - digitRange.location) / 64)
            return nil;
        value = value * 64 + digitRange.location;
    }
    return value > 0 ? [NSString stringWithFormat:@"%llu", value] : nil;
}

static NSURL *SPKClipboardAuthenticatedMediaURL(NSString *fullMediaID) {
    if (fullMediaID.length == 0 || ![fullMediaID containsString:@"_"])
        return nil;
    NSString *encodedID = [fullMediaID stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet];
    return encodedID.length > 0
               ? [NSURL URLWithString:[NSString stringWithFormat:@"instagram://media?id=%@", encodedID]]
               : nil;
}

static NSString *SPKClipboardFullMediaIDFromResponse(NSDictionary *response, NSString *mediaPK) {
    NSDictionary *item = nil;
    id items = response[@"items"];
    if ([items isKindOfClass:[NSArray class]] && [items count] > 0 && [items[0] isKindOfClass:[NSDictionary class]])
        item = items[0];
    if (!item && [response[@"item"] isKindOfClass:[NSDictionary class]])
        item = response[@"item"];
    if (!item && [response[@"media"] isKindOfClass:[NSDictionary class]])
        item = response[@"media"];

    NSString *itemID = SPKStringFromClipboardMediaValue(item[@"id"]);
    if ([itemID containsString:@"_"])
        return itemID;

    NSDictionary *user = [item[@"user"] isKindOfClass:[NSDictionary class]] ? item[@"user"] : nil;
    NSString *ownerPK = SPKStringFromClipboardMediaValue(user[@"pk"] ?: user[@"id"]);
    NSString *resolvedMediaPK = SPKStringFromClipboardMediaValue(item[@"pk"]) ?: mediaPK;
    return resolvedMediaPK.length > 0 && ownerPK.length > 0
               ? [NSString stringWithFormat:@"%@_%@", resolvedMediaPK, ownerPK]
               : nil;
}

static BOOL SPKOpenClipboardURLWithSavedRoutingBypass(NSURL *url) {
    SPKBeginSavedTabRoutingBypass();
    if ([SPKUtils openInstagramMediaURL:url])
        return YES;
    SPKEndSavedTabRoutingBypass();
    return NO;
}

// Opens the post on its own page. The web link would open it in the feed.
static BOOL SPKOpenClipboardMediaLikeGallery(NSURL *webURL) {
    NSString *shortcode = SPKClipboardMediaShortcode(webURL);
    NSString *mediaPK = SPKClipboardMediaPKFromShortcode(shortcode);
    if (mediaPK.length == 0)
        return NO;

    __weak UIViewController *presenter = topMostController();
    [SPKInstagramAPI sendRequestWithMethod:@"GET"
                                      path:[NSString stringWithFormat:@"media/%@/info/", mediaPK]
                                      body:nil
                                completion:^(NSDictionary *response, NSError *error) {
        NSString *fullMediaID = SPKClipboardFullMediaIDFromResponse(response, mediaPK);
        NSURL *mediaURL = SPKClipboardAuthenticatedMediaURL(fullMediaID);
        UIViewController *livePresenter = presenter;
        if (!mediaURL || !livePresenter || !livePresenter.view.window) {
            SPKLog(@"Interface", @"Could not open the copied post in place: %@", error);
            SPKOpenClipboardURLWithSavedRoutingBypass(webURL);
            return;
        }

        void (^legacyFallback)(void) = ^{
            SPKOpenClipboardURLWithSavedRoutingBypass(webURL);
        };
        SPKBeginSavedTabRoutingBypass();
        if (!SPKOpenPostPushMediaURL(mediaURL, livePresenter, legacyFallback, nil)) {
            SPKEndSavedTabRoutingBypass();
            legacyFallback();
        }
    }];
    return YES;
}

static NSURL *SPKNormalizedInstagramClipboardURL(NSString *raw) {
    if (raw.length == 0)
        return nil;

    NSString *trimmed = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0)
        return nil;
    if (![trimmed containsString:@"://"]) {
        // Without https, only a text that looks like an address is a link. "@name" is a
        // username.
        if ([trimmed hasPrefix:@"@"] || ![trimmed containsString:@"."])
            return nil;
        trimmed = [@"https://" stringByAppendingString:trimmed];
    }

    NSURL *url = [NSURL URLWithString:trimmed];
    NSString *scheme = url.scheme.lowercaseString ?: @"";
    if ([scheme isEqualToString:@"instagram"]) {
        return url;
    }
    if (![scheme isEqualToString:@"http"] && ![scheme isEqualToString:@"https"]) {
        return nil;
    }

    NSString *host = url.host.lowercaseString ?: @"";
    if (host.length == 0)
        return nil;

    if ([host isEqualToString:@"instagram.com"] ||
        [host hasSuffix:@".instagram.com"] ||
        [host isEqualToString:@"instagr.am"] ||
        [host isEqualToString:@"ig.me"]) {
        return url;
    }

    if ([host containsString:@"instagram"]) {
        NSURLComponents *components = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
        components.scheme = @"https";
        components.host = @"www.instagram.com";
        return components.URL;
    }

    return nil;
}

static BOOL SPKCanAttemptOpenInstagramClipboardURL(NSURL *url) {
    if (!url)
        return NO;

    NSString *scheme = url.scheme.lowercaseString ?: @"";
    if ([scheme isEqualToString:@"http"] || [scheme isEqualToString:@"https"]) {
        return url.host.length > 0;
    }

    if ([scheme isEqualToString:@"instagram"]) {
        UIApplication *application = [UIApplication sharedApplication];
        id<UIApplicationDelegate> delegate = application.delegate;
        return [application canOpenURL:url] || [delegate respondsToSelector:@selector(application:openURL:options:)];
    }

    return NO;
}

// A copied username, with or without @. Sentences and emails are ignored.
static NSString *SPKClipboardUsername(NSString *raw) {
    NSString *trimmed = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([trimmed hasPrefix:@"@"])
        trimmed = [trimmed substringFromIndex:1];
    if (trimmed.length == 0 || [trimmed hasPrefix:@"."] || [trimmed hasSuffix:@"."] || [trimmed containsString:@".."])
        return nil;
    return [SPKUtils sanitizedInstagramUsername:trimmed];
}

// Imitates the long press, which is over by the time the search for the username ends.
@interface SPKReplayedLongPressGesture : UILongPressGestureRecognizer
@property (nonatomic, weak) UIGestureRecognizer *spk_original;
@property (nonatomic) UIGestureRecognizerState spk_state;
@end

@implementation SPKReplayedLongPressGesture
- (UIGestureRecognizerState)state {
    return self.spk_state;
}
- (UIView *)view {
    return self.spk_original.view;
}
- (CGPoint)locationInView:(UIView *)view {
    return self.spk_original ? [self.spk_original locationInView:view] : CGPointZero;
}
@end

// NO without a link to open.
static BOOL SPKOpenCopiedInstagramURL(void) {
    NSString *clipboard = UIPasteboard.generalPasteboard.string;
    NSURL *url = SPKNormalizedInstagramClipboardURL(clipboard);
    if (!SPKCanAttemptOpenInstagramClipboardURL(url)) {
        return NO;
    }

    if (!SPKOpenClipboardMediaLikeGallery(url) && !SPKOpenClipboardURLWithSavedRoutingBypass(url)) {
        SPKLog(@"Interface", @"Could not open the copied link");
        return NO;
    }

    UIImpactFeedbackGenerator *feedback = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    [feedback impactOccurred];
    return YES;
}

static NSString *SPKCopiedUsername(void) {
    return [SPKUtils getBoolPref:@"interface_open_clipboard_username"] ? SPKClipboardUsername(UIPasteboard.generalPasteboard.string) : nil;
}

// The account is looked for first. When it does not exist, a message says so.
static void SPKOpenCopiedUsername(NSString *username, void (^notFound)(void)) {
    [SPKUtils resolvePKForUsername:username
                        completion:^(NSString *pk, __unused NSString *fullName) {
                            if (pk.length > 0 && [SPKUtils openInstagramProfileForUser:nil pk:pk username:username fromViewController:topMostController()]) {
                                [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
                                return;
                            }
                            SPKNotify(kSPKNotificationClipboardUsername,
                                      @"No account found",
                                      [@"@" stringByAppendingString:username],
                                      @"info",
                                      SPKNotificationToneInfo);
                            if (notFound)
                                notFound();
                        }];
}

extern "C" void SPKOpenCopiedLink(void) {
    if (SPKOpenCopiedInstagramURL())
        return;
    NSString *username = SPKCopiedUsername();
    if (username.length > 0) {
        SPKOpenCopiedUsername(username, nil);
        return;
    }
    SPKNotify(kSPKNotificationClipboardUsername, @"Nothing to open", @"Copy an Instagram link first", @"link", SPKNotificationToneInfo);
}

%group SPKOpenLinkFromClipboardHooks

%hook IGTabBarController

- (void)_exploreButtonLongPressed:(id)gesture {
    NSString *action = SPKTabHoldAction(SPKTabIdentifierSearch);
    if ([action isEqualToString:SPKTabHoldInstagram]) {
        %orig;
        return;
    }
    // The long press of PrimeGram opens everything else.
    if (![action isEqualToString:SPKTabHoldCopiedLink])
        return;

    // Only when the press starts.
    BOOL began = YES;
    if ([gesture isKindOfClass:[UIGestureRecognizer class]]) {
        began = ([(UIGestureRecognizer *)gesture state] == UIGestureRecognizerStateBegan);
    }

    if (began && SPKOpenCopiedInstagramURL()) {
        return; // done
    }

    NSString *username = began ? SPKCopiedUsername() : nil;
    if (username.length == 0) {
        %orig;
        return;
    }

    // Without that account, the search opens as usual.
    __weak UIGestureRecognizer *originalGesture = [gesture isKindOfClass:[UIGestureRecognizer class]] ? gesture : nil;
    SPKOpenCopiedUsername(username, ^{
        SPKReplayedLongPressGesture *replay = [[SPKReplayedLongPressGesture alloc] initWithTarget:nil action:NULL];
        replay.spk_original = originalGesture;
        replay.spk_state = UIGestureRecognizerStateBegan;
        %orig(replay);
        replay.spk_state = UIGestureRecognizerStateEnded;
        %orig(replay);
    });
}

%end

%end

extern "C" void SPKInstallOpenLinkFromClipboardHooksIfEnabled(void) {
    if ([SPKTabHoldAction(SPKTabIdentifierSearch) isEqualToString:SPKTabHoldInstagram])
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKOpenLinkFromClipboardHooks);
    });
}
