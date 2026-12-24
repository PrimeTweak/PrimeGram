#import <objc/message.h>
#import <objc/runtime.h>

#import "../../InstagramHeaders.h"
#import "../../Shared/ActionButton/ActionButtonCore.h"
#import "../../Shared/ActionButton/SPKActionButtonConfiguration.h"
#import "../../Shared/UI/SPKChrome.h"
#import "../../Utils.h"

static NSInteger const kSPKReelsActionButtonTag = 921342;
static const void *kSPKReelsActionButtonMediaKey = &kSPKReelsActionButtonMediaKey;
static const void *kSPKReelsActionButtonCarouselIndexKey = &kSPKReelsActionButtonCarouselIndexKey;
static CGFloat const kSPKReelsActionButtonSize = 44.0;
static CGFloat const kSPKReelsActionButtonBottomOffset = -5.0;

// The color of Instagram's buttons, which is brighter over an HDR video.
static UIColor *SPKReelsNativeUFIColor(UIView *verticalUFIView) {
    if (!verticalUFIView)
        return UIColor.whiteColor;

    id likeButton = nil;
    SEL selector = @selector(ufiLikeButton);
    if ([verticalUFIView respondsToSelector:selector]) {
        likeButton = ((id (*)(id, SEL))objc_msgSend)(verticalUFIView, selector);
    }

    if (![likeButton isKindOfClass:[UIButton class]])
        return UIColor.whiteColor;

    UIButton *like = (UIButton *)likeButton;
    UIColor *tint = like.imageView.tintColor ?: like.tintColor;
    return tint ?: UIColor.whiteColor;
}

