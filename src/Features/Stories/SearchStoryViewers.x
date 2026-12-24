#import "../../AssetUtils.h"
#import "../../Shared/Stories/SPKStoryViewersSearchViewController.h"
#import "../../Shared/UI/SPKChrome.h"
#import "../../Utils.h"
#import <objc/runtime.h>

// Adds a search button to the list of people who saw a story of the account. It loads the whole
// list and opens it in a sheet with filters. The button sits in the title of the list.

static char kSPKSearchButtonKey;

@interface IGStoryViewersListViewController (SPKSearchViewerList)
- (void)spk_openViewerSearch;
@end

@interface IGLabelSupplementaryView (SPKSearchViewerList)
- (void)spk_maybeAddViewerSearchButton;
@end

static inline BOOL SPKSearchViewerListEnabled(void) {
    return [SPKUtils getBoolPref:@"stories_search_viewer_list"];
}

// The list a view belongs to.
static UIViewController *SPKViewersListVCForView(UIView *view) {
    UIResponder *responder = view;
    NSInteger hops = 0;
    while (responder && hops++ < 30) {
        if ([responder isKindOfClass:%c(IGStoryViewersListViewController)])
            return (UIViewController *)responder;
        responder = responder.nextResponder;
    }
    return nil;
}

// The number of the story, without the account.
static NSString *SPKViewerMediaIDFromItem(id item) {
    if (!item)
        return nil;
    NSArray *hosts = @[ item ];
    @try {
        for (NSString *nested in @[ @"media", @"storyItem", @"item" ]) {
            if ([item respondsToSelector:NSSelectorFromString(nested)]) {
                id sub = [item valueForKey:nested];
                if (sub)
                    hosts = [hosts arrayByAddingObject:sub];
            }
        }
    } @catch (__unused NSException *e) {
    }
    for (id host in hosts) {
        for (NSString *sel in @[ @"pk", @"mediaID", @"mediaId", @"id", @"mediaIdentifier" ]) {
            @try {
                if (![host respondsToSelector:NSSelectorFromString(sel)])
                    continue;
                id value = [host valueForKey:sel];
                NSString *str = nil;
                if ([value isKindOfClass:[NSString class]])
                    str = value;
                else if ([value respondsToSelector:@selector(stringValue)])
                    str = [value stringValue];
                if (str.length > 0)
                    return [str componentsSeparatedByString:@"_"].firstObject ?: str;
            } @catch (__unused NSException *e) {
            }
        }
    }
    return nil;
}

// YES when it holds another visible button.
static BOOL SPKViewHasVisibleControl(UIView *view, UIView *ignored, NSInteger depth) {
    for (UIView *sub in view.subviews) {
        if (sub == ignored || sub.hidden || sub.alpha < 0.01)
            continue;
        if ([sub isKindOfClass:[UIControl class]] && sub.userInteractionEnabled)
            return YES;
        if (depth < 4 && SPKViewHasVisibleControl(sub, ignored, depth + 1))
            return YES;
    }
    return NO;
}

// Only the title of the viewers has no button of its own; the comments and replies have one.
static BOOL SPKHeaderCanHostSearchButton(UIView *header, UIView *button) {
    @try {
        UIView *rightView = [header valueForKey:@"_rightView"];
        if ([rightView isKindOfClass:[UIView class]] && rightView != button && !rightView.hidden && rightView.alpha > 0.01 &&
            rightView.superview)
            return NO;
    } @catch (__unused NSException *e) {
    }
    return !SPKViewHasVisibleControl(header, button, 0);
}

%group SPKSearchViewerListHooks

%hook IGLabelSupplementaryView

- (void)layoutSubviews {
    %orig;
    if (!SPKSearchViewerListEnabled())
        return;
    [self spk_maybeAddViewerSearchButton];
}

%new
- (void)spk_maybeAddViewerSearchButton {
    UIViewController *vc = SPKViewersListVCForView(self);
    if (!vc)
        return; // another list

    SPKChromeButton *button = objc_getAssociatedObject(vc, &kSPKSearchButtonKey);
    if (!SPKHeaderCanHostSearchButton(self, button)) {
        // A title with a button leaves no room for this one.
        if (button.superview == self) {
            [button removeFromSuperview];
        }
        return;
    }
    if (button.superview && button.superview != self && button.window)
        return; // already in another title

    if (!button) {
        // Hidden from screenshots with the rest of the tweak.
        button = [[SPKChromeButton alloc] initWithDiameter:44.0];
        button.bubbleColor = UIColor.clearColor;
        button.iconTint = [SPKUtils SPKColor_InstagramPrimaryText];
        UIImage *icon = [SPKAssetUtils instagramIconNamed:@"search" pointSize:24.0 renderingMode:UIImageRenderingModeAlwaysTemplate]
                            ?: [UIImage systemImageNamed:@"magnifyingglass"];
        button.iconView.image = [icon imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        // Lined up with the buttons below.
        button.iconOffset = UIOffsetMake(-6.0, 0.0);
        button.accessibilityLabel = @"Search viewers";
        [button addTarget:vc action:@selector(spk_openViewerSearch) forControlEvents:UIControlEventTouchUpInside];
        objc_setAssociatedObject(vc, &kSPKSearchButtonKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    // Placed by hand each time, on the right and centered.
    if (button.superview != self) {
        [self addSubview:button];
    }
    button.translatesAutoresizingMaskIntoConstraints = YES;
    CGRect bounds = self.bounds;
    button.frame = CGRectMake(CGRectGetMaxX(bounds) - 44.0, CGRectGetMidY(bounds) - 22.0, 44.0, 44.0);
    [self bringSubviewToFront:button];
}

%end

%hook IGStoryViewersListViewController

%new
- (void)spk_openViewerSearch {
    id item = nil;
    @try {
        item = [self valueForKey:@"item"]; // read from the object's own storage
    } @catch (__unused NSException *e) {
    }
    NSString *mediaID = SPKViewerMediaIDFromItem(item);
    if (mediaID.length == 0) {
        return;
    }
    [SPKStoryViewersSearchViewController presentForMediaID:mediaID title:@"Story viewers"];
}

%end

%end

void SPKInstallSearchStoryViewersHooksIfEnabled(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKSearchViewerListHooks);
    });
}
