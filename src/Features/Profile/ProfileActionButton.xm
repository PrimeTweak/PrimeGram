#import <objc/message.h>
#import <objc/runtime.h>
#import <substrate.h>

#import "../../InstagramHeaders.h"
#import "../../Utils.h"

#import "../../AssetUtils.h"
#import "../../Shared/ActionButton/ActionButtonCore.h"
#import "../../Shared/ActionButton/SPKActionButtonConfiguration.h"
#import "../../Shared/Gallery/SPKGalleryFile.h"
#import "../../Shared/Gallery/SPKGalleryOriginController.h"
#import "../../Shared/Gallery/SPKGallerySaveMetadata.h"
#import "../../Shared/MediaPreview/SPKFullScreenMediaPlayer.h"
#import "../../Shared/UI/SPKChromeGlassMirror.h"

static CGFloat const kSPKProfileActionButtonWidth = 44.0;
static CGFloat const kSPKProfileActionButtonHeight = 44.0;
static const void *kSPKProfileHeaderActionButtonAssocKey = &kSPKProfileHeaderActionButtonAssocKey;
static const void *kSPKProfileHeaderTitleViewKey = &kSPKProfileHeaderTitleViewKey;
static const void *kSPKProfileLastExpectedFrameKey = &kSPKProfileLastExpectedFrameKey;
static const void *kSPKProfileTitleIsCenteredKey = &kSPKProfileTitleIsCenteredKey;

static id SPKProfileSafeValue(id target, NSString *key) {
    if (!target || key.length == 0)
        return nil;
    @try {
        return [target valueForKey:key];
    } @catch (__unused NSException *exception) {
    }
    return nil;
}

static NSString *SPKProfileStringValue(id value) {
    if (!value)
        return nil;
    if ([value isKindOfClass:[NSString class]])
        return [(NSString *)value length] > 0 ? value : nil;
    if ([value respondsToSelector:@selector(stringValue)]) {
        NSString *stringValue = [value stringValue];
        return stringValue.length > 0 ? stringValue : nil;
    }
    return nil;
}

static id SPKProfileResolvedUserFromObject(id object, NSInteger depth) {
    if (!object || depth > 3)
        return nil;

    for (NSString *key in @[ @"userGQL", @"profileUser", @"profileController.userGQL", @"profileController.profileUser", @"profileController.user", @"user" ]) {
        id value = nil;
        if ([key containsString:@"."]) {
            id current = object;
            for (NSString *part in [key componentsSeparatedByString:@"."]) {
                current = SPKProfileSafeValue(current, part);
                if (!current)
                    break;
            }
            value = current;
        } else {
            value = SPKProfileSafeValue(object, key);
        }
        if (value)
            return value;
    }

    for (NSString *key in @[ @"delegate", @"viewController", @"_viewController", @"nextResponder" ]) {
        id nested = SPKProfileSafeValue(object, key);
        if (nested && nested != object) {
            id resolved = SPKProfileResolvedUserFromObject(nested, depth + 1);
            if (resolved)
                return resolved;
        }
    }

    if ([object isKindOfClass:[UIView class]]) {
        UIViewController *controller = [SPKUtils nearestViewControllerForView:(UIView *)object];
        if (controller && controller != object) {
            id resolved = SPKProfileResolvedUserFromObject(controller, depth + 1);
            if (resolved)
                return resolved;
        }
    }

    return nil;
}

static NSString *SPKProfileUserPK(id user) {
    NSString *pk = SPKProfileStringValue(SPKProfileSafeValue(user, @"pk"));
    if (pk.length == 0)
        pk = SPKProfileStringValue(SPKProfileSafeValue(user, @"id"));
    if (pk.length == 0)
        pk = [SPKUtils pkFromIGUser:user];
    return pk;
}

static UIViewController *SPKProfileSourceController(id sourceObject, UIView *sourceView) {
    if ([sourceObject isKindOfClass:[UIViewController class]]) {
        return (UIViewController *)sourceObject;
    }
    UIViewController *controller = nil;
    id value = SPKProfileSafeValue(sourceObject, @"viewController");
    if ([value isKindOfClass:[UIViewController class]]) {
        controller = (UIViewController *)value;
    }
    if (!controller) {
        value = SPKProfileSafeValue(sourceObject, @"_viewController");
        if ([value isKindOfClass:[UIViewController class]]) {
            controller = (UIViewController *)value;
        }
    }
    if (!controller && sourceView) {
        controller = [SPKUtils nearestViewControllerForView:sourceView];
    }
    return controller;
}

