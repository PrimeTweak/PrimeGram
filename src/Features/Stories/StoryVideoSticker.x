#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import "../../InstagramHeaders.h"
#import "../../Utils.h"
#import "../../AssetUtils.h"
#import "../../Shared/Gallery/SPKGalleryPickerViewController.h"
#import "../../Shared/Gallery/SPKGalleryFile.h"
#import "../../Shared/UI/SPKChrome.h"

FOUNDATION_EXPORT void SPKInstallStoryVideoStickerHooksIfEnabled(void);

static NSString *const kSPKCategory = @"StoryVideoSticker";
static const NSInteger kSPKStickerGalleryButtonTag = 921341;


@interface IGStickerGalleryViewController (Sparkle)
- (void)spk_setupSparkleGalleryButton;
- (void)spk_didTapSparkleGallery;
@end

@interface IGStoryStickerTrayViewController (Sparkle)
- (void)spk_setupStickerTrayGalleryButton;
- (void)spk_didTapStickerTrayGallery;
@end

#pragma mark - Helpers

static IGStoryMediaCompositionEditingViewController *SPKFindStoryEditingViewController(UIViewController *startVC) {
    if (!startVC) startVC = topMostController();

    UIViewController *curr = startVC;
    while (curr) {
        if ([curr isKindOfClass:%c(IGStoryMediaCompositionEditingViewController)]) {
            return (IGStoryMediaCompositionEditingViewController *)curr;
        }
        if (curr.parentViewController && [curr.parentViewController isKindOfClass:%c(IGStoryMediaCompositionEditingViewController)]) {
            return (IGStoryMediaCompositionEditingViewController *)curr.parentViewController;
        }
        curr = curr.presentingViewController;
    }

    UIViewController *root = [UIApplication sharedApplication].keyWindow.rootViewController;
    NSMutableArray *queue = [NSMutableArray arrayWithObject:root];
    while (queue.count > 0) {
        UIViewController *vc = queue.firstObject;
        [queue removeObjectAtIndex:0];
        if (!vc) continue;
        if ([vc isKindOfClass:%c(IGStoryMediaCompositionEditingViewController)]) {
            return (IGStoryMediaCompositionEditingViewController *)vc;
        }
        // Looked for once: every screen gives the same answer.
        UIViewController *presented = vc.presentedViewController;
        if (presented.presentingViewController == vc) {
            [queue addObject:presented];
        }
        for (UIViewController *child in vc.childViewControllers) {
            [queue addObject:child];
        }
    }

    return nil;
}

/// An icon button of the bar, hidden from screenshots with the rest of the tweak.
static UIView *SPKMakeGalleryIconButtonCanvas(NSInteger tag, id target, SEL action) {
    SPKChromeCanvas *canvas = [SPKChromeCanvas new];
    canvas.tag = tag;
    canvas.translatesAutoresizingMaskIntoConstraints = NO;

    UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
    btn.translatesAutoresizingMaskIntoConstraints = NO;
    btn.tintColor = [UIColor whiteColor];
    [btn addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];

    UIImage *iconImg = [SPKAssetUtils instagramIconNamed:@"sparkle_gallery" pointSize:24.0 renderingMode:UIImageRenderingModeAlwaysTemplate];
    UIImageView *iconView = [[UIImageView alloc] initWithImage:iconImg];
    iconView.translatesAutoresizingMaskIntoConstraints = NO;
    iconView.tintColor = [UIColor whiteColor];
    iconView.contentMode = UIViewContentModeScaleAspectFit;
    iconView.userInteractionEnabled = NO;

    [btn addSubview:iconView];
    [NSLayoutConstraint activateConstraints:@[
        [btn.widthAnchor constraintEqualToConstant:28.0],
        [btn.heightAnchor constraintEqualToConstant:28.0],
        [iconView.centerXAnchor constraintEqualToAnchor:btn.centerXAnchor],
        [iconView.centerYAnchor constraintEqualToAnchor:btn.centerYAnchor],
        [iconView.widthAnchor constraintEqualToConstant:24.0],
        [iconView.heightAnchor constraintEqualToConstant:24.0],
    ]];

    [canvas.contentContainer addSubview:btn];
    [NSLayoutConstraint activateConstraints:@[
        [btn.leadingAnchor constraintEqualToAnchor:canvas.contentContainer.leadingAnchor],
        [btn.trailingAnchor constraintEqualToAnchor:canvas.contentContainer.trailingAnchor],
        [btn.topAnchor constraintEqualToAnchor:canvas.contentContainer.topAnchor],
        [btn.bottomAnchor constraintEqualToAnchor:canvas.contentContainer.bottomAnchor],
    ]];

    return canvas;
}

