#import <objc/message.h>
#import <objc/runtime.h>

#import "../../AssetUtils.h"
#import "../../InstagramHeaders.h"
#import "../../Shared/Downloads/SPKDownloadService.h"
#import "../../Shared/Gallery/SPKGalleryViewController.h"
#import "../../Shared/Navigation/SPKTabConfiguration.h"
#import "../../Shared/UI/SPKChrome.h"
#import "../../Shared/UI/SPKButtonMenu.h"
#import "../../Shared/UI/SPKChromeGlassMirror.h"
#import "../../Utils.h"
#import "../Profile/ProfileAnalyzer/SPKProfileAnalyzerViewController.h"
#import "DeletedMessagesLog/SPKDeletedMessagesViewController.h"

// With only Messages left and the tab bar hidden, the inbox header is the last place for a
// way into the tweak. This button opens a menu of its main screens.

static const CGFloat kSPKInboxButtonSide = 44.0;
static const CGFloat kSPKInboxButtonGlyph = 24.0;
static const CGFloat kSPKInboxButtonSpacing = 8.0;
static const CGFloat kSPKInboxButtonLeftInset = 16.0;

static const void *kSPKInboxButtonKey = &kSPKInboxButtonKey;
static const void *kSPKInboxButtonIconKey = &kSPKInboxButtonIconKey;
static const void *kSPKInboxButtonGlassKey = &kSPKInboxButtonGlassKey;

static BOOL SPKInboxButtonNeeded(void) {
    return [SPKUtils getBoolPref:@"interface_hide_tab_bar_in_messages_only"] && SPKTabConfigurationIsMessagesOnly();
}

#pragma mark - Menu

static UIAction *SPKInboxMenuAction(NSString *title, NSString *iconName, void (^handler)(void)) {
    return [UIAction actionWithTitle:title
                               image:[SPKAssetUtils menuIconNamed:iconName]
                          identifier:nil
                             handler:^(__unused UIAction *action) {
                                 handler();
                             }];
}

static NSArray<UIMenuElement *> *SPKInboxMenuElements(__weak UIView *weakHeader) {
    return @[
        SPKInboxMenuAction(@"Gallery", @"sparkle_gallery", ^{
            [SPKGalleryViewController presentGallery];
        }),
        SPKInboxMenuAction(@"Profile analyzer", @"profile_analyzer", ^{
            [SPKProfileAnalyzerViewController presentFromTop];
        }),
        SPKInboxMenuAction(@"Deleted messages", @"channels", ^{
            [SPKDeletedMessagesViewController presentFromViewController:nil];
        }),
        SPKInboxMenuAction(@"Downloads", @"download", ^{
            [SPKDownloadService presentDownloadsHistorySheet];
        }),
        SPKInboxMenuAction(@"PrimeGram settings", @"settings", ^{
            [SPKUtils showSettingsVC:weakHeader.window];
        }),
    ];
}

#pragma mark - Placement

static BOOL SPKInboxControlIsVisible(UIView *view, UIView *header) {
    for (UIView *current = view; current && current != header; current = current.superview) {
        if (current.hidden || current.alpha < 0.01)
            return NO;
    }
    return YES;
}