@interface SPKProfileHeaderActionButton : SPKActionMenuButton
@property (nonatomic, weak) id sourceObject;
@property (nonatomic, assign) BOOL spkDidConfigure;
@property (nonatomic, assign) BOOL fallbackToCurrentUser;
@property (nonatomic, strong) UIView *spkGlassView;
@property (nonatomic, assign) BOOL spkGlassUnavailable;
@end

static void SPKConfigureProfileActionButton(SPKProfileHeaderActionButton *button);
static void SPKProfileUpdateGlass(SPKProfileHeaderActionButton *button, UIView *headerView);

@implementation SPKProfileHeaderActionButton

- (CGSize)sizeThatFits:(CGSize)size {
    return CGSizeMake(kSPKProfileActionButtonWidth, kSPKProfileActionButtonHeight);
}

- (CGSize)intrinsicContentSize {
    return CGSizeMake(kSPKProfileActionButtonWidth, kSPKProfileActionButtonHeight);
}

- (void)setFrame:(CGRect)frame {
    frame.size.width = kSPKProfileActionButtonWidth;
    frame.size.height = kSPKProfileActionButtonHeight;
    [super setFrame:frame];
}

- (void)setBounds:(CGRect)bounds {
    bounds.size.width = kSPKProfileActionButtonWidth;
    bounds.size.height = kSPKProfileActionButtonHeight;
    [super setBounds:bounds];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window && !self.spkDidConfigure) {
        self.spkDidConfigure = YES;
        dispatch_async(dispatch_get_main_queue(), ^{
            SPKConfigureProfileActionButton(self);
        });
    }
    // The glass follows Instagram's, which tells when it fades.
}

- (void)setSourceObject:(id)sourceObject {
    _sourceObject = sourceObject;
    _spkDidConfigure = NO;
    if (self.window) {
        dispatch_async(dispatch_get_main_queue(), ^{
            SPKConfigureProfileActionButton(self);
        });
    }
}

- (void)setMenu:(UIMenu *)menu {
    [super setMenu:menu];
    self.spkDidConfigure = YES;
}

@end

static SPKActionButtonContext *SPKProfileActionContext(SPKProfileHeaderActionButton *button) {
    SPKActionButtonContext *context = [[SPKActionButtonContext alloc] init];
    __weak SPKProfileHeaderActionButton *weakButton = button;
    context.source = SPKActionButtonSourceProfile;
    context.view = button;
    context.controller = SPKProfileSourceController(button.sourceObject ?: button, button);
    context.settingsTitle = SPKActionButtonTopicTitleForSource(SPKActionButtonSourceProfile);
    context.supportedActions = SPKActionButtonSupportedActionsForSource(SPKActionButtonSourceProfile);
    context.mediaResolver = ^id(__unused SPKActionButtonContext *resolvedContext) {
        SPKProfileHeaderActionButton *strongButton = weakButton;
        id user = SPKProfileResolvedUserFromObject(strongButton.sourceObject ?: strongButton, 0);
        if (!user && strongButton.fallbackToCurrentUser) {
            user = SPKProfileSafeValue([SPKUtils activeUserSession], @"user");
        }
        return user;
    };
    context.visibilityResolver = ^BOOL(__unused SPKActionButtonContext *resolvedContext,
                                       NSString *identifier,
                                       __unused id media,
                                       NSArray *entries,
                                       __unused NSInteger currentIndex) {
        if ([identifier isEqualToString:kSPKActionProfileCopyInfo])
            return YES;
        if ([identifier isEqualToString:kSPKActionOpenTopicSettings])
            return YES;
        return entries.count > 0;
    };
    return context;
}

static void SPKConfigureProfileActionButton(SPKProfileHeaderActionButton *button) {
    if (!button)
        return;

    id user = SPKProfileResolvedUserFromObject(button.sourceObject ?: button, 0);
    if (!user && button.fallbackToCurrentUser) {
        user = SPKProfileSafeValue([SPKUtils activeUserSession], @"user");
    }
    if (!user) {
        button.hidden = YES;
        return;
    }

    button.hidden = NO;
    SPKApplyButtonStyle(button, SPKActionButtonSourceProfile);
    SPKConfigureActionButton(button, SPKProfileActionContext(button));
}

