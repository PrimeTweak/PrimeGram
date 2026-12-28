#import "../../InstagramHeaders.h"
#import "../../Utils.h"

static char kSPKCopyTextLongPressKey;

%group SPKCopyDescriptionHooks

%hook IGCoreTextView
- (void)didMoveToSuperview {
    %orig;

    // Once per text, since the same one moves from post to post.
    if ([SPKUtils getBoolPref:@"general_copy_text"] && !objc_getAssociatedObject(self, &kSPKCopyTextLongPressKey)) {
        [self addHandleLongPress];
    }
}
%new - (void)addHandleLongPress {
    UILongPressGestureRecognizer *longPress = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleLongPress:)];
    longPress.minimumPressDuration = 0.5;
    // A delay would lose quick taps on names and links.
    longPress.delaysTouchesEnded = NO;
    [self addGestureRecognizer:longPress];
    objc_setAssociatedObject(self, &kSPKCopyTextLongPressKey, longPress, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

%new - (void)handleLongPress:(UILongPressGestureRecognizer *)sender {
    if (sender.state != UIGestureRecognizerStateBegan)
        return;

    // Removes the hashtags at the end.
    NSRegularExpression *regex =
        [NSRegularExpression regularExpressionWithPattern:@"\\s*(?:#[^\\s]+\\s*)+$"
                                                  options:0
                                                    error:nil];

    NSString *result = [[regex stringByReplacingMatchesInString:self.text
                                                        options:0
                                                          range:NSMakeRange(0, self.text.length)
                                                   withTemplate:@""]
        stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];

    UIPasteboard *pasteboard = [UIPasteboard generalPasteboard];
    pasteboard.string = result;

    SPKNotify(kSPKNotificationCopyDescription, @"Copied text", nil, @"copy", SPKNotificationToneSuccess);
}
%end

%end

void SPKInstallCopyDescriptionHooksIfEnabled(void) {
    if (![SPKUtils getBoolPref:@"general_copy_text"])
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKCopyDescriptionHooks);
    });
}
