#import <objc/message.h>
#import <objc/runtime.h>

#import "../../InstagramHeaders.h"
#import "../../Shared/ActionButton/ActionButtonLookupUtils.h"
#import "../../Shared/Playback/SPKPlaybackPanel.h"
#import "../../Shared/UI/SPKChrome.h"
#import "../../Utils.h"

static NSString *const kSPKReelsMoreButtonIdentifier = @"more-options-button";
static NSInteger const kSPKReelsSpeedBadgeTag = 926012;
// The action button; the speed is written above it.
static NSInteger const kSPKReelsActionButtonTag = 921342;
static const void *kSPKReelsMoreLongPressAssocKey = &kSPKReelsMoreLongPressAssocKey;
static const void *kSPKReelsSpeedLabelAssocKey = &kSPKReelsSpeedLabelAssocKey;

// YES while the tweak changes the speed, to tell it apart from Instagram.
static BOOL sSPKReelsPlaybackApplyingSpeed = NO;
static BOOL sSPKReelsPlaybackTogglingPlayback = NO;

// The reason Instagram gave for its last pause or play, given again here.
static long long sSPKReelsLastPauseReason = 0;
static long long sSPKReelsLastPlayReason = 0;
static const void *kSPKReelsPausedByPanelAssocKey = &kSPKReelsPausedByPanelAssocKey;

static BOOL SPKReelsPlaybackEnabled(void) {
    return SPKPlaybackControlsEnabled(SPKPlaybackSurfaceReels);
}

