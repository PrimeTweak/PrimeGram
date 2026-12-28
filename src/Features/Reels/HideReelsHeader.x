#import "HideReelsHeader.h"
#import <objc/message.h>
#import "../../Utils.h"

NSNotificationName const SPKHideReelsHeaderDidChangeNotification = @"SPKHideReelsHeaderDidChangeNotification";

// Marks a view hidden here, so only that is shown again.
static char kSPKReelsHeaderHiddenKey;

// The headers seen so far.
static NSHashTable<UIView *> *SPKLiveReelsHeaders(void) {
    static NSHashTable *headers;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        headers = [NSHashTable weakObjectsHashTable];
    });
    return headers;
}

// The button that closes a photo or a reel opened from another page. The Reels tab has none.
static UIView *SPKReelsHeaderBackButton(UIView *bar) {
    if (![bar respondsToSelector:@selector(dismissButton)])
        return nil;
    UIView *button = ((id (*)(id, SEL))objc_msgSend)(bar, @selector(dismissButton));
    return [button isDescendantOfView:bar] ? button : nil;
}

static BOOL SPKHidesWholeReelsHeader(UIView *bar) {
    return [SPKUtils getBoolPref:@"reels_hide_header"] && !SPKReelsHeaderBackButton(bar);
}

static void SPKMarkReelsHeaderView(UIView *view, BOOL hidden) {
    objc_setAssociatedObject(view, &kSPKReelsHeaderHiddenKey, hidden ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// Hidden, not removed: it could not be put back in its place.
static void SPKSetReelsHeaderViewHidden(UIView *view, BOOL hide) {
    if (hide && !view.hidden) {
        SPKMarkReelsHeaderView(view, YES);
        view.hidden = YES;
    } else if (!hide && objc_getAssociatedObject(view, &kSPKReelsHeaderHiddenKey)) {
        SPKMarkReelsHeaderView(view, NO);
        view.hidden = NO;
    }
}

// Everything but the back button and the views that hold it.
static void SPKSetReelsHeaderHiddenAround(UIView *backButton, UIView *container, BOOL hide) {
    for (UIView *subview in container.subviews) {
        if (subview == backButton)
            continue;
        BOOL holdsButton = [backButton isDescendantOfView:subview];
        SPKSetReelsHeaderViewHidden(subview, hide && !holdsButton);
        if (holdsButton)
            SPKSetReelsHeaderHiddenAround(backButton, subview, hide);
    }
}

static void SPKApplyReelsHeaderVisibility(UIView *bar) {
    UIView *backButton = SPKReelsHeaderBackButton(bar);
    BOOL hide = [SPKUtils getBoolPref:@"reels_hide_header"];
    SPKSetReelsHeaderViewHidden(bar, hide && !backButton);
    SPKSetReelsHeaderHiddenAround(backButton, bar, hide && backButton);
}

static void SPKTrackReelsHeader(UIView *bar) {
    [SPKLiveReelsHeaders() addObject:bar];
    SPKApplyReelsHeaderVisibility(bar);
}

// Instagram has two headers and chooses one for each account.
%group SPKHideReelsHeaderHooks

%hook _TtC33IGSundialViewerNavigationBarSwift28IGSundialViewerNavigationBar
- (void)didMoveToWindow {
    %orig;
    SPKTrackReelsHeader(self);
}

- (void)layoutSubviews {
    %orig;
    SPKApplyReelsHeaderVisibility(self);
}

// Instagram shows its header again by itself, so it is hidden again.
- (void)setHidden:(BOOL)hidden {
    if (!hidden && SPKHidesWholeReelsHeader(self)) {
        SPKMarkReelsHeaderView(self, YES);
        return %orig(YES);
    }
    %orig;
}
%end

%end

void SPKInstallHideReelsHeaderHooksIfEnabled(void) {
    if (![SPKUtils getBoolPref:@"reels_hide_header"])
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKHideReelsHeaderHooks);

        // Updates the headers on screen.
        [[NSNotificationCenter defaultCenter] addObserverForName:SPKHideReelsHeaderDidChangeNotification
                                                          object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:^(__unused NSNotification *note) {
            for (UIView *bar in [SPKLiveReelsHeaders() allObjects]) {
                SPKApplyReelsHeaderVisibility(bar);
            }
        }];
    });
}
