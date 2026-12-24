#import <objc/runtime.h>

#import "../../InstagramHeaders.h"
#import "../../Shared/ActionButton/ActionButtonCore.h"
#import "../../Shared/ActionButton/ActionButtonLookupUtils.h"
#import "../../Shared/ActionButton/SPKActionButtonConfiguration.h"
#import "../../Features/Instants/InstantsResolver.h"
#import "../../Utils.h"

// Adds the action button to a photo or a video opened from a chat, in place of Instagram's Save
// button.

static NSInteger const kSPKAggregatedActionButtonTag = 921345;
static const void *kSPKAggActionButtonMediaKey = &kSPKAggActionButtonMediaKey;

static NSString *const kSPKAggregatedTitleViewClass =
    @"_TtC44IGDirectAggregatedMediaViewerComponentsSwift52IGDirectAggregatedMediaViewerViewControllerTitleView";

// Stands for the title bar, whose real name is given at launch.
@interface SPKAggregatedTitleView : UIView
@end

static BOOL SPKAggregatedActionButtonEnabled(void) {
    return [SPKUtils getBoolPref:@"msgs_action_btn"] && [SPKUtils getBoolPref:@"msgs_action_btn_chat_media"];
}

// Also gives access to every quality of a video.
@interface SPKAggregatedResolvedSnap : SPKInstantsResolvedSnap
@property (nonatomic, strong) id spkDashVideo;
- (id)sparkleDashMedia;
@end

@implementation SPKAggregatedResolvedSnap
- (id)sparkleDashMedia {
    return self.spkDashVideo;
}
@end

static const void *kSPKAggConfigObserverAssocKey = &kSPKAggConfigObserverAssocKey;

#pragma mark - Media resolution

// Describes the photo or the video on screen for the action button. A shared post is given as
// it is.
static id SPKAggregatedResolvedMediaFromController(UIViewController *controller) {
    if (!controller)
        return nil;

    id media = [SPKUtils getIvarForObj:controller name:"_mediaDisplayedInUI"];
    if (!media)
        media = SPKObjectForSelector(controller, @"mediaDisplayedInUI");
    if (!media)
        return nil;

    id content = SPKObjectForSelector(media, @"content");
    if (!content)
        content = [SPKUtils getIvarForObj:media name:"_content"];
    if (!content) {
        return nil;
    }

    id photo = [SPKUtils getIvarForObj:content name:"_photo_photo"];
    id video = [SPKUtils getIvarForObj:content name:"_video_video"];
    id reshareMedia = [SPKUtils getIvarForObj:content name:"_reshareMedia_media"];

    NSString *mediaPK = SPKStringFromValue(SPKObjectForSelector(media, @"mediaId"));
    NSDate *timestamp = SPKObjectForSelector(media, @"timestamp");

    if (video) {
        NSURL *videoURL = [SPKUtils getVideoUrl:video];
        if (videoURL) {
            id overlayPhoto = [SPKUtils getIvarForObj:content name:"_video_overlayPhoto"];
            SPKAggregatedResolvedSnap *snap = [[SPKAggregatedResolvedSnap alloc] init];
            snap.sparkleIsVideo = YES;
            snap.sparkleVideoURL = videoURL;
            snap.sparklePhotoURL = overlayPhoto ? [SPKUtils getPhotoUrl:overlayPhoto] : nil;
            snap.sparkleMediaURL = videoURL;
            snap.sourceMediaPK = mediaPK;
            snap.importPostedDate = [timestamp isKindOfClass:[NSDate class]] ? timestamp : nil;
            snap.backingMedia = media;
            snap.spkDashVideo = video; // every quality of the video
            return snap;
        }
    }

    if (photo) {
        NSURL *photoURL = [SPKUtils getPhotoUrl:photo];
        if (photoURL) {
            SPKInstantsResolvedSnap *snap = [[SPKInstantsResolvedSnap alloc] init];
            snap.sparkleIsVideo = NO;
            snap.sparklePhotoURL = photoURL;
            snap.sparkleMediaURL = photoURL;
            snap.sourceMediaPK = mediaPK;
            snap.importPostedDate = [timestamp isKindOfClass:[NSDate class]] ? timestamp : nil;
            snap.backingMedia = media;
            return snap;
        }
    }

    if (reshareMedia)
        return reshareMedia;

    return nil;
}