@interface UIView (SparkleVideoStickerCompat)
- (id)initWithModel:(id)model launcherSetProvider:(id)provider;
@end

static void SPKAddStickerFromGalleryFile(SPKGalleryFile *file, IGStoryMediaCompositionEditingViewController *editingVC) {
    if (!file || !file.filePath) {
        SPKLog(@"Stories", @"The Gallery file has no path");
        return;
    }

    if (!editingVC) {
        editingVC = SPKFindStoryEditingViewController(nil);
    }
    if (!editingVC) {
        SPKLog(@"Stories", @"No story editor on screen");
        return;
    }

    UIView *stickerView = nil;

    if (file.mediaType == SPKGalleryMediaTypeImage) {
        UIImage *image = [UIImage imageWithContentsOfFile:file.filePath];
        if (image) {
            Class stickerClass = %c(IGGalleryImageStickerView);
            if (stickerClass && [stickerClass instancesRespondToSelector:@selector(initWithImage:showStyleEducation:isCroppingEnabled:)]) {
                stickerView = [[stickerClass alloc] initWithImage:image showStyleEducation:NO isCroppingEnabled:YES];
            }
        }
    } else if (file.mediaType == SPKGalleryMediaTypeVideo) {
        NSURL *videoURL = [NSURL fileURLWithPath:file.filePath];
        AVURLAsset *avAsset = [AVURLAsset URLAssetWithURL:videoURL options:nil];
        Class clipClass = %c(IGVideoClip);
        Class modelClass = %c(IGGalleryVideoStickerModel);
        Class viewClass = %c(IGGalleryVideoStickerView);

        if (clipClass && modelClass && viewClass) {
            AVAssetTrack *videoTrack = [avAsset tracksWithMediaType:AVMediaTypeVideo].firstObject;
            CGSize naturalSize = CGSizeZero;
            if (videoTrack) {
                naturalSize = CGSizeApplyAffineTransform(videoTrack.naturalSize, videoTrack.preferredTransform);
                naturalSize = CGSizeMake(fabs(naturalSize.width), fabs(naturalSize.height));
            }

            IGVideoClip *clip;
            if ([clipClass instancesRespondToSelector:@selector(initWithAsset:position:sourceType:shouldBeSquare:)]) {
                clip = [[clipClass alloc] initWithAsset:avAsset position:0 sourceType:0 shouldBeSquare:NO];
            } else {
                clip = [[clipClass alloc] initWithAsset:avAsset position:0 sourceType:0];
            }

            CMTime duration = avAsset.duration;
            if (CMTIME_IS_VALID(duration) && duration.value > 0) {
                clip.endTime = duration;
                clip.compositionTimeRange = CMTimeRangeMake(kCMTimeZero, duration);
            }

            id model = [[modelClass alloc] initWithVideoClip:clip];
            if ([viewClass instancesRespondToSelector:@selector(initWithModel:)]) {
                stickerView = [[viewClass alloc] initWithModel:model];
            } else if ([viewClass instancesRespondToSelector:@selector(initWithModel:launcherSetProvider:)]) {
                stickerView = [[viewClass alloc] initWithModel:model launcherSetProvider:nil];
            }
            if (stickerView) {
                CGFloat targetWidth = 260.0;
                CGSize fitSize = CGSizeZero;
                if ([stickerView respondsToSelector:@selector(sizeThatFits:)]) {
                    fitSize = [stickerView sizeThatFits:CGSizeMake(targetWidth, CGFLOAT_MAX)];
                }
                if (fitSize.width <= 0 || fitSize.height <= 0) {
                    if (naturalSize.width > 0 && naturalSize.height > 0) {
                        CGFloat aspect = naturalSize.width / naturalSize.height;
                        fitSize = CGSizeMake(targetWidth, targetWidth / aspect);
                    } else {
                        fitSize = CGSizeMake(250.0, 350.0);
                    }
                }
                stickerView.bounds = CGRectMake(0, 0, fitSize.width, fitSize.height);
            }
        }
    }

    if (!stickerView) {
        SPKLog(@"Stories", @"Could not create the sticker (type %ld)", (long)file.mediaType);
        return;
    }

    // 1. Tells the editor directly
    if ([editingVC respondsToSelector:@selector(didAddSticker:)]) {
        [editingVC didAddSticker:stickerView];
    }

    // 2. Through its sticker manager
    if ([editingVC respondsToSelector:@selector(stickerController)]) {
        id stickerCtrl = [editingVC stickerController];
        if (stickerCtrl) {
            SEL selSingle = @selector(stickerTrayViewController:didSelectSticker:);
            if ([stickerCtrl respondsToSelector:selSingle]) {
                NSMethodSignature *sig = [stickerCtrl methodSignatureForSelector:selSingle];
                if (sig) {
                    NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
                    [inv setTarget:stickerCtrl];
                    [inv setSelector:selSingle];
                    id dummyTray = nil;
                    [inv setArgument:&dummyTray atIndex:2];
                    [inv setArgument:&stickerView atIndex:3];
                    [inv invoke];
                }
            }

            SEL selGroup = @selector(stickerTrayViewController:didSelectGalleryStickers:);
            if ([stickerCtrl respondsToSelector:selGroup]) {
                NSMethodSignature *sig = [stickerCtrl methodSignatureForSelector:selGroup];
                if (sig) {
                    NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
                    [inv setTarget:stickerCtrl];
                    [inv setSelector:selGroup];
                    id dummyTray = nil;
                    NSArray *stickersArr = @[ stickerView ];
                    [inv setArgument:&dummyTray atIndex:2];
                    [inv setArgument:&stickersArr atIndex:3];
                    [inv invoke];
                }
            }
        }
    }

    // 3. For a video only
    if (file.mediaType == SPKGalleryMediaTypeVideo) {
        SEL selVideo = @selector(stickerViewController:didSelectGalleryVideoSticker:);
        if ([editingVC respondsToSelector:selVideo]) {
            NSMethodSignature *sig = [editingVC methodSignatureForSelector:selVideo];
            if (sig) {
                NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
                [inv setTarget:editingVC];
                [inv setSelector:selVideo];
                id dummyTray = nil;
                [inv setArgument:&dummyTray atIndex:2];
                [inv setArgument:&stickerView atIndex:3];
                [inv invoke];
            }
        }
    }

    // The buttons of the editor come back right away
    if ([editingVC respondsToSelector:@selector(setEditingControlsOverlayViewHidden:animated:)]) {
        [editingVC setEditingControlsOverlayViewHidden:NO animated:YES];
    }
}