// Some accounts have more buttons in this header. The button steps toward the middle past the
// one in its place; CGRectNull means that the row has no room.
static CGRect SPKInboxFrameAvoidingControls(UIView *header, UIView *button, CGRect frame) {
    NSMutableArray<NSValue *> *occupied = [NSMutableArray array];
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:header];
    for (NSUInteger i = 0; i < queue.count && i < 200; i++) {
        UIView *view = queue[i];
        if (view == button)
            continue;
        if (view != header && [view isKindOfClass:UIControl.class]) {
            CGRect controlFrame = [view convertRect:view.bounds toView:header];
            if (SPKInboxControlIsVisible(view, header) && CGRectGetWidth(controlFrame) > 1.0 && CGRectGetHeight(controlFrame) > 1.0)
                [occupied addObject:[NSValue valueWithCGRect:controlFrame]];
            continue;
        }
        [queue addObjectsFromArray:view.subviews];
    }

    CGRect content = UIEdgeInsetsInsetRect(header.bounds, header.safeAreaInsets);
    BOOL trailingHalf = CGRectGetMidX(frame) > CGRectGetMidX(content);
    for (NSUInteger pass = 0; pass <= occupied.count; pass++) {
        CGRect blocker = CGRectNull;
        for (NSValue *value in occupied) {
            if (CGRectIntersectsRect(CGRectInset(frame, -kSPKInboxButtonSpacing / 2.0, 0.0), value.CGRectValue)) {
                blocker = value.CGRectValue;
                break;
            }
        }
        if (CGRectIsNull(blocker))
            return CGRectGetMinX(frame) >= CGRectGetMinX(content) && CGRectGetMaxX(frame) <= CGRectGetMaxX(content) ? frame : CGRectNull;
        // Stepping past a wide control, such as the account's name, would cross to the other side.
        if (CGRectGetWidth(blocker) > CGRectGetWidth(frame) * 2.0)
            return CGRectNull;
        frame.origin.x = floor(trailingHalf ? CGRectGetMinX(blocker) - kSPKInboxButtonSpacing - CGRectGetWidth(frame)
                                            : CGRectGetMaxX(blocker) + kSPKInboxButtonSpacing);
    }
    return CGRectNull;
}

// Opposite the compose button, at the same distance from its own edge.
static CGRect SPKInboxButtonFrame(UIView *header, UIView *compose) {
    CGFloat side = kSPKInboxButtonSide;
    CGRect composeFrame = compose.window ? [header convertRect:compose.bounds fromView:compose] : CGRectNull;
    if (CGRectIsNull(composeFrame) || CGRectGetWidth(composeFrame) <= 1.0)
        return CGRectMake(floor(header.safeAreaInsets.left + kSPKInboxButtonLeftInset), floor((CGRectGetHeight(header.bounds) - side) / 2.0), side, side);

    CGRect content = UIEdgeInsetsInsetRect(header.bounds, header.safeAreaInsets);
    CGFloat x = CGRectGetMinX(content) + CGRectGetMaxX(content) - CGRectGetMaxX(composeFrame);
    return CGRectMake(floor(x), floor(CGRectGetMidY(composeFrame) - side / 2.0), side, side);
}

#pragma mark - Button

static UIView *SPKInboxHeaderSubview(UIView *header, SEL getter) {
    id view = [header respondsToSelector:getter] ? ((id (*)(id, SEL))objc_msgSend)(header, getter) : nil;
    return [view isKindOfClass:UIView.class] ? view : nil;
}