static SPKActionButtonContext *SPKAggregatedActionContext(UIViewController *controller) {
    SPKActionButtonContext *context = [[SPKActionButtonContext alloc] init];
    context.source = SPKActionButtonSourceDirect;
    context.controller = controller;
    context.settingsTitle = SPKActionButtonTopicTitleForSource(SPKActionButtonSourceDirect);
    context.supportedActions = SPKActionButtonSupportedActionsForSource(SPKActionButtonSourceDirect);
    context.mediaResolver = ^id(SPKActionButtonContext *resolved) {
        return SPKAggregatedResolvedMediaFromController(resolved.controller);
    };
    context.bulkMediaResolver = ^id(SPKActionButtonContext *resolved) {
        return SPKAggregatedResolvedMediaFromController(resolved.controller);
    };
    context.currentIndexResolver = ^NSInteger(__unused SPKActionButtonContext *resolved) {
        return 0;
    };
    return context;
}

#pragma mark - Placement

// Instagram's button is small, so the touch area is larger around the same center.
static CGFloat const kSPKAggregatedButtonHitSize = 44.0;

static CGRect SPKAggregatedButtonFrame(UIView *nativeSave) {
    CGRect base = nativeSave.frame;
    CGFloat w = MAX(kSPKAggregatedButtonHitSize, base.size.width);
    CGFloat h = MAX(kSPKAggregatedButtonHitSize, base.size.height);
    return CGRectMake(CGRectGetMidX(base) - w / 2.0, CGRectGetMidY(base) - h / 2.0, w, h);
}

// Compares places only. While its menu opens, iOS hides the button for a moment, which is
// normal.
static BOOL SPKAggregatedFrameMatches(UIButton *button, CGRect frame) {
    if (![button isKindOfClass:[UIButton class]] || !button.superview)
        return NO;
    return ABS(CGRectGetMinX(button.frame) - CGRectGetMinX(frame)) < 0.5 &&
           ABS(CGRectGetMinY(button.frame) - CGRectGetMinY(frame)) < 0.5 &&
           ABS(CGRectGetWidth(button.frame) - CGRectGetWidth(frame)) < 0.5 &&
           ABS(CGRectGetHeight(button.frame) - CGRectGetHeight(frame)) < 0.5;
}

// No shadow, and an icon that follows the light or dark mode.
static void SPKStyleAggregatedButton(UIButton *button) {
    if (![button isKindOfClass:[SPKChromeButton class]])
        return;
    SPKChromeButton *chrome = (SPKChromeButton *)button;
    chrome.bubbleColor = UIColor.clearColor;
    chrome.iconTint = UIColor.labelColor;
    chrome.iconView.layer.shadowColor = UIColor.clearColor.CGColor;
    chrome.iconView.layer.shadowOpacity = 0.0;
    chrome.iconView.layer.shadowRadius = 0.0;
    chrome.iconView.layer.shadowOffset = CGSizeZero;
    chrome.iconView.layer.masksToBounds = NO;
}