static SPKProfileHeaderActionButton *SPKProfileBuildHeaderActionButton(id sourceObject) {
    SPKProfileHeaderActionButton *button = [[SPKProfileHeaderActionButton alloc] initWithDiameter:kSPKProfileActionButtonWidth];
    button.accessibilityIdentifier = @"sparkle-profile-action-button";
    button.translatesAutoresizingMaskIntoConstraints = YES;
    button.frame = CGRectMake(0.0, 0.0, kSPKProfileActionButtonWidth, kSPKProfileActionButtonHeight);
    button.bounds = CGRectMake(0.0, 0.0, kSPKProfileActionButtonWidth, kSPKProfileActionButtonHeight);
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentCenter;
    button.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
    button.contentEdgeInsets = UIEdgeInsetsZero;
    button.imageEdgeInsets = UIEdgeInsetsZero;
    button.tintColor = [UIColor labelColor];
    SPKApplyButtonStyle(button, SPKActionButtonSourceProfile);
    button.sourceObject = sourceObject;
    return button;
}

static SPKProfileHeaderActionButton *SPKProfileGetOrCreateActionButton(UIView *headerView) {
    SPKProfileHeaderActionButton *button = objc_getAssociatedObject(headerView, kSPKProfileHeaderActionButtonAssocKey);
    if (![button isKindOfClass:[SPKProfileHeaderActionButton class]]) {
        button = SPKProfileBuildHeaderActionButton(headerView);
        objc_setAssociatedObject(headerView,
                                 kSPKProfileHeaderActionButtonAssocKey,
                                 button,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else if (button.sourceObject != headerView) {
        button.sourceObject = headerView;
    }
    return button;
}

static void SPKProfileCollectTrailingControls(UIView *view, UIView *headerView, NSMutableArray<NSValue *> *out) {
    if (!view || !headerView)
        return;
    if ([view.accessibilityIdentifier isEqualToString:@"sparkle-profile-action-button"])
        return;
    if (view.hidden)
        return;

    UIView *titleView = objc_getAssociatedObject(headerView, kSPKProfileHeaderTitleViewKey);
    if (titleView && (view == titleView || [view isDescendantOfView:titleView])) {
        return;
    }

    // Only buttons count. The name and the verified badge do not.
    BOOL isControl = ([view isKindOfClass:[UIControl class]] ||
                      [view isKindOfClass:[UIButton class]]) &&
                     ![view isKindOfClass:[UILabel class]];

    if (isControl && view != headerView) {
        CGFloat w = CGRectGetWidth(headerView.bounds);

        // Two buttons can share a place while one replaces the other, so the place itself is
        // used.
        UIView *slot = view;
        UIView *superview = view.superview;
        if (superview && superview != headerView) {
            CGRect superRect = [superview convertRect:superview.bounds toView:headerView];
            if (superRect.size.width > 2.0 && superRect.size.width < w * 0.40) {
                slot = superview; // the place of the button
            }
        }

        // Without such a place, a hidden button is ignored.
        if (slot == view && view.alpha <= 0.01) {
            return;
        }

        CGRect rect = [slot convertRect:slot.bounds toView:headerView];
        if (rect.size.width > 2.0 && rect.size.height > 2.0 &&
            CGRectIntersectsRect(headerView.bounds, rect) &&
            rect.origin.x >= (w * 0.5 + 10.0)) {
            [out addObject:[NSValue valueWithCGRect:rect]];
        }
        return; // nothing to find inside a button
    }

    for (UIView *subview in view.subviews) {
        SPKProfileCollectTrailingControls(subview, headerView, out);
    }
}

// The first button of the group on the right. The verified badge, further left, does not count.
static CGRect SPKProfileGetTrailingAnchorFrame(UIView *headerView) {
    if (!headerView)
        return CGRectZero;

    NSMutableArray<NSValue *> *frames = [NSMutableArray array];
    SPKProfileCollectTrailingControls(headerView, headerView, frames);
    if (frames.count == 0)
        return CGRectZero;

    CGFloat trailingEdge = -CGFLOAT_MAX;
    for (NSValue *value in frames) {
        trailingEdge = MAX(trailingEdge, CGRectGetMaxX(value.CGRectValue));
    }

    CGFloat const clusterWidth = 140.0; // room for about three buttons
    CGRect anchor = CGRectZero;
    for (NSValue *value in frames) {
        CGRect rect = value.CGRectValue;
        if (CGRectGetMaxX(rect) < trailingEdge - clusterWidth)
            continue;
        if (CGRectIsEmpty(anchor) || rect.origin.x < anchor.origin.x) {
            anchor = rect;
        }
    }
    return anchor;
}

static CGRect SPKProfileGetAnyButtonFrame(UIView *view, UIView *headerView, CGRect currentFrame) {
    if (!view || !headerView)
        return currentFrame;
    if ([view.accessibilityIdentifier isEqualToString:@"sparkle-profile-action-button"])
        return currentFrame;
    if (view.hidden || view.alpha <= 0.01)
        return currentFrame;

    UIView *titleView = objc_getAssociatedObject(headerView, kSPKProfileHeaderTitleViewKey);
    if (titleView && (view == titleView || [view isDescendantOfView:titleView])) {
        return currentFrame;
    }

    BOOL isLeafOrControl = (view.subviews.count == 0) ||
                           [view isKindOfClass:[UIControl class]] ||
                           [view isKindOfClass:[UIButton class]] ||
                           [view isKindOfClass:[UILabel class]] ||
                           [view isKindOfClass:[UIImageView class]];

    if (isLeafOrControl && view != headerView) {
        CGRect rect = [view convertRect:view.bounds toView:headerView];
        if (rect.size.width > 2.0 && rect.size.height > 2.0 && CGRectIntersectsRect(headerView.bounds, rect)) {
            return rect;
        }
    }

    for (UIView *subview in view.subviews) {
        CGRect found = SPKProfileGetAnyButtonFrame(subview, headerView, currentFrame);
        if (!CGRectIsEmpty(found))
            return found;
    }
    return currentFrame;
}

static BOOL SPKProfileIsOwnProfile(id headerView) {
    id user = SPKProfileResolvedUserFromObject(headerView, 0);
    if (!user)
        return NO;
    NSString *profilePK = SPKProfileUserPK(user);
    NSString *currentUserPK = [SPKUtils currentUserPK];
    if (profilePK.length > 0 && currentUserPK.length > 0 && [profilePK isEqualToString:currentUserPK]) {
        return YES;
    }
    return NO;
}

// MARK: - Glass, since iOS 26

// The glass is shared with the inbox button.

static void SPKProfileUpdateGlass(SPKProfileHeaderActionButton *button, UIView *headerView) {
    if (!button || button.spkGlassUnavailable)
        return;

    UIView *glassView = button.spkGlassView;
    if (!glassView) {
        glassView = SPKChromeGlassMirrorMakeBubble(@"sparkle-profile-action-glass");
        if (!glassView) {
            button.spkGlassUnavailable = YES; // before iOS 26: not tried again
            return;
        }
        button.spkGlassView = glassView;
    }

    SPKChromeGlassMirrorAttach(glassView, button);

    // Same glass as the buttons beside it.
    SPKChromeGlassMirrorSync(glassView, headerView);
}

// MARK: - Long names

static UIView *SPKProfileFindTitleView(UIView *view) {
    if ([view.accessibilityIdentifier isEqualToString:@"sparkle-profile-action-button"])
        return nil;
    if ([NSStringFromClass([view class]) containsString:@"TitleView"]) {
        return view;
    }
    for (UIView *subview in view.subviews) {
        UIView *found = SPKProfileFindTitleView(subview);
        if (found)
            return found;
    }
    return nil;
}

static UILabel *SPKProfileFindUsernameLabel(UIView *view) {
    if ([view isKindOfClass:[UILabel class]] && [(UILabel *)view text].length > 0) {
        return (UILabel *)view;
    }
    for (UIView *subview in view.subviews) {
        UILabel *found = SPKProfileFindUsernameLabel(subview);
        if (found)
            return found;
    }
    return nil;
}

// Instagram does not know about this button, so a long name would go under it. The name ends
// before the button.
static void SPKProfileClampTitleToButton(UIView *headerView, CGFloat buttonMinX) {
    if (!headerView || buttonMinX <= 1.0)
        return;                            // not placed yet
    CGFloat limitX = buttonMinX - 8.0;     // a space before the button

    UIView *titleView = SPKProfileFindTitleView(headerView);
    if (!titleView)
        return;

    CGRect titleInHeader = [titleView convertRect:titleView.bounds toView:headerView];
    CGFloat titleOverflow = CGRectGetMaxX(titleInHeader) - limitX;
    if (titleOverflow > 0.0) {
        CGRect frame = titleView.frame;
        frame.size.width = MAX(0.0, frame.size.width - titleOverflow);
        titleView.frame = frame;
        titleView.clipsToBounds = YES;
    }

    UILabel *label = SPKProfileFindUsernameLabel(titleView);
    if (label) {
        CGRect labelInHeader = [label convertRect:label.bounds toView:headerView];
        CGFloat labelOverflow = CGRectGetMaxX(labelInHeader) - limitX;
        if (labelOverflow > 0.0) {
            CGRect frame = label.frame;
            frame.size.width = MAX(0.0, frame.size.width - labelOverflow);
            label.frame = frame;
            label.lineBreakMode = NSLineBreakByTruncatingTail;
        }
    }
}

static void SPKProfilePlaceActionButton(UIView *headerView, BOOL titleIsCentered, BOOL reconfigure) {
    if (![SPKUtils getBoolPref:@"profile_action_btn"]) {
        SPKProfileHeaderActionButton *button = objc_getAssociatedObject(headerView, kSPKProfileHeaderActionButtonAssocKey);
        if (button) {
            button.hidden = YES;
            [button removeFromSuperview];
            objc_setAssociatedObject(button, kSPKProfileLastExpectedFrameKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }

    BOOL ownProfile = titleIsCentered || SPKProfileIsOwnProfile(headerView);

    // Never on the account's own profile.
    if (ownProfile) {
        SPKProfileHeaderActionButton *button = objc_getAssociatedObject(headerView, kSPKProfileHeaderActionButtonAssocKey);
        if (button) {
            button.hidden = YES;
            [button removeFromSuperview];
            objc_setAssociatedObject(button, kSPKProfileLastExpectedFrameKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }

    // On other profiles, on the right
    SPKProfileHeaderActionButton *button = SPKProfileGetOrCreateActionButton(headerView);
    button.fallbackToCurrentUser = NO;

    // The menu takes time to build, so only when asked or the first time.
    if (reconfigure || !button.spkDidConfigure) {
        SPKConfigureProfileActionButton(button);
    }

    if (button.hidden) {
        [button removeFromSuperview];
        objc_setAssociatedObject(button, kSPKProfileLastExpectedFrameKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }

    if (button.superview != headerView) {
        [headerView addSubview:button];
    }

    // The glass can change even when the button does not move.
    SPKProfileUpdateGlass(button, headerView);

    CGFloat w = CGRectGetWidth(headerView.bounds);
    CGFloat h = CGRectGetHeight(headerView.bounds);
    if (w < 60.0 || h < 20.0)
        return;

    CGFloat btnW = kSPKProfileActionButtonWidth;
    CGFloat btnH = kSPKProfileActionButtonHeight;

    CGFloat x;
    CGFloat centerY;

    // Left of the existing buttons
    CGRect anchorFrame = SPKProfileGetTrailingAnchorFrame(headerView);
    BOOL placedFromAnchor = NO;

    if (!CGRectIsEmpty(anchorFrame)) {
        // The same space as between Instagram's buttons.
        CGFloat spacing = 10.0;
        x = anchorFrame.origin.x - spacing - btnW;
        centerY = CGRectGetMidY(anchorFrame);

        // Always in the right half: a position further left comes from a title that is moving.
        placedFromAnchor = (x >= w * 0.5);
    }

    NSValue *lastVal = objc_getAssociatedObject(button, kSPKProfileLastExpectedFrameKey);
    CGRect lastFrame = lastVal ? [lastVal CGRectValue] : CGRectZero;

    if (!placedFromAnchor) {
        // No button was found, which happens while the header collapses. The last good place is
        // kept.
        if (lastVal) {
            // The name still has to end before the button.
            SPKProfileClampTitleToButton(headerView, CGRectGetMinX(lastFrame));
            return;
        }
        CGRect anyBtnFrame = SPKProfileGetAnyButtonFrame(headerView, headerView, CGRectZero);
        if (!CGRectIsEmpty(anyBtnFrame) && CGRectGetMidX(anyBtnFrame) >= w * 0.5) {
            centerY = CGRectGetMidY(anyBtnFrame);
        } else {
            centerY = h - 22.0;
        }
        x = w - btnW - 12.0;
    }

    CGFloat y = centerY - btnH * 0.5;
    CGRect expectedFrame = CGRectMake(floor(x), floor(y), btnW, btnH);

    // The name ends before the new place of the button.
    SPKProfileClampTitleToButton(headerView, CGRectGetMinX(expectedFrame));

    if (button.superview == headerView && CGRectEqualToRect(expectedFrame, lastFrame)) {
        return; // already in place
    }

    button.frame = expectedFrame;
    objc_setAssociatedObject(button, kSPKProfileLastExpectedFrameKey, [NSValue valueWithCGRect:expectedFrame], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [headerView bringSubviewToFront:button];
}

static void (*orig_profileHeaderConfigure)(id, SEL, id, id, id, BOOL);

static void hooked_configureProfileHeaderView(id self, SEL _cmd, id titleView, id leftButtons, id rightButtons, BOOL titleIsCentered) {
    // On the account's own profile, in the group on the left
    BOOL ownProfile = titleIsCentered || SPKProfileIsOwnProfile(self);

    if (ownProfile && [SPKUtils getBoolPref:@"profile_action_btn"]) {
        // As a button of the bar
        SPKProfileHeaderActionButton *button = SPKProfileGetOrCreateActionButton((UIView *)self);
        button.fallbackToCurrentUser = YES;
        SPKConfigureProfileActionButton(button);

        if (!button.hidden) {
            // After the + button
            if ([leftButtons isKindOfClass:[NSArray class]]) {
                NSMutableArray *modifiedLeftButtons = [leftButtons mutableCopy];
                [modifiedLeftButtons addObject:button];
                leftButtons = [modifiedLeftButtons copy];
            } else if (leftButtons == nil) {
                leftButtons = @[ button ];
            }
        }
    }

    orig_profileHeaderConfigure(self, _cmd, titleView, leftButtons, rightButtons, titleIsCentered);

    // Remembers the title, which is not a button
    objc_setAssociatedObject(self, kSPKProfileHeaderTitleViewKey, titleView, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    // Remembers whether the title is centered.
    objc_setAssociatedObject(self, kSPKProfileTitleIsCenteredKey, @(titleIsCentered), OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    UIView *header = (UIView *)self;
    dispatch_async(dispatch_get_main_queue(), ^{
        SPKProfilePlaceActionButton(header, titleIsCentered, YES);
    });
}

static void SPKProfileReplaceActionButtonFromHeader(id headerSelf) {
    if (![headerSelf isKindOfClass:[UIView class]])
        return;
    // As noted above.
    NSNumber *savedTitleIsCentered = objc_getAssociatedObject(headerSelf, kSPKProfileTitleIsCenteredKey);
    BOOL titleIsCentered = savedTitleIsCentered ? savedTitleIsCentered.boolValue : NO;
    SPKProfilePlaceActionButton((UIView *)headerSelf, titleIsCentered, NO);
}

static void (*orig_profileHeaderLayoutSubviews)(id, SEL);

static void hooked_profileHeaderLayoutSubviews(id self, SEL _cmd) {
    if (orig_profileHeaderLayoutSubviews)
        orig_profileHeaderLayoutSubviews(self, _cmd);
    SPKProfileReplaceActionButtonFromHeader(self);
}


extern "C" void SPKInstallProfileActionButtonHooksIfEnabled(void) {
    if (![SPKUtils getBoolPref:@"profile_action_btn"])
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        Class headerClass = SPKResolveIGClass(@"IGProfileNavigationSwift.IGProfileNavigationHeaderView");
        SEL configureSelector = @selector(configureWithTitleView:leftButtons:rightButtons:titleIsCentered:);
        if ([headerClass instancesRespondToSelector:configureSelector]) {
            MSHookMessageEx(headerClass, configureSelector, (IMP)hooked_configureProfileHeaderView, (IMP *)&orig_profileHeaderConfigure);
        }

        SEL layoutSelector = @selector(layoutSubviews);
        if ([headerClass instancesRespondToSelector:layoutSelector]) {
            MSHookMessageEx(headerClass, layoutSelector, (IMP)hooked_profileHeaderLayoutSubviews, (IMP *)&orig_profileHeaderLayoutSubviews);
        }
    });
}