static id SPKReelsPlaybackSend(id target, NSString *selectorName) {
    SEL selector = NSSelectorFromString(selectorName);
    if (!target || ![target respondsToSelector:selector])
        return nil;
    @try {
        return ((id (*)(id, SEL))objc_msgSend)(target, selector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static double SPKReelsPlaybackReadDouble(id target, NSString *selectorName) {
    SEL selector = NSSelectorFromString(selectorName);
    if (!target || ![target respondsToSelector:selector])
        return 0.0;
    @try {
        return ((double (*)(id, SEL))objc_msgSend)(target, selector);
    } @catch (__unused NSException *exception) {
        return 0.0;
    }
}

static NSHashTable<UIView *> *SPKReelsPlaybackLiveUFIs(void) {
    static NSHashTable<UIView *> *table;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        table = [NSHashTable weakObjectsHashTable];
    });
    return table;
}

// MARK: - The reel

/// The reel a view belongs to. The one at the center can differ while scrolling.
static UICollectionViewCell *SPKReelsPlaybackVideoCellForView(UIView *view) {
    Class videoCellClass = NSClassFromString(@"IGSundialViewerVideoCell");
    if (!videoCellClass)
        return nil;
    UIView *current = view;
    for (NSInteger depth = 0; current && depth < 25; depth++) {
        if ([current isKindOfClass:videoCellClass])
            return (UICollectionViewCell *)current;
        current = current.superview;
    }
    return nil;
}

static id SPKReelsPlaybackVideoView(UICollectionViewCell *cell) {
    id videoView = SPKReelsPlaybackSend(cell, @"videoView");
    return [videoView respondsToSelector:NSSelectorFromString(@"totalPlaybackTime")] ? videoView : nil;
}

static id SPKReelsPlaybackItem(UICollectionViewCell *cell) {
    if (!cell)
        return nil;
    return SPKSundialCellMedia(cell) ?: SPKReelsPlaybackSend(cell, @"video");
}

static BOOL SPKReelsPlaybackCellIsOnScreen(UICollectionViewCell *cell) {
    UIWindow *window = cell.window;
    if (!window || cell.hidden)
        return NO;
    CGRect frame = [cell convertRect:cell.bounds toView:nil];
    CGFloat midY = CGRectGetMidY(frame);
    CGFloat midX = CGRectGetMidX(frame);
    return CGRectContainsPoint(window.bounds, CGPointMake(midX, midY));
}

static void SPKReelsPlaybackApplySpeed(UICollectionViewCell *cell, double speed) {
    SEL selector = NSSelectorFromString(@"setPlaybackSpeed:");
    if (![cell respondsToSelector:selector])
        return;
    sSPKReelsPlaybackApplyingSpeed = YES;
    @try {
        ((void (*)(id, SEL, float))objc_msgSend)(cell, selector, (float)speed);
    } @catch (__unused NSException *exception) {
    }
    sSPKReelsPlaybackApplyingSpeed = NO;
}

static BOOL SPKReelsPlaybackIsPlaying(UICollectionViewCell *cell) {
    SEL selector = @selector(isPlaying);
    if (![cell respondsToSelector:selector])
        return NO;
    @try {
        return ((BOOL (*)(id, SEL))objc_msgSend)(cell, selector);
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

static void SPKReelsPlaybackSendReason(UICollectionViewCell *cell, NSString *selectorName, long long reason) {
    SEL selector = NSSelectorFromString(selectorName);
    if (![cell respondsToSelector:selector])
        return;
    sSPKReelsPlaybackTogglingPlayback = YES;
    @try {
        ((void (*)(id, SEL, long long))objc_msgSend)(cell, selector, reason);
    } @catch (__unused NSException *exception) {
    }
    sSPKReelsPlaybackTogglingPlayback = NO;
}

/// Instagram's object for taps on the reel.
static id SPKReelsPlaybackGestureController(UICollectionViewCell *cell) {
    return [SPKUtils getIvarForObj:cell name:"$__lazy_storage_$_gestureController"];
}

/// Its tap.
static UIGestureRecognizer *SPKReelsPlaybackSingleTapRecognizer(id gestureController) {
    id recognizer = [SPKUtils getIvarForObj:gestureController name:"singleTapRecognizer"];
    return [recognizer isKindOfClass:[UIGestureRecognizer class]] ? recognizer : nil;
}

/// Pauses or plays the way a tap does, so Instagram shows its paused look. NO when a tap does
/// something else, such as muting.
static BOOL SPKReelsPlaybackToggleThroughTap(UICollectionViewCell *cell) {
    id sectionController = SPKReelsPlaybackSend(cell, @"delegate");
    id configuration = SPKReelsPlaybackSend(sectionController, @"playbackControlsTestConfiguration")
                           ?: [SPKUtils getIvarForObj:sectionController name:"_playbackControlsTestConfiguration"];
    SEL tapToPauseEnabled = NSSelectorFromString(@"tapToPauseEnabled");
    if (![configuration respondsToSelector:tapToPauseEnabled] ||
        !((BOOL (*)(id, SEL))objc_msgSend)(configuration, tapToPauseEnabled))
        return NO;

    id gestureController = SPKReelsPlaybackGestureController(cell);
    UIGestureRecognizer *recognizer = SPKReelsPlaybackSingleTapRecognizer(gestureController);
    SEL singleTap = @selector(gestureController:didObserveSingleTap:);
    if (!gestureController || !recognizer || ![cell respondsToSelector:singleTap])
        return NO;
    @try {
        ((void (*)(id, SEL, id, id))objc_msgSend)(cell, singleTap, gestureController, recognizer);
    } @catch (NSException *exception) {
        SPKLog(@"Reels", @"Could not pause or resume the reel: %@", exception);
        return NO;
    }
    return YES;
}

static SPKPlaybackTarget *SPKReelsPlaybackTargetForCell(UICollectionViewCell *cell) {
    __weak UICollectionViewCell *weakCell = cell;
    SPKPlaybackTarget *target = [SPKPlaybackTarget new];
    target.isAvailable = ^BOOL {
        UICollectionViewCell *strongCell = weakCell;
        return SPKReelsPlaybackEnabled() && SPKReelsPlaybackCellIsOnScreen(strongCell) && SPKReelsPlaybackVideoView(strongCell) != nil;
    };
    target.currentTime = ^double {
        return SPKReelsPlaybackReadDouble(SPKReelsPlaybackVideoView(weakCell), @"currentPlaybackTime");
    };
    target.duration = ^double {
        return SPKReelsPlaybackReadDouble(SPKReelsPlaybackVideoView(weakCell), @"totalPlaybackTime");
    };
    target.isPlaying = ^BOOL {
        return SPKReelsPlaybackIsPlaying(weakCell);
    };
    target.seek = ^(double time, void (^completion)(void)) {
        UICollectionViewCell *strongCell = weakCell;
        SEL cellSeek = NSSelectorFromString(@"seekToTime:preciseTime:trigger:isSeekingOnTap:completionHandler:");
        // Its details are not needed.
        id handler = ^{
            completion();
        };
        @try {
            if ([strongCell respondsToSelector:cellSeek]) {
                ((void (*)(id, SEL, double, BOOL, long long, BOOL, id))objc_msgSend)(strongCell, cellSeek, time, YES, 0, NO, handler);
                return;
            }
        } @catch (__unused NSException *exception) {
        }
        completion();
    };
    target.togglePlayback = ^{
        UICollectionViewCell *strongCell = weakCell;
        BOOL pausing = SPKReelsPlaybackIsPlaying(strongCell);
        if (!objc_getAssociatedObject(strongCell, kSPKReelsPausedByPanelAssocKey) && SPKReelsPlaybackToggleThroughTap(strongCell))
            return;
        if (pausing)
            SPKReelsPlaybackSendReason(strongCell, @"pauseWithReason:", sSPKReelsLastPauseReason);
        else
            SPKReelsPlaybackSendReason(strongCell, @"playWithReason:", sSPKReelsLastPlayReason);
        // Instagram does not know about this pause, so the next tap on the reel plays it.
        objc_setAssociatedObject(strongCell, kSPKReelsPausedByPanelAssocKey, pausing ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    };
    target.resumeAfterSeek = ^{
        UICollectionViewCell *strongCell = weakCell;
        // Paused on purpose: stays paused.
        if (objc_getAssociatedObject(strongCell, kSPKReelsPausedByPanelAssocKey))
            return;
        SPKReelsPlaybackSendReason(strongCell, @"playWithReason:", sSPKReelsLastPlayReason);
    };
    target.speedItem = ^id {
        return SPKReelsPlaybackItem(weakCell);
    };
    target.applySpeed = ^(double speed) {
        SPKReelsPlaybackApplySpeed(weakCell, speed);
    };
    return target;
}

/// Instagram sets the speed back to 1x often: the chosen speed is kept. Its own 2x stays.
static float SPKReelsPlaybackIncomingSpeed(UIView *view, float speed) {
    if (sSPKReelsPlaybackApplyingSpeed || !SPKPlaybackSpeedIsNormal(speed) || !SPKReelsPlaybackEnabled())
        return speed;
    UICollectionViewCell *cell = SPKReelsPlaybackVideoCellForView(view);
    if (!cell)
        return speed;
    double wanted = SPKPlaybackSpeedEffective(SPKPlaybackSurfaceReels, SPKReelsPlaybackItem(cell));
    if (SPKPlaybackSpeedIsNormal(wanted))
        return speed;
    return (float)wanted;
}

static void SPKReelsPlaybackSyncSpeed(UICollectionViewCell *cell) {
    if (!SPKReelsPlaybackEnabled() || !cell)
        return;
    double wanted = SPKPlaybackSpeedEffective(SPKPlaybackSurfaceReels, SPKReelsPlaybackItem(cell));
    // The speed is unknown before the reel plays.
    id reported = SPKReelsPlaybackSend(cell, @"playbackSpeed");
    double current = [reported respondsToSelector:@selector(doubleValue)] ? [reported doubleValue] : 1.0;
    if (fabs(current - wanted) > 0.001)
        SPKReelsPlaybackApplySpeed(cell, wanted);
}

// MARK: - The "…" button and the speed

static UIView *SPKReelsSearchMoreButton(UIView *root, NSUInteger depth) {
    if (!root)
        return nil;
    if ([root.accessibilityIdentifier hasSuffix:kSPKReelsMoreButtonIdentifier])
        return root;
    if (depth >= 5)
        return nil;
    for (UIView *subview in root.subviews) {
        UIView *found = SPKReelsSearchMoreButton(subview, depth + 1);
        if (found)
            return found;
    }
    return nil;
}

/// The "…" button of the reel.
static UIView *SPKReelsFindMoreButton(UIView *verticalUFI) {
    id button = SPKReelsPlaybackSend(verticalUFI, @"moreOptionsButton");
    if ([button isKindOfClass:[UIView class]])
        return (UIView *)button;
    return SPKReelsSearchMoreButton(verticalUFI, 0);
}

@interface SPKReelsPlaybackGestureHandler : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)handleLongPress:(UILongPressGestureRecognizer *)recognizer;
- (void)handleBadgeTap:(UIButton *)badge;
@end

static void SPKReelsPresentPanel(UIView *anchor, UIView *source) {
    UICollectionViewCell *cell = SPKReelsPlaybackVideoCellForView(anchor);
    if (!SPKReelsPlaybackEnabled() || !SPKReelsPlaybackVideoView(cell)) {
        return;
    }
    [[UISelectionFeedbackGenerator new] selectionChanged];
    SPKPlaybackPanelPresentFromSource(anchor, source, SPKPlaybackSurfaceReels, SPKReelsPlaybackTargetForCell(cell));
}

@implementation SPKReelsPlaybackGestureHandler

+ (instancetype)shared {
    static SPKReelsPlaybackGestureHandler *handler;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        handler = [SPKReelsPlaybackGestureHandler new];
    });
    return handler;
}

- (void)handleLongPress:(UILongPressGestureRecognizer *)recognizer {
    if (recognizer.state != UIGestureRecognizerStateBegan)
        return;
    SPKReelsPresentPanel(recognizer.view, recognizer.view);
}

- (void)handleBadgeTap:(UIButton *)badge {
    // Opens from the speed, but stays as long as the "…" button: the speed disappears at 1x.
    UIView *moreButton = SPKReelsFindMoreButton(badge.superview);
    SPKReelsPresentPanel(moreButton.window ? moreButton : badge, badge);
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    return SPKReelsPlaybackEnabled();
}

// Goes before Instagram's own gestures on the button. Scrolling still works from there.
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
    shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer {
    return ![otherGestureRecognizer.view isKindOfClass:[UIScrollView class]];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
    shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer {
    return NO;
}
@end

/// The speed, hidden from screenshots with the rest of the tweak.
static UILabel *SPKReelsSpeedIndicatorLabel(UIButton *indicator) {
    return objc_getAssociatedObject(indicator, kSPKReelsSpeedLabelAssocKey);
}

static UIButton *SPKReelsSpeedIndicator(UIView *verticalUFI) {
    UIView *existing = [verticalUFI viewWithTag:kSPKReelsSpeedBadgeTag];
    if ([existing isKindOfClass:[UIButton class]])
        return (UIButton *)existing;

    // The button receives the tap; only its text is hidden from screenshots.
    UIButton *indicator = [UIButton buttonWithType:UIButtonTypeCustom];
    indicator.tag = kSPKReelsSpeedBadgeTag;
    indicator.adjustsImageWhenHighlighted = NO;
    indicator.accessibilityLabel = @"Playback controls";
    [indicator addTarget:[SPKReelsPlaybackGestureHandler shared]
                  action:@selector(handleBadgeTap:)
        forControlEvents:UIControlEventTouchUpInside];

    SPKChromeCanvas *canvas = [[SPKChromeCanvas alloc] init];
    canvas.userInteractionEnabled = NO;
    [indicator addSubview:canvas];

    UILabel *label = [UILabel new];
    label.font = [UIFont monospacedDigitSystemFontOfSize:16.0 weight:UIFontWeightBold];
    label.textAlignment = NSTextAlignmentCenter;
    label.translatesAutoresizingMaskIntoConstraints = NO;
    // The same shadow as Instagram's icons.
    label.layer.shadowColor = UIColor.blackColor.CGColor;
    label.layer.shadowOpacity = 0.24;
    label.layer.shadowRadius = 1.8;
    label.layer.shadowOffset = CGSizeMake(0.0, 1.0);
    label.layer.masksToBounds = NO;
    [canvas.contentContainer addSubview:label];

    // Attached to this view, since the inner one is replaced later.
    [NSLayoutConstraint activateConstraints:@[
        [canvas.leadingAnchor constraintEqualToAnchor:indicator.leadingAnchor],
        [canvas.trailingAnchor constraintEqualToAnchor:indicator.trailingAnchor],
        [canvas.topAnchor constraintEqualToAnchor:indicator.topAnchor],
        [canvas.bottomAnchor constraintEqualToAnchor:indicator.bottomAnchor],
        [label.centerXAnchor constraintEqualToAnchor:canvas.centerXAnchor],
        [label.centerYAnchor constraintEqualToAnchor:canvas.centerYAnchor],
    ]];
    objc_setAssociatedObject(indicator, kSPKReelsSpeedLabelAssocKey, label, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    [verticalUFI addSubview:indicator];
    return indicator;
}

/// The color of Instagram's buttons, brighter over an HDR video.
static UIColor *SPKReelsNativeUFITint(UIView *verticalUFI) {
    id likeButton = SPKReelsPlaybackSend(verticalUFI, @"ufiLikeButton");
    if (![likeButton isKindOfClass:[UIButton class]])
        return UIColor.whiteColor;
    UIButton *like = (UIButton *)likeButton;
    return like.imageView.tintColor ?: like.tintColor ?: UIColor.whiteColor;
}

/// The same shadow as the action button.
static void SPKReelsMirrorShadow(CALayer *source, CALayer *target) {
    if (!source || !target || !source.shadowColor)
        return;
    if (target.shadowOpacity != source.shadowOpacity)
        target.shadowOpacity = source.shadowOpacity;
    if (target.shadowRadius != source.shadowRadius)
        target.shadowRadius = source.shadowRadius;
    if (!CGSizeEqualToSize(target.shadowOffset, source.shadowOffset))
        target.shadowOffset = source.shadowOffset;
    if (!CGColorEqualToColor(target.shadowColor, source.shadowColor))
        target.shadowColor = source.shadowColor;
}

/// What the speed is placed above: the action button, or the like button without it.
static UIView *SPKReelsIndicatorAnchor(UIView *verticalUFI) {
    // The action button is a few levels up.
    UIView *actionButton = nil;
    UIView *ancestor = verticalUFI.superview;
    for (NSInteger depth = 0; ancestor && !actionButton && depth < 5; depth++) {
        for (UIView *subview in ancestor.subviews) {
            if (subview.tag == kSPKReelsActionButtonTag) {
                actionButton = subview;
                break;
            }
        }
        ancestor = ancestor.superview;
    }
    // Even when faded, or the speed would cover it for a moment.
    if (actionButton && !actionButton.hidden)
        return actionButton;
    id likeButton = SPKReelsPlaybackSend(verticalUFI, @"ufiLikeButton");
    return [likeButton isKindOfClass:[UIView class]] ? (UIView *)likeButton : nil;
}

/// Writes the speed above the buttons, with their color.
static void SPKReelsUpdateSpeedBadge(UIView *verticalUFI, UIView *moreButton) {
    UICollectionViewCell *cell = SPKReelsPlaybackVideoCellForView(verticalUFI);
    double speed = cell ? SPKPlaybackSpeedEffective(SPKPlaybackSurfaceReels, SPKReelsPlaybackItem(cell)) : 1.0;
    UIView *existing = [verticalUFI viewWithTag:kSPKReelsSpeedBadgeTag];
    UIView *anchor = SPKReelsIndicatorAnchor(verticalUFI);
    if (!SPKReelsPlaybackEnabled() || !cell || !anchor || SPKPlaybackSpeedIsNormal(speed)) {
        [existing removeFromSuperview];
        return;
    }

    UIButton *indicator = SPKReelsSpeedIndicator(verticalUFI);
    UILabel *textLabel = SPKReelsSpeedIndicatorLabel(indicator);
    NSString *label = SPKPlaybackSpeedLabel(speed);
    if (![textLabel.text isEqualToString:label]) {
        [UIView performWithoutAnimation:^{
            textLabel.text = label;
            [indicator layoutIfNeeded];
        }];
    }
    indicator.accessibilityValue = label;

    textLabel.textColor = SPKReelsNativeUFITint(verticalUFI);
    if ([anchor isKindOfClass:[SPKChromeButton class]])
        SPKReelsMirrorShadow(((SPKChromeButton *)anchor).iconView.layer, textLabel.layer);
    SPKChromeEnableExtendedDynamicRangeContent(indicator);
    SPKChromeEnableExtendedDynamicRangeContent(textLabel);
    // Keeps Instagram's buttons bright over an HDR video.
    SPKChromeEnableExtendedDynamicRangeContent(verticalUFI);

    CGSize size = [textLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX, 28.0)];
    size.width = MAX(size.width, 44.0);
    size.height = 28.0;
    CGRect anchorFrame = [anchor convertRect:anchor.bounds toView:verticalUFI];
    CGRect frame = CGRectMake(round(CGRectGetMidX(anchorFrame) - size.width / 2.0),
                              CGRectGetMinY(anchorFrame) - size.height - 2.0,
                              size.width,
                              size.height);
    if (!CGRectEqualToRect(indicator.frame, frame))
        indicator.frame = frame;
    indicator.alpha = moreButton ? moreButton.alpha : 1.0;
    [verticalUFI bringSubviewToFront:indicator];
    if (moreButton)
        SPKPlaybackPanelAdoptSource(moreButton, indicator);
}

static void SPKReelsInstallPlaybackControls(UIView *verticalUFI) {
    if (!verticalUFI)
        return;

    [SPKReelsPlaybackLiveUFIs() addObject:verticalUFI];
    UIView *moreButton = SPKReelsFindMoreButton(verticalUFI);
    if (moreButton && !objc_getAssociatedObject(moreButton, kSPKReelsMoreLongPressAssocKey)) {
        SPKReelsPlaybackGestureHandler *handler = [SPKReelsPlaybackGestureHandler shared];
        UILongPressGestureRecognizer *longPress = [[UILongPressGestureRecognizer alloc] initWithTarget:handler
                                                                                                 action:@selector(handleLongPress:)];
        longPress.minimumPressDuration = 0.4;
        longPress.delegate = handler;
        [moreButton addGestureRecognizer:longPress];
        objc_setAssociatedObject(moreButton, kSPKReelsMoreLongPressAssocKey, longPress, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    verticalUFI.clipsToBounds = NO;
    SPKReelsUpdateSpeedBadge(verticalUFI, moreButton);
}

static void SPKReelsRefreshAllPlaybackControls(void) {
    for (UIView *verticalUFI in SPKReelsPlaybackLiveUFIs().allObjects) {
        SPKReelsInstallPlaybackControls(verticalUFI);
        SPKReelsPlaybackSyncSpeed(SPKReelsPlaybackVideoCellForView(verticalUFI));
    }
}

// MARK: - Hooks

%group SPKReelsPlaybackControlsUFIHooks

%hook IGSundialViewerVerticalUFI
- (void)layoutSubviews {
    %orig;
    SPKReelsInstallPlaybackControls((UIView *)self);
}
%end

%end

// Instagram sets the speed on the video itself. It has two kinds of videos.
%group SPKReelsPlaybackVideoViewHooks
%hook SPKReelsPlaybackVideoViewClass
- (void)setPlaybackSpeed:(float)speed {
    %orig(SPKReelsPlaybackIncomingSpeed((UIView *)self, speed));
}

- (void)playWithReason:(long long)reason {
    %orig(reason);
    if (SPKReelsPlaybackEnabled())
        SPKReelsPlaybackSyncSpeed(SPKReelsPlaybackVideoCellForView((UIView *)self));
}
%end
%end

%group SPKReelsPlaybackModernVideoViewHooks
%hook SPKReelsPlaybackModernVideoViewClass
- (void)setPlaybackSpeed:(float)speed {
    %orig(SPKReelsPlaybackIncomingSpeed((UIView *)self, speed));
}

- (void)playWithReason:(long long)reason {
    %orig(reason);
    if (SPKReelsPlaybackEnabled())
        SPKReelsPlaybackSyncSpeed(SPKReelsPlaybackVideoCellForView((UIView *)self));
}
%end
%end

%group SPKReelsPlaybackControlsHooks

%hook IGSundialViewerVideoCell
- (void)gestureController:(id)controller didObserveSingleTap:(id)tap {
    UICollectionViewCell *cell = (UICollectionViewCell *)self;
    if ([objc_getAssociatedObject(cell, kSPKReelsPausedByPanelAssocKey) boolValue]) {
        objc_setAssociatedObject(cell, kSPKReelsPausedByPanelAssocKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!SPKReelsPlaybackIsPlaying(cell)) {
            SPKReelsPlaybackSendReason(cell, @"playWithReason:", sSPKReelsLastPlayReason);
            return;
        }
    }
    %orig(controller, tap);
}

- (void)playWithReason:(long long)reason {
    if (!sSPKReelsPlaybackTogglingPlayback) {
        sSPKReelsLastPlayReason = reason;
        objc_setAssociatedObject(self, kSPKReelsPausedByPanelAssocKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    %orig(reason);
    SPKReelsPlaybackSyncSpeed((UICollectionViewCell *)self);
}

- (void)pauseWithReason:(long long)reason {
    if (!sSPKReelsPlaybackTogglingPlayback)
        sSPKReelsLastPauseReason = reason;
    %orig(reason);
}
%end

%hook IGSundialFeedViewController
- (void)viewDidDisappear:(BOOL)animated {
    %orig(animated);
    SPKPlaybackPanelDismiss(NO);
    if (SPKPlaybackSpeedCurrentScope(SPKPlaybackSurfaceReels) != SPKPlaybackSpeedScopeAlways)
        SPKPlaybackSpeedEndSession(SPKPlaybackSurfaceReels);
}
%end

%end

extern "C" void SPKInstallReelsPlaybackControlsHooksIfEnabled(void) {
    // This class can be ready later, so the installation is tried again.
    Class ufiClass = SPKReelsVerticalUFIClass();
    if (!ufiClass)
        return;

    // Always installed, since the option is read each time.
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        [[NSNotificationCenter defaultCenter] addObserverForName:SPKPlaybackSpeedDidChangeNotification
                                                          object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:^(NSNotification *notification) {
                                                          if ([notification.object integerValue] == SPKPlaybackSurfaceReels)
                                                              SPKReelsRefreshAllPlaybackControls();
                                                      }];
        %init(SPKReelsPlaybackControlsUFIHooks, IGSundialViewerVerticalUFI = ufiClass);
        if (!NSClassFromString(@"IGSundialViewerVideoCell"))
            return;
        %init(SPKReelsPlaybackControlsHooks);

        Class videoViewClass = SPKResolveIGClass(@"IGSundialCommonUIVideoPlayback.IGSundialVideoPlaybackView");
        Class modernVideoViewClass = SPKResolveIGClass(@"IGSundialCommonUIVideoPlayback.IGSundialModernVideoPlaybackView");
        if (videoViewClass) {
            %init(SPKReelsPlaybackVideoViewHooks, SPKReelsPlaybackVideoViewClass = videoViewClass);
        }
        if (modernVideoViewClass) {
            %init(SPKReelsPlaybackModernVideoViewHooks, SPKReelsPlaybackModernVideoViewClass = modernVideoViewClass);
        }
    });
}