static void SPKApplyReelsNativeUFIColor(UIButton *button, UIColor *color) {
    if (![button isKindOfClass:[UIButton class]])
        return;

    color = color ?: UIColor.whiteColor;
    // Allows the icon to be as bright as Instagram's.
    SPKChromeEnableExtendedDynamicRangeContent(button);
    button.tintAdjustmentMode = UIViewTintAdjustmentModeNormal;
    button.tintColor = color;

    UIImageView *buttonImageView = button.imageView;
    if (buttonImageView) {

        buttonImageView.tintAdjustmentMode = UIViewTintAdjustmentModeNormal;
        buttonImageView.tintColor = color;
        UIImage *image = buttonImageView.image;
        if (image && image.renderingMode != UIImageRenderingModeAlwaysTemplate)
            buttonImageView.image = [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    }

    // Same for the icon inside the button.
    if ([button isKindOfClass:[SPKChromeButton class]]) {
        SPKChromeButton *chromeButton = (SPKChromeButton *)button;
        chromeButton.iconTint = color;

        chromeButton.iconView.tintAdjustmentMode = UIViewTintAdjustmentModeNormal;
        chromeButton.iconView.tintColor = color;
        UIImage *image = chromeButton.iconView.image;
        if (image && image.renderingMode != UIImageRenderingModeAlwaysTemplate)
            chromeButton.iconView.image = [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    }
}

// Copies the shadow of Instagram's buttons. Without one, the usual shadow stays.
static void SPKMirrorReelsUFIShadow(UIButton *button, UIView *verticalUFIView) {
    if (![button isKindOfClass:[SPKChromeButton class]] || !verticalUFIView)
        return;
    CALayer *source = verticalUFIView.layer;
    if (source.shadowOpacity <= 0.0 || !source.shadowColor)
        return;

    CALayer *target = ((SPKChromeButton *)button).iconView.layer;
    if (target.shadowOpacity != source.shadowOpacity)
        target.shadowOpacity = source.shadowOpacity;
    if (target.shadowRadius != source.shadowRadius)
        target.shadowRadius = source.shadowRadius;
    if (!CGSizeEqualToSize(target.shadowOffset, source.shadowOffset))
        target.shadowOffset = source.shadowOffset;
    if (!CGColorEqualToColor(target.shadowColor, source.shadowColor))
        target.shadowColor = source.shadowColor;
}

// MARK: - Finding views

// MARK: - Finding the reel

/// The list that holds the reels.
static UICollectionView *SPKReelsFindPagingCollectionView(UIView *view) {
    Class pagingClass = NSClassFromString(@"IGUnifiedVideoCollectionView");
    if (!pagingClass)
        return nil;
    UIView *current = view.superview;
    for (NSInteger depth = 0; current && depth < 30; depth++) {
        if ([current isKindOfClass:pagingClass])
            return (UICollectionView *)current;
        current = current.superview;
    }
    return nil;
}

/// The reel on screen, from the position of the list.
static UICollectionViewCell *SPKReelsCurrentCellFromPagingView(UICollectionView *pagingView) {
    if (!pagingView)
        return nil;

    CGFloat pageHeight = pagingView.bounds.size.height;
    if (pageHeight <= 0)
        return nil;

    // The one closest to the center.
    CGFloat centerY = pagingView.contentOffset.y + pageHeight / 2.0;

    NSArray<UICollectionViewCell *> *visibleCells = pagingView.visibleCells;
    UICollectionViewCell *bestCell = nil;
    CGFloat bestDistance = CGFLOAT_MAX;

    for (UICollectionViewCell *cell in visibleCells) {
        CGFloat cellCenterY = CGRectGetMidY(cell.frame);
        CGFloat distance = ABS(cellCenterY - centerY);
        if (distance < bestDistance) {
            bestDistance = distance;
            bestCell = cell;
        }
    }

    return bestCell;
}

/// The reel shown by a view.
static id SPKReelsMediaFromCell(UICollectionViewCell *cell) {
    if (!cell)
        return nil;

    id passthrough = SPKSundialCellMedia(cell);
    if (passthrough)
        return passthrough;

    Class mediaClass = NSClassFromString(@"IGMedia");
    if (!mediaClass)
        return nil;

    // A photo keeps it elsewhere.
    id overlayMedia = SPKObjectForSelector(SPKObjectForSelector(cell, @"overlayController"), @"media");
    if ([overlayMedia isKindOfClass:mediaClass])
        return overlayMedia;
    id delegateMedia = SPKObjectForSelector(SPKObjectForSelector(cell, @"delegate"), @"media");
    if ([delegateMedia isKindOfClass:mediaClass])
        return delegateMedia;

    // Searches everything the view holds.
    unsigned int count = 0;
    Ivar *ivars = class_copyIvarList([cell class], &count);
    id found = nil;
    for (unsigned int i = 0; i < count; i++) {
        const char *type = ivar_getTypeEncoding(ivars[i]);
        if (!type || type[0] != '@')
            continue;
        @try {
            id value = object_getIvar(cell, ivars[i]);
            if (value && [value isKindOfClass:mediaClass]) {
                found = value;
                break;
            }
        } @catch (__unused NSException *exception) {
        }
    }
    if (ivars)
        free(ivars);
    return found;
}

// MARK: - Carousels

static NSArray *SPKReelsCarouselChildren(id parentMedia) {
    return SPKActionButtonCarouselChildren(parentMedia);
}

/// The page of this carousel, and no other.
static NSInteger SPKReelsCarouselCurrentIndex(UICollectionViewCell *carouselCell, id parentMedia) {
    if (!carouselCell || !parentMedia)
        return -1;

    NSArray *children = SPKReelsCarouselChildren(parentMedia);
    if (children.count == 0)
        return -1;
    if (children.count == 1)
        return 0;

    NSInteger currentIdx = 0;
    Ivar idxIvar = class_getInstanceVariable([carouselCell class], "_currentIndex");
    if (idxIvar) {
        ptrdiff_t offset = ivar_getOffset(idxIvar);
        currentIdx = *(NSInteger *)((char *)(__bridge void *)carouselCell + offset);
    }

    if (!idxIvar || currentIdx == 0) {
        Ivar fracIvar = class_getInstanceVariable([carouselCell class], "_currentFractionalIndex");
        if (fracIvar) {
            ptrdiff_t offset = ivar_getOffset(fracIvar);
            double fractionalIndex = *(double *)((char *)(__bridge void *)carouselCell + offset);
            NSInteger roundedIdx = (NSInteger)round(fractionalIndex);
            if (roundedIdx > 0)
                currentIdx = roundedIdx;
        }
    }

    Ivar collectionViewIvar = class_getInstanceVariable([carouselCell class], "_collectionView");
    if (collectionViewIvar) {
        UICollectionView *cv = object_getIvar(carouselCell, collectionViewIvar);
        if (cv) {
            CGFloat pageWidth = cv.bounds.size.width;
            if (pageWidth > 0) {
                NSInteger cvIdx = (NSInteger)round(cv.contentOffset.x / pageWidth);
                if (cvIdx > currentIdx)
                    currentIdx = cvIdx;
            }
        }
    }

    if (currentIdx < 0)
        return 0;
    if ((NSUInteger)currentIdx >= children.count)
        return (NSInteger)children.count - 1;

    return currentIdx;
}

// MARK: - The reel of the button

/// The reel this button belongs to, which can differ from the one at the center while
/// scrolling.
static UICollectionViewCell *SPKReelsOwnEnclosingCell(UIView *view) {
    Class carouselClass = NSClassFromString(@"IGSundialViewerCarouselCell");
    Class videoCellClass = NSClassFromString(@"IGSundialViewerVideoCell");
    Class photoCellClass = NSClassFromString(@"IGSundialViewerPhotoCell");
    // Some accounts have this version for photos.
    Class swiftPhotoCellClass = NSClassFromString(@"_TtC24IGSundialViewerPhotoCell29IGSundialViewerPhotoCellSwift");
    UIView *current = view;
    for (NSInteger depth = 0; current && depth < 25; depth++) {
        if ((carouselClass && [current isKindOfClass:carouselClass]) ||
            (videoCellClass && [current isKindOfClass:videoCellClass]) ||
            (photoCellClass && [current isKindOfClass:photoCellClass]) ||
            (swiftPhotoCellClass && [current isKindOfClass:swiftPhotoCellClass])) {
            return (UICollectionViewCell *)current;
        }
        current = current.superview;
    }
    return nil;
}

/// The reel of this button, else the one at the center, else what Instagram gives.
static id SPKReelsMediaProvider(UIView *sourceView) {
    // 1. This button's own reel
    UICollectionViewCell *ownCell = SPKReelsOwnEnclosingCell(sourceView);
    if (ownCell) {
        id media = SPKReelsMediaFromCell(ownCell);
        if (media) {
            return media; // the page is chosen later
        }
    }

    // 2. The reel at the center
    UICollectionView *pagingView = SPKReelsFindPagingCollectionView(sourceView);
    if (pagingView) {
        UICollectionViewCell *currentCell = SPKReelsCurrentCellFromPagingView(pagingView);
        if (currentCell) {
            id media = SPKReelsMediaFromCell(currentCell);
            if (media) {
                return media;
            }
        }
    }

    // 3. What Instagram gives
    id delegate = SPKObjectForSelector(sourceView, @"delegate");
    id media = SPKObjectForSelector(delegate, @"media");
    if (!media)
        media = SPKKVCObject(delegate, @"media");
    return media;
}

static id SPKReelsBulkMediaProvider(UIView *sourceView) {
    UICollectionViewCell *ownCell = SPKReelsOwnEnclosingCell(sourceView);
    if (ownCell) {
        id media = SPKReelsMediaFromCell(ownCell);
        Class carouselClass = NSClassFromString(@"IGSundialViewerCarouselCell");
        if (media && carouselClass && [ownCell isKindOfClass:carouselClass]) {
            NSArray *children = SPKReelsCarouselChildren(media);
            if (children.count > 1)
                return media;
        }
    }
    return SPKReelsMediaProvider(sourceView);
}

// MARK: - Page of a carousel

static NSInteger SPKReelsCurrentIndexFromVerticalUFI(UIView *verticalUFIView) {
    if (!verticalUFIView)
        return -1;

    for (NSString *selectorName in @[ @"pageIndicator" ]) {
        id indicator = SPKObjectForSelector(verticalUFIView, selectorName);
        if ([indicator isKindOfClass:[UIPageControl class]])
            return (NSInteger)((UIPageControl *)indicator).currentPage;
        NSNumber *currentPageNumber = [SPKUtils numericValueForObj:indicator selectorName:@"currentPage"];
        if (currentPageNumber)
            return currentPageNumber.integerValue;
    }

    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:verticalUFIView];
    while (queue.count > 0) {
        UIView *candidate = queue.firstObject;
        [queue removeObjectAtIndex:0];
        if ([candidate isKindOfClass:[UIPageControl class]])
            return (NSInteger)((UIPageControl *)candidate).currentPage;
        for (UIView *subview in candidate.subviews)
            [queue addObject:subview];
    }

    return -1;
}

static NSInteger SPKReelsCurrentIndexForContext(UIView *sourceView) {
    // This button's own carousel
    UICollectionViewCell *ownCell = SPKReelsOwnEnclosingCell(sourceView);
    if (ownCell) {
        id parentMedia = SPKReelsMediaFromCell(ownCell);
        Class carouselClass = NSClassFromString(@"IGSundialViewerCarouselCell");
        if (carouselClass && [ownCell isKindOfClass:carouselClass] && parentMedia) {
            NSInteger carouselIndex = SPKReelsCarouselCurrentIndex(ownCell, parentMedia);
            if (carouselIndex >= 0)
                return carouselIndex;
        }
    }

    // Else the dots on screen
    NSInteger ufiIndex = SPKReelsCurrentIndexFromVerticalUFI(sourceView);
    return ufiIndex >= 0 ? ufiIndex : 0;
}

// MARK: - Text and repost

static NSString *SPKReelsCaptionForContext(SPKActionButtonContext *context, id media, NSArray *entries, NSInteger currentIndex) {
    NSString *caption = SPKCaptionFromMediaObject(media);
    if (caption.length > 0)
        return caption;
    NSInteger idx = MAX(0, MIN((NSInteger)entries.count - 1, currentIndex));
    if (entries.count > 0) {
        id entryMedia = [entries[idx] valueForKey:@"mediaObject"];
        caption = SPKCaptionFromMediaObject(entryMedia);
    }
    return caption;
}

static BOOL SPKReelsTriggerRepost(SPKActionButtonContext *context) {
    SEL selector = @selector(didTapRepostButton);
    if (![context.view respondsToSelector:selector])
        return NO;
    ((void (*)(id, SEL))objc_msgSend)(context.view, selector);
    return YES;
}

// MARK: - Menu

static SPKActionButtonContext *SPKReelsActionContext(UIView *verticalUFIView) {
    SPKActionButtonContext *context = [[SPKActionButtonContext alloc] init];
    context.source = SPKActionButtonSourceReels;
    context.view = verticalUFIView;
    context.settingsTitle = SPKActionButtonTopicTitleForSource(SPKActionButtonSourceReels);
    context.supportedActions = SPKActionButtonSupportedActionsForSource(SPKActionButtonSourceReels);
    context.mediaResolver = ^id(SPKActionButtonContext *resolvedContext) {
        return SPKReelsMediaProvider(resolvedContext.view);
    };
    context.bulkMediaResolver = ^id(SPKActionButtonContext *resolvedContext) {
        return SPKReelsBulkMediaProvider(resolvedContext.view);
    };
    context.currentIndexResolver = ^NSInteger(SPKActionButtonContext *resolvedContext) {
        return SPKReelsCurrentIndexForContext(resolvedContext.view);
    };
    context.captionResolver = ^NSString *(SPKActionButtonContext *resolvedContext, id media, NSArray *entries, NSInteger currentIndex) {
        return SPKReelsCaptionForContext(resolvedContext, media, entries, currentIndex);
    };
    context.repostHandler = ^BOOL(SPKActionButtonContext *resolvedContext) {
        return SPKReelsTriggerRepost(resolvedContext);
    };
    return context;
}

// MARK: - Placement

// Placed by hand: automatic placement would push the reel up.
static CGRect SPKReelsActionButtonFrame(UIView *host, UIView *verticalUFIView) {
    CGRect ufiFrame = [host convertRect:verticalUFIView.bounds fromView:verticalUFIView];
    if (CGRectIsEmpty(ufiFrame) && CGRectIsEmpty(verticalUFIView.bounds))
        return CGRectZero;

    CGFloat bottom = CGRectGetMinY(ufiFrame) + kSPKReelsActionButtonBottomOffset;
    return CGRectMake(CGRectGetMidX(ufiFrame) - kSPKReelsActionButtonSize / 2.0,
                      bottom - kSPKReelsActionButtonSize,
                      kSPKReelsActionButtonSize,
                      kSPKReelsActionButtonSize);
}

static void SPKApplyReelsActionButtonFrame(UIButton *button, UIView *host, UIView *verticalUFIView) {
    if (!button || !host || !verticalUFIView)
        return;

    CGRect frame = SPKReelsActionButtonFrame(host, verticalUFIView);
    if (CGRectIsEmpty(frame))
        return;
    if (!CGRectEqualToRect(button.frame, frame))
        button.frame = frame;
}

static UIButton *SPKReelsHostedActionButton(UIView *verticalUFIView);

// Beside Instagram's buttons, outside of what it measures to place the video.
static UIView *SPKReelsActionButtonHost(UIView *verticalUFIView) {
    UIView *node = verticalUFIView.superview;
    for (NSInteger depth = 0; node && depth < 4; depth++) {
        if ([NSStringFromClass(node.class) containsString:@"MetalLayerView"] && node.superview)
            return node.superview;
        node = node.superview;
    }
    return verticalUFIView.superview ?: verticalUFIView;
}

// The button follows Instagram's buttons, during animations too.
static void SPKReelsRepositionActionButton(UIView *verticalUFIView) {
    UIView *host = SPKReelsActionButtonHost(verticalUFIView);
    if (!host)
        return;

    UIButton *button = SPKReelsHostedActionButton(verticalUFIView);
    if (!button)
        return;

    SPKApplyReelsActionButtonFrame(button, host, verticalUFIView);
}

static BOOL SPKReelsActionButtonLayoutIsCurrent(UIButton *button) {
    return [button isKindOfClass:[UIButton class]] && !button.hidden && button.superview != nil;
}

// MARK: - Fading

static UIButton *SPKReelsHostedActionButton(UIView *verticalUFIView) {
    for (UIView *subview in SPKReelsActionButtonHost(verticalUFIView).subviews) {
        if (subview.tag == kSPKReelsActionButtonTag && [subview isKindOfClass:[UIButton class]])
            return (UIButton *)subview;
    }
    return nil;
}

// Fades together with Instagram's buttons.
static void SPKReelsSyncActionButtonVisibility(UIView *verticalUFIView) {
    UIButton *button = SPKReelsHostedActionButton(verticalUFIView);
    if (!button)
        return;
    if ([button isKindOfClass:[SPKActionMenuButton class]] && ((SPKActionMenuButton *)button).spk_alphaSource != verticalUFIView)
        ((SPKActionMenuButton *)button).spk_alphaSource = verticalUFIView;
    CGFloat alpha = verticalUFIView.hidden ? 0.0 : verticalUFIView.alpha;
    if (ABS(button.alpha - alpha) > 0.001)
        button.alpha = alpha;
}

// MARK: - Brightness

// Lets Instagram's buttons stay bright over an HDR video.
static void SPKEnableReelsUFIEDR(UIView *verticalUFIView) {
    CALayer *layer = verticalUFIView.layer;
    SEL getter = NSSelectorFromString(@"wantsExtendedDynamicRangeContent");
    SEL setter = NSSelectorFromString(@"setWantsExtendedDynamicRangeContent:");
    if (![layer respondsToSelector:getter] || ![layer respondsToSelector:setter])
        return;
    if (((BOOL (*)(id, SEL))objc_msgSend)(layer, getter))
        return;
    ((void (*)(id, SEL, BOOL))objc_msgSend)(layer, setter, YES);
}

// MARK: - Installation

void SPKInstallReelsActionButton(UIView *verticalUFIView) {
    if (!verticalUFIView)
        return;

    // Beside Instagram's buttons, not inside: it would turn black while pressed.
    UIView *host = SPKReelsActionButtonHost(verticalUFIView);
    // The right place can change once Instagram has built its views, so the button leaves the
    // previous one.
    for (UIView *previousHost in @[ verticalUFIView, verticalUFIView.superview ?: verticalUFIView ]) {
        if (previousHost == host)
            continue;
        UIView *stale = [previousHost viewWithTag:kSPKReelsActionButtonTag];
        if (stale)
            [stale removeFromSuperview];
    }

    UIButton *button = SPKReelsHostedActionButton(verticalUFIView);
    if (![SPKUtils getBoolPref:@"reels_action_btn"]) {
        [button removeFromSuperview];
        return;
    }

    SPKEnableReelsUFIEDR(verticalUFIView);
    SPKReelsSyncActionButtonVisibility(verticalUFIView);
    // Instagram adds views over it, so it goes back on top.
    if (button && host.subviews.lastObject != button)
        [host bringSubviewToFront:button];

    // The brightness and the place can change without another reel.
    if (button) {
        SPKApplyReelsNativeUFIColor(button, SPKReelsNativeUFIColor(verticalUFIView));
        SPKMirrorReelsUFIShadow(button, verticalUFIView);
        SPKApplyReelsActionButtonFrame(button, host, verticalUFIView);
    }

    // Another reel, or another page?
    id currentMedia = SPKReelsMediaProvider(verticalUFIView);
    NSInteger currentCarouselIdx = SPKReelsCurrentIndexForContext(verticalUFIView);
    id lastMedia = button ? objc_getAssociatedObject(button, kSPKReelsActionButtonMediaKey) : nil;
    NSNumber *lastCarouselIdx = button ? objc_getAssociatedObject(button, kSPKReelsActionButtonCarouselIndexKey) : nil;

    BOOL mediaChanged = (lastMedia != currentMedia) ||
                        (lastCarouselIdx && lastCarouselIdx.integerValue != currentCarouselIdx);

    if (SPKReelsActionButtonLayoutIsCurrent(button) && !mediaChanged) {
        return;
    }

    button = button ?: SPKActionButtonWithTag(host, kSPKReelsActionButtonTag);
    SPKReelsSyncActionButtonVisibility(verticalUFIView);
    SPKConfigureActionButton(button, SPKReelsActionContext(verticalUFIView));

    // Remembers both.
    objc_setAssociatedObject(button, kSPKReelsActionButtonMediaKey, currentMedia, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(button, kSPKReelsActionButtonCarouselIndexKey, @(currentCarouselIdx), OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    if (button.hidden)
        return;

    button.translatesAutoresizingMaskIntoConstraints = YES;
    button.autoresizingMask = UIViewAutoresizingNone;
    SPKApplyReelsActionButtonFrame(button, host, verticalUFIView);

    [host bringSubviewToFront:button];
    SPKApplyButtonStyle(button, SPKActionButtonSourceReels);
    SPKApplyReelsNativeUFIColor(button, SPKReelsNativeUFIColor(verticalUFIView));
    SPKMirrorReelsUFIShadow(button, verticalUFIView);
}

%group SPKReelsActionButtonHooks

%hook IGSundialViewerVerticalUFI
- (void)layoutSubviews {
    %orig;
    SPKInstallReelsActionButton((UIView *)self);
}

- (void)setFrame:(CGRect)frame {
    %orig;
    SPKReelsRepositionActionButton((UIView *)self);
}

- (void)setCenter:(CGPoint)center {
    %orig;
    SPKReelsRepositionActionButton((UIView *)self);
}

- (void)setAlpha:(CGFloat)alpha {
    %orig;
    SPKReelsSyncActionButtonVisibility((UIView *)self);
}

- (void)setHidden:(BOOL)hidden {
    %orig;
    SPKReelsSyncActionButtonVisibility((UIView *)self);
}

- (void)didMoveToSuperview {
    %orig;
    SPKReelsSyncActionButtonVisibility((UIView *)self);
}
%end

%end

extern "C" void SPKInstallReelsActionButtonHooksIfEnabled(void) {
    if (![SPKUtils getBoolPref:@"reels_action_btn"])
        return;

    // This class can be ready later, so the installation is tried again.
    Class ufiClass = SPKReelsVerticalUFIClass();
    if (!ufiClass)
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKReelsActionButtonHooks, IGSundialViewerVerticalUFI = ufiClass);
    });
}
