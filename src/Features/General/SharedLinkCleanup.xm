// Removes the tracking part of copied Instagram links.

#import "../../Utils.h"
#import <objc/runtime.h>
#import <substrate.h>

static BOOL SPKShouldSanitizeCopiedShareLinks(void) {
    return [SPKUtils getBoolPref:@"general_strip_share_link_tracking"];
}

// The clean link, or nil when the text is not an Instagram link or is already clean.
static NSString *SPKSanitizedShareStringOrNil(NSString *string) {
    if (![string isKindOfClass:[NSString class]] || string.length == 0)
        return nil;
    NSURL *url = [NSURL URLWithString:string];
    if (!url)
        return nil;
    NSString *sanitized = [SPKUtils sanitizedInstagramShareURL:url].absoluteString;
    if (sanitized.length > 0 && ![sanitized isEqualToString:string])
        return sanitized;
    return nil;
}

static NSURL *SPKSanitizedShareURLOrNil(NSURL *url) {
    if (![url isKindOfClass:[NSURL class]])
        return nil;
    NSURL *sanitized = [SPKUtils sanitizedInstagramShareURL:url];
    if (sanitized.absoluteString.length > 0 && ![sanitized.absoluteString isEqualToString:url.absoluteString])
        return sanitized;
    return nil;
}

// "Copy link" in the share sheet writes to the clipboard out of reach, so the clipboard is
// checked for a moment afterwards.
static void SPKPollClipboardAndSanitize(NSInteger countBefore, int polls, double interval) {
    __block BOOL done = NO;
    for (int i = 0; i < polls; i++) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((interval + (i * interval)) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (done)
                return;
            if ([UIPasteboard generalPasteboard].changeCount == countBefore)
                return;

            NSString *string = [UIPasteboard generalPasteboard].string;
            NSString *sanitized = SPKSanitizedShareStringOrNil(string);
            if (sanitized) {
                [UIPasteboard generalPasteboard].string = sanitized;
            }
            done = YES;
        });
    }
}

static void (*orig_shareTo)(id, SEL, long long);
static void replaced_shareTo(id self, SEL _cmd, long long shareType) {
    if (!SPKShouldSanitizeCopiedShareLinks()) {
        orig_shareTo(self, _cmd, shareType);
        return;
    }
    NSInteger countBefore = [UIPasteboard generalPasteboard].changeCount;
    orig_shareTo(self, _cmd, shareType);
    SPKPollClipboardAndSanitize(countBefore, 30, 0.05);
}

// Other copy buttons write a text or a link, which is cleaned on the way. Other kinds of
// content are left alone: touching them closes the app when copying from a web page.
static void (*orig_setString)(id, SEL, NSString *);
static void replaced_setString(id self, SEL _cmd, NSString *string) {
    if (SPKShouldSanitizeCopiedShareLinks()) {
        NSString *sanitized = SPKSanitizedShareStringOrNil(string);
        if (sanitized)
            string = sanitized;
    }
    orig_setString(self, _cmd, string);
}

static void (*orig_setURL)(id, SEL, NSURL *);
static void replaced_setURL(id self, SEL _cmd, NSURL *url) {
    if (SPKShouldSanitizeCopiedShareLinks()) {
        NSURL *sanitized = SPKSanitizedShareURLOrNil(url);
        if (sanitized)
            url = sanitized;
    }
    orig_setURL(self, _cmd, url);
}

static void (*orig_setStrings)(id, SEL, NSArray<NSString *> *);
static void replaced_setStrings(id self, SEL _cmd, NSArray<NSString *> *strings) {
    if (SPKShouldSanitizeCopiedShareLinks() && [strings isKindOfClass:[NSArray class]]) {
        __block BOOL changed = NO;
        NSMutableArray *rewritten = [NSMutableArray arrayWithCapacity:strings.count];
        for (NSString *string in strings) {
            NSString *sanitized = SPKSanitizedShareStringOrNil(string);
            [rewritten addObject:sanitized ?: (string ?: @"")];
            changed = changed || (sanitized != nil);
        }
        if (changed)
            strings = rewritten;
    }
    orig_setStrings(self, _cmd, strings);
}

static void (*orig_setURLs)(id, SEL, NSArray<NSURL *> *);
static void replaced_setURLs(id self, SEL _cmd, NSArray<NSURL *> *urls) {
    if (SPKShouldSanitizeCopiedShareLinks() && [urls isKindOfClass:[NSArray class]]) {
        __block BOOL changed = NO;
        NSMutableArray *rewritten = [NSMutableArray arrayWithCapacity:urls.count];
        for (NSURL *url in urls) {
            NSURL *sanitized = SPKSanitizedShareURLOrNil(url);
            [rewritten addObject:sanitized ?: url];
            changed = changed || (sanitized != nil);
        }
        if (changed)
            urls = rewritten;
    }
    orig_setURLs(self, _cmd, urls);
}

extern "C" void SPKInstallSharedLinkCleanupHooksIfEnabled(void) {
    if (!SPKShouldSanitizeCopiedShareLinks())
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        Class shareCls = SPKResolveIGClass(@"IGExternalShareOptions.IGExternalShareOptionsViewController");
        SEL shareSelector = NSSelectorFromString(@"shareTo:");
        if (shareCls && class_getInstanceMethod(shareCls, shareSelector)) {
            MSHookMessageEx(shareCls, shareSelector, (IMP)replaced_shareTo, (IMP *)&orig_shareTo);
        }

        // The class iOS really uses for the clipboard.
        Class pasteboardCls = NSClassFromString(@"_UIConcretePasteboard");
        if (!pasteboardCls)
            pasteboardCls = [UIPasteboard class];
        if (!pasteboardCls)
            return;

#define SPK_INSTALL_PASTEBOARD_HOOK(sel, name)                                                   \
    do {                                                                                         \
        SEL selector = sel;                                                                      \
        if (class_getInstanceMethod(pasteboardCls, selector)) {                                  \
            MSHookMessageEx(pasteboardCls, selector, (IMP)replaced_##name, (IMP *)&orig_##name); \
        }                                                                                        \
    } while (0)

        SPK_INSTALL_PASTEBOARD_HOOK(@selector(setString:), setString);
        SPK_INSTALL_PASTEBOARD_HOOK(@selector(setURL:), setURL);
        SPK_INSTALL_PASTEBOARD_HOOK(@selector(setStrings:), setStrings);
        SPK_INSTALL_PASTEBOARD_HOOK(@selector(setURLs:), setURLs);

#undef SPK_INSTALL_PASTEBOARD_HOOK
    });
}