static SPKChromeButton *SPKInboxInstallButton(UIView *header) {
    SPKChromeButton *button = objc_getAssociatedObject(header, kSPKInboxButtonKey);
    if (button)
        return button;

    button = [[SPKChromeButton alloc] initWithDiameter:kSPKInboxButtonSide];
    button.accessibilityIdentifier = @"spk-inbox-header-action-button";
    button.accessibilityLabel = @"PrimeGram";
    button.translatesAutoresizingMaskIntoConstraints = YES;
    button.bubbleColor = UIColor.clearColor;
    button.iconTint = SPKInboxHeaderSubview(header, @selector(messageButton)).tintColor ?: UIColor.labelColor;
    __weak UIView *weakHeader = header;
    SPKSetButtonMenu(button, YES, ^NSArray<UIMenuElement *> * {
        return SPKInboxMenuElements(weakHeader);
    });
    button.menuWillDisplayHandler = ^{
        if ([SPKUtils getBoolPref:@"tools_shortcut_haptics"])
            [[UISelectionFeedbackGenerator new] selectionChanged];
    };
    objc_setAssociatedObject(header, kSPKInboxButtonKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return button;
}

// The icon follows the "Menu icon" setting. Setting it again would restart the menu's animation.
static void SPKInboxUpdateIcon(SPKChromeButton *button) {
    NSString *icon = [SPKUtils getStringPref:@"general_action_btn_default_menu_icon"];
    if (icon.length == 0)
        icon = @"action";
    if ([objc_getAssociatedObject(button, kSPKInboxButtonIconKey) isEqualToString:icon])
        return;
    [button setIconResource:icon pointSize:kSPKInboxButtonGlyph];
    objc_setAssociatedObject(button, kSPKInboxButtonIconKey, icon, OBJC_ASSOCIATION_COPY_NONATOMIC);
}

// Borrows the glass of the header's own buttons.
static void SPKInboxUpdateGlass(SPKChromeButton *button, UIView *header) {
    UIView *glass = objc_getAssociatedObject(button, kSPKInboxButtonGlassKey);
    if (!glass) {
        glass = SPKChromeGlassMirrorMakeBubble(@"sparkle-inbox-action-glass");
        if (!glass)
            return;
        objc_setAssociatedObject(button, kSPKInboxButtonGlassKey, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    SPKChromeGlassMirrorAttach(glass, button);
    SPKChromeGlassMirrorSync(glass, header);
}

static void SPKInboxLayoutButton(UIView *header) {
    if (!SPKInboxButtonNeeded()) {
        [objc_getAssociatedObject(header, kSPKInboxButtonKey) removeFromSuperview];
        objc_setAssociatedObject(header, kSPKInboxButtonKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (!header.window)
        return;

    SPKChromeButton *button = SPKInboxInstallButton(header);
    SPKInboxUpdateIcon(button);

    UIView *compose = SPKInboxHeaderSubview(header, @selector(messageButton));
    CGRect frame = SPKInboxFrameAvoidingControls(header, button, SPKInboxButtonFrame(header, compose));

    // Instagram fades its buttons through the views that hold them, so the button fades along.
    CGFloat alpha = 1.0;
    BOOL composeHidden = NO;
    for (UIView *view = compose.window ? compose : nil; view && view != header; view = view.superview) {
        alpha *= view.alpha;
        composeHidden = composeHidden || view.hidden;
    }
    button.hidden = CGRectIsNull(frame) || composeHidden;
    if (button.hidden)
        return;
    button.alpha = alpha;

    // Beside the header's own buttons, and brought back in front since the header reorders its views.
    UIView *host = SPKInboxHeaderSubview(header, @selector(contentView)) ?: header;
    if (button.superview != host)
        [host addSubview:button];
    CGRect hostFrame = [header convertRect:frame toView:host];
    if (!CGRectEqualToRect(button.frame, hostFrame))
        button.frame = hostFrame;
    [host bringSubviewToFront:button];
    SPKInboxUpdateGlass(button, header);
}

#pragma mark - Hooks

%group SPKInboxHeaderButtonHooks

%hook IGDirectInboxNavigationHeaderView

- (void)layoutSubviews {
    %orig;
    SPKInboxLayoutButton((UIView *)self);
}

%end

%end

static void SPKInboxRefreshVisibleHeaders(UIView *view, Class headerClass) {
    if ([view isKindOfClass:headerClass]) {
        [view setNeedsLayout];
        return;
    }
    for (UIView *subview in view.subviews)
        SPKInboxRefreshVisibleHeaders(subview, headerClass);
}

extern "C" void SPKInstallInboxHeaderButtonHooksIfNeeded(void) {
    Class headerClass = SPKResolveIGClass(@"IGDirectInboxNavigationHeaderView.IGDirectInboxNavigationHeaderView");
    if (!headerClass || !SPKInboxButtonNeeded())
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKInboxHeaderButtonHooks, IGDirectInboxNavigationHeaderView = headerClass);
        // The inbox can already be on screen by now.
        dispatch_async(dispatch_get_main_queue(), ^{
            for (UIWindow *window in UIApplication.sharedApplication.windows)
                SPKInboxRefreshVisibleHeaders(window, headerClass);
        });
    });
}
