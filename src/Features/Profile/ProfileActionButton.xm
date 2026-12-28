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
static const void *kSPKProfileLastExpectedFrameKey = &kSPKProfileLastExpectedFrameKey;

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

// The buttons of one side of the header: its left half, or its right half.
static void SPKProfileCollectControls(UIView *view, UIView *headerView, BOOL leading, NSMutableArray<NSValue *> *out) {
    if (!view || !headerView)
        return;
    if ([view.accessibilityIdentifier isEqualToString:@"sparkle-profile-action-button"])
        return;
    if (view.hidden)
        return;

    UIView *titleView = SPKProfileSafeValue(headerView, @"titleView");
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
        BOOL onThisSide = leading ? CGRectGetMaxX(rect) <= w * 0.5 - 10.0 : rect.origin.x >= w * 0.5 + 10.0;
        if (onThisSide && rect.size.width > 2.0 && rect.size.height > 2.0 && CGRectIntersectsRect(headerView.bounds, rect)) {
            [out addObject:[NSValue valueWithCGRect:rect]];
        }
        return; // nothing to find inside a button
    }

    for (UIView *subview in view.subviews) {
        SPKProfileCollectControls(subview, headerView, leading, out);
    }
}

// The first button of the group on the right. The verified badge, further left, does not count.
static CGRect SPKProfileGetTrailingAnchorFrame(UIView *headerView) {
    if (!headerView)
        return CGRectZero;

    NSMutableArray<NSValue *> *frames = [NSMutableArray array];
    SPKProfileCollectControls(headerView, headerView, NO, frames);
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

// The last button of the group on the left.
static CGRect SPKProfileGetLeadingAnchorFrame(UIView *headerView) {
    NSMutableArray<NSValue *> *frames = [NSMutableArray array];
    SPKProfileCollectControls(headerView, headerView, YES, frames);
    CGRect anchor = CGRectZero;
    for (NSValue *value in frames) {
        if (CGRectIsEmpty(anchor) || CGRectGetMaxX(value.CGRectValue) > CGRectGetMaxX(anchor))
            anchor = value.CGRectValue;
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

    UIView *titleView = SPKProfileSafeValue(headerView, @"titleView");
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

// On the account's own profile, the button is on the left and the name starts after it.
static void SPKProfileStartTitleAfterButton(UIView *headerView, CGFloat buttonMaxX) {
    UIView *titleView = SPKProfileFindTitleView(headerView);
    CGFloat overflow = buttonMaxX + 8.0 - CGRectGetMinX([titleView convertRect:titleView.bounds toView:headerView]);
    if (!titleView || overflow <= 0.0)
        return;
    CGRect frame = titleView.frame;
    frame.origin.x += overflow;
    frame.size.width = MAX(0.0, frame.size.width - overflow);
    titleView.frame = frame;
    titleView.clipsToBounds = YES;
}

static void SPKProfileMakeRoomForButton(UIView *headerView, CGRect buttonFrame, BOOL ownProfile) {
    if (ownProfile)
        SPKProfileStartTitleAfterButton(headerView, CGRectGetMaxX(buttonFrame));
    else
        SPKProfileClampTitleToButton(headerView, CGRectGetMinX(buttonFrame));
}

static void SPKProfileRemoveActionButton(SPKProfileHeaderActionButton *button) {
    if (!button)
        return;
    [button removeFromSuperview];
    objc_setAssociatedObject(button, kSPKProfileLastExpectedFrameKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// Placed beside Instagram's own buttons: on the right, or on the left on the account's own
// profile, where the right side is full.
static void SPKProfilePlaceActionButton(UIView *headerView) {
    if (![SPKUtils getBoolPref:@"profile_action_btn"]) {
        SPKProfileRemoveActionButton(objc_getAssociatedObject(headerView, kSPKProfileHeaderActionButtonAssocKey));
        return;
    }
    BOOL ownProfile = SPKProfileIsOwnProfile(headerView);
    SPKProfileHeaderActionButton *button = SPKProfileGetOrCreateActionButton(headerView);
    button.fallbackToCurrentUser = ownProfile;

    // The menu takes time to build, so only the first time.
    if (!button.spkDidConfigure)
        SPKConfigureProfileActionButton(button);
    if (button.hidden) {
        SPKProfileRemoveActionButton(button);
        return;
    }

    if (button.superview != headerView)
        [headerView addSubview:button];
    // The glass can change even when the button does not move.
    SPKProfileUpdateGlass(button, headerView);

    CGFloat width = CGRectGetWidth(headerView.bounds);
    CGFloat height = CGRectGetHeight(headerView.bounds);
    if (width < 60.0 || height < 20.0)
        return;

    // The same space as between Instagram's buttons.
    CGFloat const spacing = 10.0;
    CGRect anchor = ownProfile ? SPKProfileGetLeadingAnchorFrame(headerView) : SPKProfileGetTrailingAnchorFrame(headerView);
    CGFloat x = ownProfile ? CGRectGetMaxX(anchor) + spacing : CGRectGetMinX(anchor) - spacing - kSPKProfileActionButtonWidth;
    CGFloat centerY = CGRectGetMidY(anchor);
    // A place in the other half comes from a title that is moving.
    BOOL inItsHalf = ownProfile ? x + kSPKProfileActionButtonWidth <= width * 0.5 : x >= width * 0.5;

    NSValue *lastValue = objc_getAssociatedObject(button, kSPKProfileLastExpectedFrameKey);
    if (CGRectIsEmpty(anchor) || !inItsHalf) {
        // No button was found, which happens while the header collapses. The last good place is
        // kept.
        if (lastValue) {
            SPKProfileMakeRoomForButton(headerView, lastValue.CGRectValue, ownProfile);
            return;
        }
        CGRect other = SPKProfileGetAnyButtonFrame(headerView, headerView, CGRectZero);
        BOOL sameHalf = !CGRectIsEmpty(other) && (CGRectGetMidX(other) < width * 0.5) == ownProfile;
        centerY = sameHalf ? CGRectGetMidY(other) : height - 22.0;
        x = ownProfile ? 12.0 : width - kSPKProfileActionButtonWidth - 12.0;
    }

    CGRect frame = CGRectMake(floor(x), floor(centerY - kSPKProfileActionButtonHeight * 0.5), kSPKProfileActionButtonWidth, kSPKProfileActionButtonHeight);
    SPKProfileMakeRoomForButton(headerView, frame, ownProfile);
    if (lastValue && CGRectEqualToRect(frame, lastValue.CGRectValue))
        return;
    button.frame = frame;
    objc_setAssociatedObject(button, kSPKProfileLastExpectedFrameKey, [NSValue valueWithCGRect:frame], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [headerView bringSubviewToFront:button];
}

static void (*orig_profileHeaderLayoutSubviews)(id, SEL);
static void hooked_profileHeaderLayoutSubviews(id self, SEL _cmd) {
    if (orig_profileHeaderLayoutSubviews)
        orig_profileHeaderLayoutSubviews(self, _cmd);
    SPKProfilePlaceActionButton((UIView *)self);
}

extern "C" void SPKInstallProfileActionButtonHooksIfEnabled(void) {
    if (![SPKUtils getBoolPref:@"profile_action_btn"])
        return;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        Class headerClass = SPKResolveIGClass(@"IGProfileNavigationSwift.IGProfileNavigationHeaderView");
        if ([headerClass instancesRespondToSelector:@selector(layoutSubviews)])
            MSHookMessageEx(headerClass, @selector(layoutSubviews), (IMP)hooked_profileHeaderLayoutSubviews, (IMP *)&orig_profileHeaderLayoutSubviews);
    });
}
