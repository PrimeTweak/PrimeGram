#import "HideReelsHeader.h"
#import "../../Utils.h"

NSNotificationName const SPKHideReelsHeaderDidChangeNotification = @"SPKHideReelsHeaderDidChangeNotification";

// Marks a header hidden here, so only that is shown again.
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

// Hidden, not removed: it could not be put back in its place.
static void SPKApplyReelsHeaderVisibility(UIView *bar) {
    BOOL hide = [SPKUtils getBoolPref:@"reels_hide_header"];
    BOOL hiddenBySparkle = [objc_getAssociatedObject(bar, &kSPKReelsHeaderHiddenKey) boolValue];

    if (hide && !hiddenBySparkle) {
        bar.hidden = YES;
        objc_setAssociatedObject(bar, &kSPKReelsHeaderHiddenKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else if (!hide && hiddenBySparkle) {
        bar.hidden = NO;
        objc_setAssociatedObject(bar, &kSPKReelsHeaderHiddenKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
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

// Instagram shows its header again by itself, so it is hidden again.
- (void)setHidden:(BOOL)hidden {
    if (!hidden && [SPKUtils getBoolPref:@"reels_hide_header"]) {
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