/// What both Gallery buttons do.
static void SPKHandleGalleryPickerSelection(NSArray<SPKGalleryFile *> *selectedFiles, UIViewController *presenter) {
    SPKGalleryFile *file = selectedFiles.firstObject;
    if (!file) return;

    IGStoryMediaCompositionEditingViewController *editingVC = SPKFindStoryEditingViewController(presenter);
    UIViewController *dismissTarget = editingVC ?: presenter;
    [dismissTarget dismissViewControllerAnimated:YES completion:^{
        SPKAddStickerFromGalleryFile(file, editingVC);
    }];
}

static void SPKPresentGalleryPickerFromHost(UIViewController *host) {
    BOOL allowVideo = [SPKUtils getBoolPref:@"stories_allow_video_sticker"];
    NSSet<NSNumber *> *allowedTypes = allowVideo ? [NSSet setWithObjects:@(SPKGalleryMediaTypeImage), @(SPKGalleryMediaTypeVideo), nil] : [NSSet setWithObject:@(SPKGalleryMediaTypeImage)];
    [SPKGalleryPickerViewController presentFromViewController:host
                                                       title:@"PrimeGram Gallery"
                                           allowedMediaTypes:allowedTypes
                                     allowsMultipleSelection:NO
                                                  completion:^(NSArray<SPKGalleryFile *> *selectedFiles) {
        SPKHandleGalleryPickerSelection(selectedFiles, host);
    }];
}