// A change of settings paints the icon white again, so its color is set once more, after that
// change.
static void SPKAggregatedRegisterRestyleObserver(UIButton *button) {
    if (objc_getAssociatedObject(button, kSPKAggConfigObserverAssocKey))
        return;
    __weak UIButton *weakButton = button;
    id token = [[NSNotificationCenter defaultCenter] addObserverForName:SPKActionButtonConfigurationDidChangeNotification
                                                                object:nil
                                                                 queue:nil
                                                            usingBlock:^(__unused NSNotification *note) {
        dispatch_async(dispatch_get_main_queue(), ^{
            dispatch_async(dispatch_get_main_queue(), ^{
                UIButton *strong = weakButton;
                if (strong)
                    SPKStyleAggregatedButton(strong);
            });
        });
    }];
    objc_setAssociatedObject(button, kSPKAggConfigObserverAssocKey, token, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// Puts the button in the place of Save, at every layout of the title bar.
static void SPKInstallAggregatedActionButton(UIView *titleView) {
    if (![titleView isKindOfClass:[UIView class]])
        return;

    id saveButtonObj = [SPKUtils getIvarForObj:titleView name:"saveButton"];
    UIView *nativeSave = [saveButtonObj isKindOfClass:[UIView class]] ? (UIView *)saveButtonObj : nil;
    UIButton *existing = (UIButton *)[titleView viewWithTag:kSPKAggregatedActionButtonTag];

    id delegate = SPKObjectForSelector(titleView, @"delegate");
    UIViewController *controller = [delegate isKindOfClass:[UIViewController class]] ? (UIViewController *)delegate : nil;

    if (!SPKAggregatedActionButtonEnabled() || !controller || !nativeSave) {
        [existing removeFromSuperview];
        nativeSave.hidden = NO;
        return;
    }

    // Waits for the first photo or video, or the menu would miss its main actions.
    id currentMedia = [SPKUtils getIvarForObj:controller name:"_mediaDisplayedInUI"];
    if (!currentMedia && existing == nil)
        return;

    id lastMedia = existing ? objc_getAssociatedObject(existing, kSPKAggActionButtonMediaKey) : nil;

    // Already in place for this photo: nothing is touched. Any change while the menu opens or
    // closes would break its animation.
    if (existing && existing.menu != nil && existing.superview == titleView &&
        SPKAggregatedFrameMatches(existing, SPKAggregatedButtonFrame(nativeSave)) && lastMedia == currentMedia) {
        return;
    }

    UIButton *button = existing;
    if (button == nil) {
        button = SPKActionButtonWithTag(titleView, kSPKAggregatedActionButtonTag);
        button.translatesAutoresizingMaskIntoConstraints = YES;
        SPKAggregatedRegisterRestyleObserver(button);
    }

    // A new menu for each photo or video. The color comes last, since the menu resets it.
    if (lastMedia != currentMedia) {
        SPKConfigureActionButton(button, SPKAggregatedActionContext(controller));
        SPKStyleAggregatedButton(button);
        objc_setAssociatedObject(button, kSPKAggActionButtonMediaKey, currentMedia, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    nativeSave.hidden = YES;
    button.frame = SPKAggregatedButtonFrame(nativeSave);
    [titleView bringSubviewToFront:button];
}

// Makes Instagram show its Save button, whose place is then used.
static void SPKAggregatedForceSavable(UIViewController *controller) {
    if (!controller)
        return;
    @try {
        [controller setValue:@YES forKey:@"allowSavingMedia"];
    } @catch (__unused NSException *exception) {
    }
}

%group SPKAggregatedMediaActionButtonHooks

%hook IGDirectAggregatedMediaViewerViewController

- (void)viewDidLoad {
    if (SPKAggregatedActionButtonEnabled())
        SPKAggregatedForceSavable((UIViewController *)self);
    %orig;
}

- (void)viewWillAppear:(BOOL)animated {
    if (SPKAggregatedActionButtonEnabled())
        SPKAggregatedForceSavable((UIViewController *)self);
    %orig;
}

// After a swipe, the title bar is laid out again for the new photo.
- (void)scrollViewDidEndDecelerating:(id)scrollView {
    %orig;
    if (!SPKAggregatedActionButtonEnabled())
        return;
    id titleView = [SPKUtils getIvarForObj:self name:"_titleView"];
    if ([titleView isKindOfClass:[UIView class]])
        [(UIView *)titleView setNeedsLayout];
}

%end

%hook SPKAggregatedTitleView
- (void)layoutSubviews {
    %orig;
    if (SPKAggregatedActionButtonEnabled()) {
        SPKInstallAggregatedActionButton((UIView *)self);
    } else {
        [[(UIView *)self viewWithTag:kSPKAggregatedActionButtonTag] removeFromSuperview];
    }
}
%end

%end

extern "C" void SPKInstallAggregatedMediaActionButtonHooksIfEnabled(void) {
    if (![SPKUtils getBoolPref:@"msgs_action_btn_chat_media"])
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKAggregatedMediaActionButtonHooks,
              SPKAggregatedTitleView = objc_getClass(kSPKAggregatedTitleViewClass.UTF8String));
    });
}