/// Pauses the story while the picker is open: it would keep playing behind it.
static void SPKQuietStoryCanvasWhilePickerIsUp(UIViewController *presenter) {
    IGStoryMediaCompositionEditingViewController *editingVC = SPKFindStoryEditingViewController(presenter);
    if (![editingVC respondsToSelector:@selector(pause)]) {
        return;
    }

    [editingVC pause];

    __block id token =
        [[NSNotificationCenter defaultCenter] addObserverForName:SPKGalleryPickerDidDismissNotification
                                                          object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:^(__unused NSNotification *note) {
                                                          if ([editingVC respondsToSelector:@selector(play)]) {
                                                              [editingVC play];
                                                          }
                                                          [[NSNotificationCenter defaultCenter] removeObserver:token];
                                                      }];
}

static void SPKPresentGalleryPicker(UIViewController *presenter) {
    SPKQuietStoryCanvasWhilePickerIsUp(presenter);
    SPKPresentGalleryPickerFromHost(presenter);
}

#pragma mark - IGStickerGalleryViewController (Photo Sticker Picker)

%hook IGStickerGalleryViewController

- (id)initWithUserSession:(id)session interfaceConfiguration:(id)configuration preferredMediaTypes:(NSArray *)types rangeStartDate:(id)startDate rangeEndDate:(id)endDate cameraDestination:(long long)destination {
    if ([SPKUtils getBoolPref:@"stories_allow_video_sticker"]) {
        if (types.count == 1 && [types.firstObject integerValue] == 1) {
            types = @[@1, @2];
        }
    }
    return %orig(session, configuration, types, startDate, endDate, destination);
}

- (void)viewDidLoad {
    %orig;
    if ([SPKUtils getBoolPref:@"stories_gallery_upload_sticker"]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self spk_setupSparkleGalleryButton];
        });
    }
}

%new
- (void)spk_setupSparkleGalleryButton {
    if ([self.view viewWithTag:kSPKStickerGalleryButtonTag]) return;

    UIView *iconButtonView = SPKMakeGalleryIconButtonCanvas(kSPKStickerGalleryButtonTag, self, @selector(spk_didTapSparkleGallery));
    [self.view addSubview:iconButtonView];
    [self.view bringSubviewToFront:iconButtonView];

    [NSLayoutConstraint activateConstraints:@[
        [iconButtonView.topAnchor constraintEqualToAnchor:self.view.topAnchor constant:14.0],
        [iconButtonView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16.0],
    ]];
}

%new
- (void)spk_didTapSparkleGallery {
    SPKPresentGalleryPicker(self);
}

%end



#pragma mark - Media Type Overrides

%hook IGGalleryDataSource

- (void)setPreferredMediaTypes:(NSArray *)types {
    if ([SPKUtils getBoolPref:@"stories_allow_video_sticker"]) {
        if (types.count == 1 && [types.firstObject integerValue] == 1) {
            types = @[@1, @2];
        }
    }
    %orig(types);
}

%end

%hook IGGalleryAssetProvider

- (void)setPreferredMediaTypes:(NSArray *)types {
    if ([SPKUtils getBoolPref:@"stories_allow_video_sticker"]) {
        if (types.count == 1 && [types.firstObject integerValue] == 1) {
            types = @[@1, @2];
        }
    }
    %orig(types);
}

%end

#pragma mark - Installer

void SPKInstallStoryVideoStickerHooksIfEnabled(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
    });
}
