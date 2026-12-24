#import "../UI/SPKDialog.h"
#import <AVFoundation/AVFoundation.h>
#import <Photos/Photos.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#include <UIKit/UIKit.h>

#import "../../AssetUtils.h"
#import "../../Networking/SPKInstagramAPI.h"
#import "../../Utils.h"
#import "../ActionButton/ActionButtonCore.h"
#import "../ActionButton/SPKActionDescriptor.h"
#import "../ActionButton/SPKBulkMediaSelectionViewController.h"
#import "../Audio/SPKAudioDownloadCoordinator.h"
#import "../Audio/SPKAudioItem.h"
#import "../Downloads/SPKDownloadHelpers.h"
#import "../Gallery/SPKGalleryCoreDataStack.h"
#import "../Gallery/SPKGalleryFile.h"
#import "../Gallery/SPKGalleryManager.h"
#import "../Gallery/SPKGalleryOriginController.h"
#import "../Gallery/SPKGallerySaveMetadata.h"
#import "../Gallery/SPKGalleryViewController.h"
#import "../MediaDownload/SPKMediaQualityManager.h"
#import "../MediaTrim/SPKTrimConfiguration.h"
#import "../MediaTrim/SPKTrimEditorViewController.h"
#import "../MediaTrim/SPKTrimEntry.h"
#import "../MediaTrim/SPKTrimResult.h"
#import "../MediaTrim/SPKTrimSaveCoordinator.h"
#import "../PhotoEdit/SPKPhotoEditEntry.h"
#import "../PhotoEdit/SPKPhotoEditorViewController.h"
#import "../UI/SPKMediaChrome.h"
#import "../UI/SPKNotificationCenter.h"
#import "SPKFullScreenImageViewController.h"
#import "SPKFullScreenMediaPlayer.h"
#import "SPKFullScreenVideoViewController.h"
#import "SPKMediaCacheManager.h"
#import "SPKMediaItem.h"
#import "SPKMediaPreviewInfoOverlay.h"

static CGFloat const kDismissAxisLockSlop = 20.0;
static CGFloat const kDismissDistanceRatio = 50.0 / 667.0;
static CGFloat const kDismissMaximumDuration = 0.45;
static CGFloat const kDismissReturnVelocityAnimationRatio = 0.00007;
static CGFloat const kDismissMinimumVelocity = 1.0;
static CGFloat const kDismissMinimumDuration = 0.12;
static CGFloat const kDismissFinalBackdropAlpha = 0.1;
static NSTimeInterval const kPresentationFadeDuration = 0.22;
static NSTimeInterval const kDismissFadeDuration = 0.18;

// "8 Jul 2026"
static NSString *SPKPreviewMediumDateString(NSDate *date) {
    if (!date)
        return nil;
    static NSDateFormatter *fmt;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        fmt = [[NSDateFormatter alloc] init];
        fmt.dateStyle = NSDateFormatterMediumStyle;
        fmt.timeStyle = NSDateFormatterNoStyle;
    });
    return [fmt stringFromDate:date];
}
static UIImage *SPKGalleryPreviewMenuIcon(NSString *resourceName) {
    // Shown smaller by iOS itself, or it would be empty on iOS 16.
    return [SPKAssetUtils menuIconNamed:(resourceName.length > 0 ? resourceName : @"more")];
}

static SPKActionButtonSource SPKActionButtonSourceForPlaybackSource(
    SPKFullScreenPlaybackSource playbackSource) {
    switch (playbackSource) {
    case SPKFullScreenPlaybackSourceFeed:
        return SPKActionButtonSourceFeed;
    case SPKFullScreenPlaybackSourceReels:
        return SPKActionButtonSourceReels;
    case SPKFullScreenPlaybackSourceStories:
        return SPKActionButtonSourceStories;
    case SPKFullScreenPlaybackSourceDirect:
        return SPKActionButtonSourceDirect;
    case SPKFullScreenPlaybackSourceProfile:
        return SPKActionButtonSourceProfile;
    case SPKFullScreenPlaybackSourceInstants:
        return SPKActionButtonSourceInstants;
    case SPKFullScreenPlaybackSourceUnknown:
    default:
        return SPKActionButtonSourceFeed;
    }
}

static SPKDownloadSourceSurface SPKDownloadSurfaceForPlaybackSource(
    SPKFullScreenPlaybackSource playbackSource) {
    return [SPKDownloadHelpers
        sourceSurfaceForActionButtonSource:SPKActionButtonSourceForPlaybackSource(
                                               playbackSource)];
}

static SPKGallerySource SPKGallerySourceForPlaybackSource(
    SPKFullScreenPlaybackSource playbackSource) {
    switch (playbackSource) {
    case SPKFullScreenPlaybackSourceFeed:
        return SPKGallerySourceFeed;
    case SPKFullScreenPlaybackSourceReels:
        return SPKGallerySourceReels;
    case SPKFullScreenPlaybackSourceStories:
        return SPKGallerySourceStories;
    case SPKFullScreenPlaybackSourceDirect:
        return SPKGallerySourceDMs;
    case SPKFullScreenPlaybackSourceProfile:
        return SPKGallerySourceProfile;
    case SPKFullScreenPlaybackSourceInstants:
        return SPKGallerySourceInstants;
    case SPKFullScreenPlaybackSourceUnknown:
    default:
        return SPKGallerySourceOther;
    }
}

static NSString *SPKCopiedDownloadURLTitleForPlaybackSource(
    SPKFullScreenPlaybackSource playbackSource, BOOL plural) {
    NSString *noun = nil;
    switch (playbackSource) {
    case SPKFullScreenPlaybackSourceStories:
        noun = @"Story";
        break;
    case SPKFullScreenPlaybackSourceReels:
        noun = @"Reel";
        break;
    case SPKFullScreenPlaybackSourceFeed:
        noun = @"Post";
        break;
    case SPKFullScreenPlaybackSourceProfile:
    case SPKFullScreenPlaybackSourceDirect:
    case SPKFullScreenPlaybackSourceInstants:
    case SPKFullScreenPlaybackSourceUnknown:
    default:
        noun = nil;
        break;
    }

    NSString *urlWord = plural ? @"URLs" : @"URL";
    return noun.length > 0
               ? [NSString
                     stringWithFormat:@"%@ download %@ copied", noun, urlWord]
               : [NSString stringWithFormat:@"Download %@ copied", urlWord];
}

static UIViewController *
SPKPreviewPresenterForContext(SPKFullScreenPlaybackSource playbackSource,
                              UIViewController *sourceController) {
    if ((playbackSource == SPKFullScreenPlaybackSourceStories ||
         playbackSource == SPKFullScreenPlaybackSourceDirect) &&
        sourceController.view.window) {
        return sourceController;
    }

    return topMostController();
}

static CGPoint SPKCenterForBounds(CGRect bounds) {
    return CGPointMake(CGRectGetMidX(bounds), CGRectGetMidY(bounds));
}

@interface SPKFullScreenMediaPlayer () <
    UIPageViewControllerDataSource, UIPageViewControllerDelegate,
    UIGestureRecognizerDelegate, UIViewControllerTransitioningDelegate,
    UIViewControllerAnimatedTransitioning,
    UIViewControllerInteractiveTransitioning, SPKFullScreenContentDelegate>

// The items, except from the Gallery.
@property (nonatomic, strong) NSArray<SPKMediaItem *> *items;
// The files of the Gallery. Their items are created when needed, since there can be thousands.
@property (nonatomic, strong, nullable) NSArray<SPKGalleryFile *> *galleryFiles;
// The items created so far.
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, SPKMediaItem *> *lazyItems;
@property (nonatomic, assign) NSInteger currentIndex;
@property (nonatomic, strong)
    NSMutableDictionary<NSNumber *, UIViewController *> *controllerCache;

@property (nonatomic, strong) UIPageViewController *pageViewController;

@property (nonatomic, strong) UIBarButtonItem *topFavoriteItem;

@property (nonatomic, strong) UIBarButtonItem *savePhotosItem;
// Replaces "Save to Photos" for a sound.
@property (nonatomic, strong) UIBarButtonItem *saveFilesItem;
@property (nonatomic, strong) UIBarButtonItem *saveGalleryItem;
@property (nonatomic, strong) UIBarButtonItem *deleteGalleryItem;
@property (nonatomic, strong) UIBarButtonItem *shareItem;
@property (nonatomic, strong) UIBarButtonItem *clipboardItem;
@property (nonatomic, strong) UIBarButtonItem *downloadURLItem;
@property (nonatomic, strong) UIBarButtonItem *bulkActionsItem;
@property (nonatomic, strong) UIBarButtonItem *galleryOriginItem;
@property (nonatomic, strong) UIBarButtonItem *trimItem;
@property (nonatomic, strong) UIBarButtonItem *editItem;

- (void)syncItemFileURLToGalleryFile:(SPKMediaItem *)item;
@property (nonatomic, assign) BOOL bulkActionsItemVisible;
@property (nonatomic, assign) BOOL galleryOriginItemVisible;

@property (nonatomic, assign) BOOL isToolbarVisible;
@property (nonatomic, assign) BOOL isSingleItemMode;
// A file only: no button, no details.
@property (nonatomic, assign) BOOL previewOnly;

@property (nonatomic, assign) BOOL dismissPanDecided;
@property (nonatomic, assign) BOOL dismissPanIsVertical;
@property (nonatomic, weak) UIScrollView *pageScrollView;
@property (nonatomic, assign) BOOL interactiveDismissalInProgress;
@property (nonatomic, assign) CGPoint interactiveDismissAnchorPoint;
@property (nonatomic, strong, nullable) id<UIViewControllerContextTransitioning>
    interactiveDismissTransitionContext;
@property (nonatomic, assign) BOOL presentingTransition;

- (void)presentBulkSelectionForItems:(NSArray<SPKDownloadItemRequest *> *)bulkItems
                         identifiers:(NSArray<NSString *> *)identifiers
                       sourceSurface:(SPKDownloadSourceSurface)surface;

@property (nonatomic, assign) SPKFullScreenPlaybackSource playbackSource;
@property (nonatomic, copy, nullable)
    SPKMediaPreviewPlaybackBlock pausePlaybackBlock;
@property (nonatomic, copy, nullable)
    SPKMediaPreviewPlaybackBlock resumePlaybackBlock;
@property (nonatomic, assign) BOOL explicitPlaybackPauseActive;
/// YES when it was paused for another screen.
@property (nonatomic, assign) BOOL pausedForNavigationAway;

/// The black background, which fades while closing.
@property (nonatomic, strong) UIView *presentationBackdropView;

/// The height of the bars, on an iPhone with a Home button.
@property (nonatomic, assign) UIEdgeInsets mediaContentBarInsets;

/// YES while the video plays in a small window.
@property (nonatomic, assign) BOOL pictureInPictureHandoffActive;
/// Keeps the viewer ready meanwhile.
@property (nonatomic, strong, nullable) SPKFullScreenMediaPlayer *pictureInPictureSelfRetain;
@property (nonatomic, strong, nullable) UIViewController *pictureInPicturePresentation;

/// The space of the bars now, 0 when they are hidden.
@property (nonatomic, assign) UIEdgeInsets currentContentInsets;

/// YES while the bars move.
@property (nonatomic, assign) BOOL chromeToggleInProgress;

/// The author and the date, over a photo.
@property (nonatomic, strong, nullable) SPKMediaPreviewInfoOverlay *infoOverlay;
/// Its place, which stays the same when the bars hide.
@property (nonatomic, strong, nullable) NSLayoutConstraint *infoOverlayBottomConstraint;
/// YES while text is selected: iOS shows its own button there.
@property (nonatomic, assign) BOOL liveTextHighlightActive;
/// Where the bottom bar starts.
@property (nonatomic, assign) CGFloat chromeBottomLimit;
@property (nonatomic, assign) BOOL hasChromeBottomLimit;

@end

@implementation SPKFullScreenMediaPlayer

#pragma mark - Convenience Factories

+ (void)showFileURL:(NSURL *)fileURL {
    [self showFileURL:fileURL fromGallery:NO];
}

+ (void)showFileURL:(NSURL *)fileURL fromGallery:(BOOL)fromGallery {
    SPKMediaItem *item = [SPKMediaItem itemWithFileURL:fileURL];
    item.isFromGallery = fromGallery;

    SPKFullScreenMediaPlayer *player = [[SPKFullScreenMediaPlayer alloc] init];
    player.isFromGallery = fromGallery;

    UIViewController *presenter = topMostController();
    [player playItems:@[ item ] startingAtIndex:0 fromViewController:presenter];
}

+ (void)showLocalFilePreview:(NSURL *)fileURL mediaType:(SPKMediaItemType)mediaType {
    // The file is on the phone, so nothing is downloaded.
    SPKMediaItem *item = [SPKMediaItem itemWithFileURL:fileURL];
    // The given type comes first.
    item.mediaType = mediaType;
    item.resolvedFileURL = fileURL;
    item.isFromGallery = NO;

    SPKFullScreenMediaPlayer *player = [[SPKFullScreenMediaPlayer alloc] init];
    player.isFromGallery = NO;
    player.previewOnly = YES;

    UIViewController *presenter = topMostController();
    [player playItems:@[ item ] startingAtIndex:0 fromViewController:presenter];
}

+ (void)showGalleryFiles:(NSArray<SPKGalleryFile *> *)files
         startingAtIndex:(NSInteger)index
      fromViewController:(UIViewController *)presenter {
    if (files.count == 0)
        return;

    // Missing files are found when they are shown, since checking thousands of them is slow.
    NSInteger adjustedIndex = MAX(0, MIN(index, (NSInteger)files.count - 1));
    SPKNotify(kSPKNotificationMediaPreviewOpenGallery, @"Opened Gallery media",
              nil, @"media", SPKNotificationToneInfo);

    SPKFullScreenMediaPlayer *player = [[SPKFullScreenMediaPlayer alloc] init];
    player.isFromGallery = YES;
    [player playGalleryFiles:files
             startingAtIndex:adjustedIndex
          fromViewController:presenter];
}

+ (void)showMediaItems:(NSArray<SPKMediaItem *> *)items
       startingAtIndex:(NSInteger)index
              metadata:(SPKGallerySaveMetadata *)metadata
        playbackSource:(SPKFullScreenPlaybackSource)playbackSource
            controller:(UIViewController *)controller
         pausePlayback:(SPKMediaPreviewPlaybackBlock)pausePlayback
        resumePlayback:(SPKMediaPreviewPlaybackBlock)resumePlayback {
    if (items.count == 0)
        return;

    if (metadata) {
        for (SPKMediaItem *item in items) {
            if (item && !item.galleryMetadata) {
                item.galleryMetadata = metadata;
            }
        }
    }

    NSInteger adjustedIndex = MAX(0, MIN(index, (NSInteger)items.count - 1));

    SPKFullScreenMediaPlayer *player = [[SPKFullScreenMediaPlayer alloc] init];
    player.isFromGallery = NO;
    [player configurePlaybackContextWithSource:playbackSource
                                 pausePlayback:pausePlayback
                                resumePlayback:resumePlayback];
    UIViewController *presenter =
        SPKPreviewPresenterForContext(playbackSource, controller);
    [player playItems:items
           startingAtIndex:adjustedIndex
        fromViewController:presenter];
}

+ (void)showImage:(UIImage *)image
          metadata:(SPKGallerySaveMetadata *)metadata
    playbackSource:(SPKFullScreenPlaybackSource)playbackSource
        controller:(UIViewController *)controller
     pausePlayback:(SPKMediaPreviewPlaybackBlock)pausePlayback
    resumePlayback:(SPKMediaPreviewPlaybackBlock)resumePlayback {
    if (!image)
        return;
    SPKMediaItem *item = [SPKMediaItem itemWithImage:image];
    item.galleryMetadata = metadata;
    if (metadata.sourceUsername.length > 0) {
        item.title = metadata.sourceUsername;
    }
    item.gallerySaveSource = metadata ? (NSInteger)metadata.source : -1;

    SPKFullScreenMediaPlayer *player = [[SPKFullScreenMediaPlayer alloc] init];
    [player configurePlaybackContextWithSource:playbackSource
                                 pausePlayback:pausePlayback
                                resumePlayback:resumePlayback];
    UIViewController *presenter =
        SPKPreviewPresenterForContext(playbackSource, controller);
    [player playItems:@[ item ] startingAtIndex:0 fromViewController:presenter];
}

+ (void)showRemoteImageURL:(NSURL *)url
                  metadata:(SPKGallerySaveMetadata *)metadata
            playbackSource:(SPKFullScreenPlaybackSource)playbackSource
                controller:(UIViewController *)controller
             pausePlayback:(SPKMediaPreviewPlaybackBlock)pausePlayback
            resumePlayback:(SPKMediaPreviewPlaybackBlock)resumePlayback {
    if (!url)
        return;

    SPKMediaItem *item = [SPKMediaItem itemWithFileURL:url];
    item.galleryMetadata = metadata;
    if (metadata.sourceUsername.length > 0) {
        item.title = metadata.sourceUsername;
    }
    item.gallerySaveSource = metadata ? (NSInteger)metadata.source : -1;

    SPKFullScreenMediaPlayer *player = [[SPKFullScreenMediaPlayer alloc] init];
    [player configurePlaybackContextWithSource:playbackSource
                                 pausePlayback:pausePlayback
                                resumePlayback:resumePlayback];
    UIViewController *presenter =
        SPKPreviewPresenterForContext(playbackSource, controller);
    [player playItems:@[ item ] startingAtIndex:0 fromViewController:presenter];
}

+ (void)showRemoteImageURLPreview:(NSURL *)url {
    if (!url)
        return;
    SPKMediaItem *item = [SPKMediaItem itemWithFileURL:url];
    SPKFullScreenMediaPlayer *player = [[SPKFullScreenMediaPlayer alloc] init];
    player.previewOnly = YES;
    UIViewController *presenter = topMostController();
    [player playItems:@[ item ] startingAtIndex:0 fromViewController:presenter];
}

#pragma mark - Playback Context

- (void)configurePlaybackContextWithSource:(SPKFullScreenPlaybackSource)playbackSource
                             pausePlayback:(SPKMediaPreviewPlaybackBlock)pausePlayback
                            resumePlayback:(SPKMediaPreviewPlaybackBlock)resumePlayback {
    self.playbackSource = playbackSource;
    self.pausePlaybackBlock = pausePlayback;
    self.resumePlaybackBlock = resumePlayback;
    self.explicitPlaybackPauseActive = NO;
}

#pragma mark - Present

- (void)playItems:(NSArray<SPKMediaItem *> *)items
       startingAtIndex:(NSInteger)index
    fromViewController:(UIViewController *)presenter {
    _items = [items copy];
    [self prepareForPresentationAtIndex:index];
    [self presentFromViewController:presenter];
}

- (void)playGalleryFiles:(NSArray<SPKGalleryFile *> *)files
         startingAtIndex:(NSInteger)index
      fromViewController:(UIViewController *)presenter {
    _galleryFiles = [files copy];
    [self prepareForPresentationAtIndex:index];
    [self presentFromViewController:presenter];
}

- (void)prepareForPresentationAtIndex:(NSInteger)index {
    _lazyItems = [NSMutableDictionary dictionary];
    _currentIndex = MAX(0, MIN(index, [self itemCount] - 1));
    _controllerCache = [NSMutableDictionary dictionary];
    _isSingleItemMode = ([self itemCount] <= 1);
    _isToolbarVisible = YES;
}

- (void)presentFromViewController:(UIViewController *)presenter {
    [self beginPreviewPlaybackSuppressionIfNeeded];
    UINavigationController *navigationController =
        [[UINavigationController alloc] initWithRootViewController:self];
    navigationController.navigationBar.prefersLargeTitles = NO;
    navigationController.navigationBar.tintColor =
        [SPKUtils SPKColor_InstagramPrimaryText];
    navigationController.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    navigationController.modalPresentationStyle =
        [self shouldUseLifecycleSuppressingPresentation]
            ? UIModalPresentationFullScreen
            : UIModalPresentationOverFullScreen;
    navigationController.modalPresentationCapturesStatusBarAppearance = YES;
    navigationController.transitioningDelegate = self;
    [presenter presentViewController:navigationController
                            animated:YES
                          completion:nil];
}

#pragma mark - Lifecycle

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.edgesForExtendedLayout = UIRectEdgeAll;
    self.extendedLayoutIncludesOpaqueBars = YES;
    self.view.backgroundColor = [UIColor clearColor];
    [self setupPresentationBackdrop];

    [self setupTopNavigationItems];
    [self setupBottomBar];
    [self setupPageViewController];
    [self setupInfoOverlay];
    [self setupDismissGesture];
    [self updateUI];
}

// The author and the date, over a photo only: a video has its own controls there.
- (void)setupInfoOverlay {
    if (_previewOnly)
        return;
    NSString *prefKey = _isFromGallery ? @"gallery_preview_show_metadata"
                                       : @"general_preview_show_metadata";
    if (![SPKUtils getBoolPref:prefKey])
        return;

    _infoOverlay = [[SPKMediaPreviewInfoOverlay alloc] initWithFrame:CGRectZero];
    _infoOverlay.translatesAutoresizingMaskIntoConstraints = NO;
    _infoOverlay.alpha = [self infoOverlayVisibleAlpha];
    [self.view addSubview:_infoOverlay];
    _infoOverlayBottomConstraint =
        [_infoOverlay.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor];
    [NSLayoutConstraint activateConstraints:@[
        [_infoOverlay.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_infoOverlay.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        _infoOverlayBottomConstraint,
    ]];
    [self refreshInfoOverlay];
}

// Placed once, above the bar.
- (void)updateInfoOverlayPositionIfNeeded {
    if (!_infoOverlayBottomConstraint)
        return;
    if (!_isToolbarVisible || self.chromeToggleInProgress)
        return;

    UIToolbar *toolbar = self.navigationController.toolbar;
    CGFloat toolbarTopInView;
    if (toolbar && !toolbar.hidden && toolbar.window) {
        CGRect frameInView = [self.view convertRect:toolbar.bounds fromView:toolbar];
        toolbarTopInView = CGRectGetMinY(frameInView);
    } else {
        toolbarTopInView =
            CGRectGetMaxY(self.view.bounds) - self.view.safeAreaInsets.bottom;
    }

    CGFloat newConstant = (toolbarTopInView - 6.0) - CGRectGetHeight(self.view.bounds);
    if (ABS(newConstant - _infoOverlayBottomConstraint.constant) > 0.5) {
        _infoOverlayBottomConstraint.constant = newConstant;
    }
}

// Same place, for the buttons over the photo.
- (void)updateChromeBottomLimitIfNeeded {
    if (!_isToolbarVisible || self.chromeToggleInProgress)
        return;

    UIToolbar *toolbar = self.navigationController.toolbar;
    CGFloat toolbarTopInView;
    if (toolbar && !toolbar.hidden && toolbar.window) {
        CGRect frameInView = [self.view convertRect:toolbar.bounds fromView:toolbar];
        toolbarTopInView = CGRectGetMinY(frameInView);
    } else {
        toolbarTopInView =
            CGRectGetMaxY(self.view.bounds) - self.view.safeAreaInsets.bottom;
    }

    CGFloat limit = MAX(0.0, CGRectGetMaxY(self.view.bounds) - toolbarTopInView);
    if (_hasChromeBottomLimit && ABS(limit - _chromeBottomLimit) < 0.5)
        return;
    _chromeBottomLimit = limit;
    _hasChromeBottomLimit = YES;
    for (UIViewController *controller in self.pageViewController.viewControllers) {
        [self applyChromeBottomLimitToController:controller];
    }
}

- (void)applyChromeBottomLimitToController:(UIViewController *)controller {
    if (!_hasChromeBottomLimit)
        return;
    if ([controller respondsToSelector:@selector(applyChromeBottomLimit:)]) {
        [(id)controller applyChromeBottomLimit:_chromeBottomLimit];
    }
}

// Hidden with the bars, and while text is selected.
- (CGFloat)infoOverlayVisibleAlpha {
    return (_isToolbarVisible && !_liveTextHighlightActive) ? 1.0 : 0.0;
}

- (void)refreshInfoOverlay {
    if (!_infoOverlay)
        return;
    // Another photo has nothing selected.
    if (_liveTextHighlightActive) {
        _liveTextHighlightActive = NO;
        _infoOverlay.alpha = [self infoOverlayVisibleAlpha];
    }

    SPKMediaItem *item = [self currentItem];
    // A video has no room for it.
    if (item.mediaType != SPKMediaItemTypeImage) {
        _infoOverlay.hidden = YES;
        return;
    }

    SPKGallerySaveMetadata *meta = [self metadataForMediaItem:item];
    NSString *username = meta.sourceUsername;
    NSString *handle = username.length > 0 ? [@"@" stringByAppendingString:username] : nil;

    NSString *title = nil;
    NSString *subtitle = nil;

    if (self.isFromGallery) {
        // "@user · Feed", then "Posted <date> · Saved <date>".
        SPKGalleryFile *file = item.galleryFile;
        NSString *sourceLabel =
            [SPKGalleryFile shortLabelForSource:(SPKGallerySource)meta.source];
        if (handle.length > 0 && sourceLabel.length > 0) {
            title = [NSString stringWithFormat:@"%@ · %@", handle, sourceLabel];
        } else {
            title = handle.length > 0 ? handle : sourceLabel;
        }

        NSDate *savedDate = file.dateAdded;
        // The date it was posted is in the name of the file.
        SPKGallerySaveMetadata *parsed = [[SPKGallerySaveMetadata alloc] init];
        SPKGalleryApplyImportHeuristicsFromFilename(file.relativePath, parsed);
        NSDate *postedDate = parsed.importPostedDate;

        NSMutableArray<NSString *> *parts = [NSMutableArray array];
        // Only when both dates are different.
        if (postedDate &&
            (!savedDate || ABS([postedDate timeIntervalSinceDate:savedDate]) > 120.0)) {
            [parts addObject:[NSString stringWithFormat:@"Posted %@",
                                                        SPKPreviewMediumDateString(postedDate)]];
        }
        if (savedDate) {
            [parts addObject:[NSString stringWithFormat:@"Saved %@",
                                                        SPKPreviewMediumDateString(savedDate)]];
        }
        subtitle = [parts componentsJoinedByString:@" · "];
    } else {
        // "@user", then the date, or the full name for a profile picture.
        title = handle;
        subtitle = [SPKUtils spk_formattedDateHeader:meta.importPostedDate];
        if (subtitle.length == 0) {
            subtitle = meta.sourceFullName;
        }
    }

    BOOL hasContent = [_infoOverlay configureWithTitle:title subtitle:subtitle];
    _infoOverlay.hidden = !hasContent;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self prepareViewControllerForDisplay:self.pageViewController.viewControllers
                                              .firstObject];
    [self prepareAdjacentViewControllersAroundIndex:self.currentIndex];
}

// Called by hand, since iOS says nothing here.
- (void)resumeAfterNavigationBack {
    if (!self.pausedForNavigationAway)
        return;
    self.pausedForNavigationAway = NO;
    [[self currentVideoViewController] play];
}

// Pauses, and remembers it.
- (void)pauseForNavigationAway {
    SPKFullScreenVideoViewController *video = [self currentVideoViewController];
    if (!video)
        return;
    // Already paused: stays so.
    self.pausedForNavigationAway = video.isPlaybackActive;
    [video pause];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self updateMediaContentBarInsetsIfNeeded];
    [self updateInfoOverlayPositionIfNeeded];
    [self updateChromeBottomLimitIfNeeded];
    [self updateCurrentVideoPlayerControlInsetsAnimated:NO];
}

// The photo stays between the bars while they show, and uses the whole screen when they hide.
- (void)updateMediaContentBarInsetsIfNeeded {
    if (!SPKFullScreenPreviewShouldInsetMediaBetweenBars())
        return;
    if (self.chromeToggleInProgress)
        return;
    if (!_isToolbarVisible)
        return;

    UIEdgeInsets insets = UIEdgeInsetsMake(self.view.safeAreaInsets.top, 0.0,
                                           self.view.safeAreaInsets.bottom, 0.0);
    if (UIEdgeInsetsEqualToEdgeInsets(insets, self.mediaContentBarInsets) &&
        UIEdgeInsetsEqualToEdgeInsets(insets, self.currentContentInsets))
        return;

    self.mediaContentBarInsets = insets;
    self.currentContentInsets = insets;
    for (UIViewController *controller in self.pageViewController.viewControllers) {
        [self applyMediaContentBarInsetsToController:controller];
    }
}

- (void)applyMediaContentBarInsetsToController:(UIViewController *)controller {
    if (!SPKFullScreenPreviewShouldInsetMediaBetweenBars())
        return;
    if ([controller respondsToSelector:@selector(applyMediaContentInsets:)]) {
        [(id)controller applyMediaContentInsets:self.currentContentInsets];
    }
}

- (void)didReceiveMemoryWarning {
    [super didReceiveMemoryWarning];
    // Frees the memory of the photos that are far away.
    [self trimControllerCacheAroundIndex:_currentIndex];
    for (NSNumber *builtIndex in self.lazyItems.allKeys.copy) {
        if (ABS(builtIndex.integerValue - _currentIndex) <= 1)
            continue;
        [self releaseImageForItem:self.lazyItems[builtIndex]];
    }
    if (!_galleryFiles) {
        for (NSInteger i = 0; i < (NSInteger)_items.count; i++) {
            if (ABS(i - _currentIndex) <= 1)
                continue;
            [self releaseImageForItem:_items[(NSUInteger)i]];
        }
    }
}

- (BOOL)prefersStatusBarHidden {
    return !self.isToolbarVisible;
}

- (UIStatusBarAnimation)preferredStatusBarUpdateAnimation {
    return UIStatusBarAnimationFade;
}

- (BOOL)prefersHomeIndicatorAutoHidden {
    return YES;
}

- (void)setupPresentationBackdrop {
    _presentationBackdropView = [[UIView alloc] initWithFrame:CGRectZero];
    _presentationBackdropView.backgroundColor = [UIColor blackColor];
    _presentationBackdropView.translatesAutoresizingMaskIntoConstraints = NO;
    _presentationBackdropView.alpha = 1.0;
    [self.view addSubview:_presentationBackdropView];
    [NSLayoutConstraint activateConstraints:@[
        [_presentationBackdropView.topAnchor
            constraintEqualToAnchor:self.view.topAnchor],
        [_presentationBackdropView.leadingAnchor
            constraintEqualToAnchor:self.view.leadingAnchor],
        [_presentationBackdropView.trailingAnchor
            constraintEqualToAnchor:self.view.trailingAnchor],
        [_presentationBackdropView.bottomAnchor
            constraintEqualToAnchor:self.view.bottomAnchor],
    ]];
    [self.view sendSubviewToBack:_presentationBackdropView];
}

#pragma mark - Top Navigation

- (void)setupTopNavigationItems {
    UIBarButtonItem *closeItem = SPKMediaChromeTopBarButtonItemWithTint(
        @"xmark", self, @selector(closeTapped), [UIColor labelColor], @"Close");
    SPKMediaChromeSetLeadingTopBarItems(self.navigationItem, @[ closeItem ]);

    if (_isFromGallery) {
        _topFavoriteItem = SPKMediaChromeTopBarButtonItemWithTint(
            @"heart", self, @selector(favoriteTapped), [UIColor labelColor],
            @"Favorite");
    } else {
        _topFavoriteItem = nil;
    }
    [self updateFavoriteButton];
}

#pragma mark - Bottom Bar

- (void)setupBottomBar {
    UINavigationController *nav = self.navigationController;
    if (_previewOnly) {
        // Without buttons.
        [nav setToolbarHidden:YES animated:NO];
        SPKMediaChromeSetBarsMaterialActive(nav, NO);
        return;
    }
    SPKMediaChromeConfigureBottomToolbar(nav.toolbar);

    _savePhotosItem = SPKMediaChromeBottomBarButtonItem(
        @"download", @"Save to Photos", self, @selector(saveToPhotos));
    _saveFilesItem = SPKMediaChromeBottomBarButtonItem(
        @"audio_download", @"Save audio to Files", self, @selector(saveAudioToFiles));
    _shareItem = SPKMediaChromeBottomBarButtonItem(@"share", @"Share", self,
                                                   @selector(shareMedia));
    _clipboardItem = SPKMediaChromeBottomBarButtonItem(@"copy", @"Copy", self,
                                                       @selector(copyMedia));
    _trimItem = SPKMediaChromeBottomBarButtonItem(@"trim", @"Trim", self,
                                                  @selector(trimCurrentItem));
    _editItem = SPKMediaChromeBottomBarButtonItem(@"crop", @"Edit", self,
                                                  @selector(editCurrentItem));

    // The actions for several photos, at the top: the bottom is full.
    if (!_isFromGallery && [self itemCount] > 1) {
        _bulkActionsItem = [[UIBarButtonItem alloc] initWithImage:SPKMediaChromeTopBarIcon(@"more")
                                                            style:UIBarButtonItemStylePlain
                                                           target:nil
                                                           action:nil];
        _bulkActionsItem.tintColor = [UIColor labelColor];
        _bulkActionsItem.accessibilityLabel = @"Download All";
    }

    if (_isFromGallery) {
        _galleryOriginItem =
            SPKMediaChromeBottomBarButtonItem(@"more", @"More", nil, nil);

        _deleteGalleryItem = SPKMediaChromeBottomBarButtonItem(
            @"trash", @"Delete from Gallery", self, @selector(deleteFromGallery));
        _deleteGalleryItem.tintColor = [SPKUtils SPKColor_InstagramDestructive];
    } else {
        _saveGalleryItem = SPKMediaChromeBottomBarButtonItem(
            @"sparkle_gallery", @"Save to Gallery", self, @selector(saveToGallery));
        _downloadURLItem = SPKMediaChromeBottomBarButtonItem(
            @"link", @"Copy download URL", self,
            @selector(copyDownloadURLForCurrentItem));
    }

    [self rebuildBottomToolbarItems];
    [nav setToolbarHidden:NO animated:NO];

    // Clear bars at first.
    SPKMediaChromeSetBarsMaterialActive(nav, NO);
}

- (void)rebuildBottomToolbarItems {
    NSMutableArray<UIBarButtonItem *> *primary = [NSMutableArray array];
    NSMutableArray<UIBarButtonItem *> *editing = [NSMutableArray array];
    NSMutableArray<UIBarButtonItem *> *trailing = [NSMutableArray array];
    SPKMediaItemType currentType = [self currentItem].mediaType;
    [primary addObject:(currentType == SPKMediaItemTypeAudio && _saveFilesItem) ? _saveFilesItem : _savePhotosItem];
    [primary addObject:_shareItem];
    [primary addObject:_clipboardItem];

    // "Trim" is on its own.
    if (_trimItem && (currentType == SPKMediaItemTypeVideo ||
                      currentType == SPKMediaItemTypeAudio)) {
        [editing addObject:_trimItem];
    }
    // "Edit" is on its own too.
    if (_editItem && currentType == SPKMediaItemTypeImage) {
        [editing addObject:_editItem];
    }

    if (_isFromGallery) {
        // "More" is on its own too.
        if (_deleteGalleryItem) {
            [primary addObject:_deleteGalleryItem];
        }
        if (_galleryOriginItem && _galleryOriginItemVisible) {
            [trailing addObject:_galleryOriginItem];
        }
    } else {
        if (_saveGalleryItem) {
            [primary addObject:_saveGalleryItem];
        }
        // "Copy download URL" is the last one.
        if (_downloadURLItem) {
            [primary addObject:_downloadURLItem];
        }
    }

    self.toolbarItems = SPKMediaChromeBottomToolbarItemsWithGroups(@[ primary, editing, trailing ]);
    [self updateTrailingTopBarItems];
}

// A favorite button in the Gallery, the actions for several photos elsewhere.
- (void)updateTrailingTopBarItems {
    NSMutableArray<UIBarButtonItem *> *items = [NSMutableArray array];
    if (_topFavoriteItem && [self currentItem].galleryFile)
        [items addObject:_topFavoriteItem];
    if (_bulkActionsItem && _bulkActionsItemVisible)
        [items addObject:_bulkActionsItem];
    SPKMediaChromeSetTrailingTopBarItems(self.navigationItem, items);
}

/// Where a menu comes from.
- (UIView *)bottomBarAnchorView {
    return self.navigationController.toolbar ?: self.view;
}

#pragma mark - Page View Controller

- (void)setupPageViewController {
    _pageViewController = [[UIPageViewController alloc]
        initWithTransitionStyle:UIPageViewControllerTransitionStyleScroll
          navigationOrientation:
              UIPageViewControllerNavigationOrientationHorizontal
                        options:nil];
    _pageViewController.dataSource = self;
    _pageViewController.delegate = self;

    [self addChildViewController:_pageViewController];
    _pageViewController.view.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view insertSubview:_pageViewController.view
                aboveSubview:_presentationBackdropView];
    [_pageViewController didMoveToParentViewController:self];

    [NSLayoutConstraint activateConstraints:@[
        [_pageViewController.view.topAnchor
            constraintEqualToAnchor:self.view.topAnchor],
        [_pageViewController.view.bottomAnchor
            constraintEqualToAnchor:self.view.bottomAnchor],
        [_pageViewController.view.leadingAnchor
            constraintEqualToAnchor:self.view.leadingAnchor],
        [_pageViewController.view.trailingAnchor
            constraintEqualToAnchor:self.view.trailingAnchor],
    ]];

    for (UIView *subview in _pageViewController.view.subviews) {
        if ([subview isKindOfClass:[UIScrollView class]]) {
            _pageScrollView = (UIScrollView *)subview;
            break;
        }
    }

    // Touches go straight to the video, or its buttons would not answer.
    _pageScrollView.delaysContentTouches = NO;

    UIViewController *initialVC = [self viewControllerForIndex:_currentIndex];
    if (initialVC) {
        [_pageViewController
            setViewControllers:@[ initialVC ]
                     direction:UIPageViewControllerNavigationDirectionForward
                      animated:NO
                    completion:nil];
    }
}

#pragma mark - Items

- (NSInteger)itemCount {
    return _galleryFiles ? (NSInteger)_galleryFiles.count : (NSInteger)_items.count;
}

/// Creates the item of a page when it is needed.
- (SPKMediaItem *)itemAtIndex:(NSInteger)index {
    if (index < 0 || index >= [self itemCount])
        return nil;
    if (!_galleryFiles)
        return _items[(NSUInteger)index];

    NSNumber *key = @(index);
    SPKMediaItem *cached = _lazyItems[key];
    if (cached)
        return cached;

    SPKMediaItem *item =
        [SPKMediaItem itemWithGalleryFile:_galleryFiles[(NSUInteger)index]];
    _lazyItems[key] = item;
    return item;
}

- (NSInteger)indexOfItem:(SPKMediaItem *)item {
    if (!item)
        return NSNotFound;
    if (!_galleryFiles)
        return [_items indexOfObjectIdenticalTo:item];

    // Same limit as the pages.
    for (NSNumber *key in _lazyItems) {
        if (_lazyItems[key] == item)
            return key.integerValue;
    }
    return NSNotFound;
}

/// Frees a large image, when it can be read again.
- (void)releaseImageForItem:(SPKMediaItem *)item {
    if (item.fileURL || item.resolvedFileURL) {
        item.image = nil;
    }
}

- (UIViewController *)createViewControllerForIndex:(NSInteger)index {
    SPKMediaItem *item = [self itemAtIndex:index];
    if (!item)
        return nil;

    if (item.mediaType == SPKMediaItemTypeVideo ||
        item.mediaType == SPKMediaItemTypeAudio) {
        SPKFullScreenVideoViewController *vc =
            [[SPKFullScreenVideoViewController alloc] initWithMediaItem:item];
        vc.delegate = self;
        return vc;
    }

    SPKFullScreenImageViewController *vc =
        [[SPKFullScreenImageViewController alloc] initWithMediaItem:item];
    vc.delegate = self;
    return vc;
}

- (UIViewController *)viewControllerForIndex:(NSInteger)index {
    if (index < 0 || index >= [self itemCount])
        return nil;

    NSNumber *cacheKey = @(index);
    UIViewController *cachedController = self.controllerCache[cacheKey];
    if (cachedController) {
        return cachedController;
    }

    UIViewController *controller = [self createViewControllerForIndex:index];
    if (controller) {
        self.controllerCache[cacheKey] = controller;
    }
    return controller;
}

- (NSInteger)indexOfViewController:(UIViewController *)vc {
    SPKMediaItem *item = nil;
    if ([vc isKindOfClass:[SPKFullScreenImageViewController class]]) {
        item = ((SPKFullScreenImageViewController *)vc).mediaItem;
    } else if ([vc isKindOfClass:[SPKFullScreenVideoViewController class]]) {
        item = ((SPKFullScreenVideoViewController *)vc).mediaItem;
    }
    return [self indexOfItem:item];
}

- (void)prepareViewControllerForDisplay:(UIViewController *)controller {
    SPKMediaItem *item = nil;
    if ([controller isKindOfClass:[SPKFullScreenImageViewController class]]) {
        item = ((SPKFullScreenImageViewController *)controller).mediaItem;
    } else if ([controller
                   isKindOfClass:[SPKFullScreenVideoViewController class]]) {
        item = ((SPKFullScreenVideoViewController *)controller).mediaItem;
    }
    if (item) {
        [[SPKMediaCacheManager sharedManager] prefetchItem:item];
    }

    if ([controller isKindOfClass:[SPKFullScreenVideoViewController class]]) {
        [self updatePlayerControlInsetsForVideoController:
                  (SPKFullScreenVideoViewController *)controller
                                                 animated:NO];
        [(SPKFullScreenVideoViewController *)controller prepareForDisplay];
    } else if ([controller
                   isKindOfClass:[SPKFullScreenImageViewController class]]) {
        [(SPKFullScreenImageViewController *)controller preloadContent];
    }

    // Between the bars.
    [controller loadViewIfNeeded];
    [self applyMediaContentBarInsetsToController:controller];
    [self applyChromeBottomLimitToController:controller];
}

- (void)prepareAdjacentViewControllersAroundIndex:(NSInteger)index {
    for (NSInteger resolvedIndex = index - 2; resolvedIndex <= index + 2;
         resolvedIndex++) {
        if (resolvedIndex == index)
            continue;
        SPKMediaItem *adjacentItem = [self itemAtIndex:resolvedIndex];
        if (!adjacentItem)
            continue;

        [[SPKMediaCacheManager sharedManager] prefetchItem:adjacentItem];
        UIViewController *controller = [self viewControllerForIndex:resolvedIndex];
        if ([controller isKindOfClass:[SPKFullScreenVideoViewController class]]) {
            [(SPKFullScreenVideoViewController *)controller preloadContent];
        } else if ([controller
                       isKindOfClass:[SPKFullScreenImageViewController class]]) {
            [(SPKFullScreenImageViewController *)controller preloadContent];
        }
        // Before it shows, or it would jump.
        [controller loadViewIfNeeded];
        [self applyMediaContentBarInsetsToController:controller];
    }

    [self trimControllerCacheAroundIndex:index];
}

- (void)trimControllerCacheAroundIndex:(NSInteger)index {
    NSArray<NSNumber *> *cachedIndexes = self.controllerCache.allKeys.copy;
    for (NSNumber *cachedIndex in cachedIndexes) {
        NSInteger value = cachedIndex.integerValue;
        if (ABS(value - index) <= 2)
            continue;

        UIViewController *controller = self.controllerCache[cachedIndex];
        if ([controller respondsToSelector:@selector(cleanup)]) {
            [(id)controller cleanup];
        }
        [self.controllerCache removeObjectForKey:cachedIndex];
    }

    // Same limit as the pages.
    NSArray<NSNumber *> *builtIndexes = self.lazyItems.allKeys.copy;
    for (NSNumber *builtIndex in builtIndexes) {
        if (ABS(builtIndex.integerValue - index) <= 2)
            continue;
        [self releaseImageForItem:self.lazyItems[builtIndex]];
        [self.lazyItems removeObjectForKey:builtIndex];
    }
}

- (SPKFullScreenVideoViewController *)currentVideoViewController {
    UIViewController *currentVC =
        self.pageViewController.viewControllers.firstObject;
    return [currentVC isKindOfClass:[SPKFullScreenVideoViewController class]]
               ? (SPKFullScreenVideoViewController *)currentVC
               : nil;
}

/// Whether this page is zoomed.
- (BOOL)isViewControllerZoomed:(UIViewController *)vc {
    if ([vc isKindOfClass:[SPKFullScreenImageViewController class]]) {
        return ((SPKFullScreenImageViewController *)vc).isZoomed;
    }
    if ([vc isKindOfClass:[SPKFullScreenVideoViewController class]]) {
        return ((SPKFullScreenVideoViewController *)vc).isZoomed;
    }
    return NO;
}

- (void)updatePlayerControlInsetsForVideoController:
            (SPKFullScreenVideoViewController *)videoController
                                           animated:(BOOL)animated {
    CGFloat bottomBoundaryInset = 0.0;
    BOOL usesLegacyToolbar = YES;
    if (@available(iOS 26.0, *)) {
        usesLegacyToolbar = NO;
    }
    if (usesLegacyToolbar && self.isToolbarVisible && !self.previewOnly &&
        !SPKFullScreenPreviewShouldInsetMediaBetweenBars()) {
        UIToolbar *toolbar = self.navigationController.toolbar;
        if (toolbar && !toolbar.hidden && toolbar.window) {
            CGRect toolbarFrame = [self.view convertRect:toolbar.bounds
                                                 fromView:toolbar];
            bottomBoundaryInset =
                MAX(0.0, CGRectGetMaxY(self.view.bounds) -
                             CGRectGetMinY(toolbarFrame));
        } else if (self.hasChromeBottomLimit) {
            bottomBoundaryInset = self.chromeBottomLimit;
        }
    }
    [videoController synchronizePlayerControlsToBottomBoundaryInset:
                         bottomBoundaryInset
                                                          animated:animated];
}

- (void)updateCurrentVideoPlayerControlInsetsAnimated:(BOOL)animated {
    SPKFullScreenVideoViewController *videoController =
        [self currentVideoViewController];
    if (!videoController)
        return;
    [self updatePlayerControlInsetsForVideoController:videoController
                                             animated:animated];
}

#pragma mark - UIPageViewControllerDataSource

- (UIViewController *)pageViewController:
                          (UIPageViewController *)pageViewController
      viewControllerBeforeViewController:(UIViewController *)viewController {
    NSInteger index = [self indexOfViewController:viewController];
    if (index == NSNotFound || index == 0)
        return nil;
    return [self viewControllerForIndex:index - 1];
}

- (UIViewController *)pageViewController:
                          (UIPageViewController *)pageViewController
       viewControllerAfterViewController:(UIViewController *)viewController {
    NSInteger index = [self indexOfViewController:viewController];
    if (index == NSNotFound || index >= [self itemCount] - 1)
        return nil;
    return [self viewControllerForIndex:index + 1];
}

#pragma mark - UIPageViewControllerDelegate

- (void)pageViewController:(UIPageViewController *)pageViewController
         didFinishAnimating:(BOOL)finished
    previousViewControllers:
        (NSArray<UIViewController *> *)previousViewControllers
        transitionCompleted:(BOOL)completed {
    if (!completed)
        return;

    UIViewController *currentVC = pageViewController.viewControllers.firstObject;
    NSInteger newIndex = [self indexOfViewController:currentVC];
    if (newIndex == NSNotFound)
        return;

    _currentIndex = newIndex;
    [self updateUI];
    [self prepareViewControllerForDisplay:currentVC];
    [self prepareAdjacentViewControllersAroundIndex:newIndex];

    // For the new page.
    BOOL zoomed = [self isViewControllerZoomed:currentVC];
    SPKMediaChromeSetBarsMaterialActive(self.navigationController, zoomed);

    for (UIViewController *prevVC in previousViewControllers) {
        if ([prevVC isKindOfClass:[SPKFullScreenVideoViewController class]]) {
            [(SPKFullScreenVideoViewController *)prevVC suspendPlayback];
        }
    }
}

#pragma mark - SPKFullScreenContentDelegate

- (void)mediaContentDidTap:(UIViewController *)controller {
    [self toggleToolbar];
}

- (void)mediaContent:(UIViewController *)controller
    didFailWithError:(NSError *)error {
}

- (void)mediaContent:(UIViewController *)controller
    didChangeZoomState:(BOOL)isZoomed {
    // Only for the page on screen.
    if (controller != self.pageViewController.viewControllers.firstObject)
        return;
    SPKMediaChromeSetBarsMaterialActive(self.navigationController, isZoomed);
    _pageScrollView.scrollEnabled = !isZoomed;
}

#pragma mark - Picture in Picture Handoff

- (void)mediaContentWillStartPictureInPicture:(UIViewController *)controller {
    if (self.pictureInPictureHandoffActive)
        return;
    UIViewController *presented = self.navigationController ?: self;
    if (!presented.presentingViewController)
        return;

    self.pictureInPictureHandoffActive = YES;
    self.pictureInPictureSelfRetain = self;
    self.pictureInPicturePresentation = presented;

    // A simple animation this time.
    presented.transitioningDelegate = nil;

    // Nothing is cleaned up: the video still plays.
    [presented dismissViewControllerAnimated:YES completion:nil];
}

- (void)mediaContent:(UIViewController *)controller
    restorePictureInPictureWithCompletion:(void (^)(BOOL restored))completion {
    UIViewController *presented = self.pictureInPicturePresentation ?: (self.navigationController ?: self);
    if (!self.pictureInPictureHandoffActive || presented.presentingViewController) {
        // It never left.
        completion(presented.view.window != nil);
        return;
    }

    UIViewController *presenter = topMostController();
    if (!presenter) {
        completion(NO);
        return;
    }
    __weak typeof(self) weakSelf = self;
    [presenter presentViewController:presented
                            animated:YES
                          completion:^{
                              // The usual animation again.
                              presented.transitioningDelegate = weakSelf;
                              completion(YES);
                          }];
}

- (void)mediaContentDidStopPictureInPicture:(UIViewController *)controller {
    if (!self.pictureInPictureHandoffActive)
        return;
    self.pictureInPictureHandoffActive = NO;

    UIViewController *presented = self.pictureInPicturePresentation;
    self.pictureInPicturePresentation = nil;
    if (presented.presentingViewController) {
        // Back on screen.
        [self releasePictureInPictureRetain];
        return;
    }

    // Closed for good: cleans up now.
    [self cleanupAll];
    dispatch_async(dispatch_get_main_queue(), ^{
        [self restorePreviewPlaybackIfNeeded];
    });
    if ([self.delegate respondsToSelector:@selector(fullScreenMediaPlayerDidDismiss)]) {
        [self.delegate fullScreenMediaPlayerDidDismiss];
    }
    [self releasePictureInPictureRetain];
}

// A moment later, since this object can be freed by it.
- (void)releasePictureInPictureRetain {
    SPKFullScreenMediaPlayer *retained = self.pictureInPictureSelfRetain;
    _pictureInPictureSelfRetain = nil;
    dispatch_async(dispatch_get_main_queue(), ^{
        (void)retained;
    });
}

- (void)mediaContent:(UIViewController *)controller
    didChangeLiveTextHighlight:(BOOL)highlighted {
    // Only the page on screen counts.
    if (controller != self.pageViewController.viewControllers.firstObject)
        return;
    if (_liveTextHighlightActive == highlighted)
        return;
    _liveTextHighlightActive = highlighted;
    if (!_infoOverlay || _infoOverlay.hidden)
        return;
    // Together with the bars.
    [UIView animateWithDuration:UINavigationControllerHideShowBarDuration
                          delay:0.0
                        options:UIViewAnimationOptionCurveEaseInOut |
                                UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
                         self.infoOverlay.alpha = [self infoOverlayVisibleAlpha];
                     }
                     completion:nil];
}

#pragma mark - UI Updates

- (void)updateUI {
    [self updateCounter];
    [self updateFavoriteButton];
    [self updateGalleryOriginButton];
    [self refreshInfoOverlay];
    if (self.bulkActionsItem) {
        UIMenu *menu = [self bulkActionsMenu];
        self.bulkActionsItem.menu = menu;
        self.bulkActionsItemVisible = (menu != nil);
        [self rebuildBottomToolbarItems];
    } else if (!_isFromGallery) {
        // These buttons depend on the type.
        [self rebuildBottomToolbarItems];
    }
}

- (void)updateCounter {
    if (_isSingleItemMode) {
        SPKMediaChromeSetGlassTitle(self, nil);
        return;
    }
    SPKMediaChromeSetGlassTitle(
        self, [NSString stringWithFormat:@"%ld of %lu",
                                         (long)_currentIndex + 1, (unsigned long)[self itemCount]]);
}

- (void)updateFavoriteButton {
    SPKMediaItem *item = [self currentItem];
    if (_topFavoriteItem && item.galleryFile) {
        BOOL isFav = item.galleryFile.isFavorite;
        _topFavoriteItem.image = isFav ? SPKMediaChromeTopBarIcon(@"heart_filled")
                                       : SPKMediaChromeTopBarIcon(@"heart");
        _topFavoriteItem.tintColor =
            isFav ? [UIColor systemPinkColor] : [UIColor labelColor];
        _topFavoriteItem.accessibilityLabel = isFav ? @"Unfavorite" : @"Favorite";
    }
    [self updateTrailingTopBarItems];
}

- (void)showGalleryOpenFailureMessage:(NSString *)title
                     actionIdentifier:(NSString *)actionIdentifier {
    SPKNotify(actionIdentifier, title,
              @"The original content may no longer exist.", @"error_filled",
              SPKNotificationToneError);
}

- (void)dismissGalleryFlowForOriginOpenWithCompletion:
    (void (^)(void))completion {
    UIViewController *previewContainer = self.navigationController ?: self;
    UIViewController *galleryPresenter =
        previewContainer.presentingViewController;
    UIViewController *galleryContainer =
        galleryPresenter.navigationController ?: galleryPresenter;

    if (self.isFromGallery && galleryContainer) {
        [self cleanupAll];
        [self restorePreviewPlaybackIfNeeded];
        if ([SPKGalleryManager sharedManager].isLockEnabled) {
            [[SPKGalleryManager sharedManager] lockGallery];
        }
        [previewContainer
            dismissViewControllerAnimated:NO
                               completion:^{
                                   [galleryContainer
                                       dismissViewControllerAnimated:YES
                                                          completion:^{
                                                              if ([self.delegate
                                                                      respondsToSelector:
                                                                          @selector(fullScreenMediaPlayerDidDismiss)]) {
                                                                  [self.delegate
                                                                          fullScreenMediaPlayerDidDismiss];
                                                              }
                                                              if (completion) {
                                                                  completion();
                                                              }
                                                          }];
                               }];
        return;
    }

    [previewContainer
        dismissViewControllerAnimated:YES
                           completion:^{
                               [self cleanupAll];
                               dispatch_async(dispatch_get_main_queue(), ^{
                                   [self restorePreviewPlaybackIfNeeded];
                               });
                               if ([self.delegate
                                       respondsToSelector:@selector(fullScreenMediaPlayerDidDismiss)]) {
                                   [self.delegate fullScreenMediaPlayerDidDismiss];
                               }
                               if (completion) {
                                   completion();
                               }
                           }];
}

- (void)openOriginalPostForCurrentGalleryItem {
    SPKGalleryFile *file = self.currentItem.galleryFile;
    __weak __typeof(self) weakSelf = self;
    // "Open story", "Open reel" or "Open post".
    NSString *actionTitle = [file openOriginalActionTitle];
    NSString *noun = [actionTitle hasPrefix:@"Open "] ? [actionTitle substringFromIndex:5].lowercaseString : @"original post";
    // Pauses, or the sound would continue under the post.
    [self pauseForNavigationAway];
    // Over the viewer, so closing the post comes back here.
    if ([SPKGalleryOriginController openOriginalPostForGalleryFile:file
                                               fromViewController:self
                                                   legacyFallback:^{
                                                       [weakSelf dismissGalleryFlowForOriginOpenWithCompletion:^{
                                                           SPKNotify(kSPKNotificationGalleryOpenOriginal, [NSString stringWithFormat:@"Opened %@", noun],
                                                                     nil, @"external_link",
                                                                     SPKNotificationToneForIconResource(@"external_link"));
                                                       }];
                                                   }
                                                        onDismiss:^{
                                                            [weakSelf resumeAfterNavigationBack];
                                                        }]) {
        // The post is on screen.
    } else {
        [self showGalleryOpenFailureMessage:[NSString stringWithFormat:@"Unable to open %@", noun]
                           actionIdentifier:kSPKNotificationGalleryOpenOriginal];
    }
}

- (void)openProfileForCurrentGalleryItem {
    SPKGalleryFile *file = self.currentItem.galleryFile;
    // Once the profile is open.
    __weak __typeof(self) weakSelf = self;
    // Pauses, or the sound would continue under the profile.
    [self pauseForNavigationAway];
    [SPKGalleryOriginController openProfileForGalleryFile:file
                                      fromViewController:self
                                              completion:^(BOOL success, BOOL didLink) {
                                                  if (success) {
                                                      // Another message says it already.
                                                      if (!didLink)
                                                          SPKNotify(kSPKNotificationGalleryOpenProfile, @"Opened profile", nil,
                                                                    @"user_circle",
                                                                    SPKNotificationToneForIconResource(@"user_circle"));
                                                  } else {
                                                      [weakSelf showGalleryOpenFailureMessage:@"Unable to open profile"
                                                                             actionIdentifier:kSPKNotificationGalleryOpenProfile];
                                                  }
                                              }];
}

- (UIMenu *)galleryOriginMenuForCurrentItem {
    SPKGalleryFile *file = self.currentItem.galleryFile;
    NSMutableArray<UIMenuElement *> *actions = [NSMutableArray array];
    __weak typeof(self) weakSelf = self;

    if (file.hasOpenableOriginalMedia) {
        [actions addObject:[UIAction
                               actionWithTitle:[file openOriginalActionTitle]
                                         image:SPKGalleryPreviewMenuIcon(
                                                   @"external_link")
                                    identifier:nil
                                       handler:^(__unused UIAction *action) {
                                           [weakSelf
                                               openOriginalPostForCurrentGalleryItem];
                                       }]];
    }

    if (file.hasOpenableProfile) {
        [actions
            addObject:[UIAction
                          actionWithTitle:@"Open profile"
                                    image:SPKGalleryPreviewMenuIcon(@"user_circle")
                               identifier:nil
                                  handler:^(__unused UIAction *action) {
                                      [weakSelf openProfileForCurrentGalleryItem];
                                  }]];
    }

    if (actions.count == 0) {
        UIAction *empty = [UIAction actionWithTitle:@"No origin actions available"
                                              image:nil
                                         identifier:nil
                                            handler:^(__unused UIAction *action){
                                            }];
        empty.attributes = UIMenuElementAttributesDisabled;
        [actions addObject:empty];
    }

    return [UIMenu menuWithTitle:@"" children:actions];
}

- (void)performSingleGalleryOriginAction {
    SPKGalleryFile *file = self.currentItem.galleryFile;
    if (file.hasOpenableProfile && !file.hasOpenableOriginalMedia) {
        [self openProfileForCurrentGalleryItem];
        return;
    }
    if (file.hasOpenableOriginalMedia && !file.hasOpenableProfile) {
        [self openOriginalPostForCurrentGalleryItem];
    }
}

#pragma mark - Trim

- (void)trimCurrentItem {
    SPKMediaItem *item = [self currentItem];
    BOOL isAudio = (item.mediaType == SPKMediaItemTypeAudio);
    if (!item || (item.mediaType != SPKMediaItemTypeVideo && !isAudio)) {
        return;
    }
    NSURL *url = item.resolvedFileURL ?: item.fileURL;
    BOOL fromGallery = (item.galleryFile != nil);

    // The editor shows this file, but saves from the quality chosen in the settings.
    if (!fromGallery && !isAudio && item.sourceMediaObject && item.fileURL && !item.fileURL.isFileURL) {
        [[self currentVideoViewController] pause];
        [SPKTrimEntry beginTrimAndSaveForMediaObject:item.sourceMediaObject
                                            photoURL:nil
                                            videoURL:item.fileURL
                                        localFileURL:url
                                      localSourceURL:item.fileURL
                                            metadata:[self metadataForCurrentItem]
                                           presenter:self];
        return;
    }

    if (!url || ![[NSFileManager defaultManager] fileExistsAtPath:url.path]) {
        SPKNotify(@"spk.trim.preview", @"Cannot trim",
                  @"The media file is unavailable.", @"error_filled",
                  SPKNotificationToneError);
        return;
    }
    // Pauses while the editor is open.
    [[self currentVideoViewController] suspendPlayback];

    SPKTrimConfiguration *config = isAudio
                                       ? [SPKTrimConfiguration configurationWithAudioURL:url]
                                       : [SPKTrimConfiguration configurationWithVideoURL:url];

    // From the Gallery: replace or copy, asked at the end. Elsewhere: the place is chosen in
    // the editor.
    if (!fromGallery) {
        NSMutableArray<SPKTrimDoneOption *> *options = [NSMutableArray array];
        // A sound goes to Files, since Photos refuses it.
        if (isAudio) {
            [options addObject:[SPKTrimDoneOption optionWithTitle:@"Save audio to Files" identifier:@"files" iconName:@"audio_download"]];
            [options addObject:[SPKTrimDoneOption optionWithTitle:@"Share audio" identifier:@"share" iconName:@"share"]];
            [options addObject:[SPKTrimDoneOption optionWithTitle:@"Copy audio" identifier:@"clipboard" iconName:@"copy"]];
            [options addObject:[SPKTrimDoneOption optionWithTitle:@"Save audio to Gallery" identifier:@"gallery" iconName:@"sparkle_gallery"]];
        } else {
            [options addObject:[SPKTrimDoneOption optionWithTitle:@"Save to Photos" identifier:@"photos" iconName:@"download"]];
            [options addObject:[SPKTrimDoneOption optionWithTitle:@"Share" identifier:@"share" iconName:@"share"]];
            [options addObject:[SPKTrimDoneOption optionWithTitle:@"Copy" identifier:@"clipboard" iconName:@"copy"]];
            [options addObject:[SPKTrimDoneOption optionWithTitle:@"Save to Gallery" identifier:@"gallery" iconName:@"sparkle_gallery"]];
        }
        config.doneOptions = options;
    }

    __weak typeof(self) weakSelf = self;
    [SPKTrimEditorViewController presentWithConfiguration:config
                                                     from:self
                                               completion:^(SPKTrimResult *result) {
                                                   if (!result) {
                                                       return; // cancelled
                                                   }
                                                   if (fromGallery) {
                                                       [weakSelf saveTrimResultToGallery:result fromItem:item];
                                                   } else {
                                                       [SPKTrimSaveCoordinator routeResult:result
                                                                             toDestination:(result.destinationTag ?: @"gallery")
                                                                                           metadata:item.galleryMetadata
                                                                                 presenter:weakSelf
                                                                              existingPill:nil
                                                                                completion:nil];
                                                   }
                                               }];
}

#pragma mark - Edit (photo)

- (void)editCurrentItem {
    SPKMediaItem *item = [self currentItem];
    if (!item || item.mediaType != SPKMediaItemTypeImage) {
        return;
    }

    BOOL fromGallery = (item.galleryFile != nil);

    // From the disk in the Gallery, else the photo on screen, else downloaded.
    UIImage *source = nil;
    if (fromGallery) {
        NSURL *url = [item.galleryFile fileURL];
        source = url ? [UIImage imageWithContentsOfFile:url.path] : nil;
    } else {
        // Already downloaded.
        source = item.image;
        if (!source) {
            NSURL *cached = [[SPKMediaCacheManager sharedManager] bestAvailableFileURLForItem:item];
            NSURL *url = cached ?: item.resolvedFileURL ?
                                                        : item.fileURL;
            if (url.isFileURL)
                source = [UIImage imageWithContentsOfFile:url.path];
        }
    }

    // The quality chosen in the settings.
    if (!fromGallery && item.sourceMediaObject && item.fileURL && !item.fileURL.isFileURL) {
        __weak typeof(self) weakSelf = self;
        if ([self beginFetching4KCandidatesForItem:item
                                        identifier:kSPKActionEditSave
                                             retry:^{
                                                 [weakSelf editCurrentItem];
                                             }]) {
            return;
        }
        [SPKPhotoEditEntry beginEditAndSaveForMediaObject:item.sourceMediaObject
                                                 photoURL:item.fileURL
                                           displayedImage:source
                                                 metadata:item.galleryMetadata
                                                presenter:self];
        return;
    }

    if (!source) {
        if (!fromGallery) {
            [SPKPhotoEditEntry beginEditAndSaveForMediaObject:item.sourceMediaObject
                                                     photoURL:(item.resolvedFileURL ?: item.fileURL)
                                                              metadata:item.galleryMetadata
                                                    presenter:self];
            return;
        }
        SPKNotify(@"spk.photoedit.load", @"Cannot edit",
                  @"The image file is unavailable.", @"error_filled",
                  SPKNotificationToneError);
        return;
    }

    __weak typeof(self) weakSelf = self;
    if (fromGallery) {
        // In the Gallery: replace or copy.
        [SPKPhotoEditorViewController presentWithSourceImage:source
                                               configuration:[SPKPhotoEditorConfiguration freeformConfiguration]
                                                        from:self
                                                  completion:^(UIImage *edited) {
                                                      if (!edited)
                                                          return;
                                                      [SPKTrimSaveCoordinator saveEditedImage:edited
                                                                                   originFile:item.galleryFile
                                                                               fallbackSource:(SPKGallerySource)item.gallerySaveSource
                                                                                   folderPath:nil
                                                                                    presenter:weakSelf
                                                                                   completion:^(BOOL didChange) {
                                                                                       // Shows the new photo.
                                                                                       if (didChange)
                                                                                           [weakSelf refreshDisplayedImageForItem:item];
                                                                                   }];
                                                  }];
        return;
    }

    // Elsewhere: the place is chosen in the editor.
    SPKPhotoEditorConfiguration *config = [SPKPhotoEditorConfiguration freeformConfiguration];
    config.doneOptions = @[
        [SPKPhotoEditorDoneOption optionWithTitle:@"Save to Photos"
                                       identifier:@"photos"
                                         iconName:@"download"],
        [SPKPhotoEditorDoneOption optionWithTitle:@"Share"
                                       identifier:@"share"
                                         iconName:@"share"],
        [SPKPhotoEditorDoneOption optionWithTitle:@"Copy"
                                       identifier:@"clipboard"
                                         iconName:@"copy"],
        [SPKPhotoEditorDoneOption optionWithTitle:@"Save to Gallery"
                                       identifier:@"gallery"
                                         iconName:@"sparkle_gallery"],
    ];
    [SPKPhotoEditorViewController presentWithSourceImage:source
                                           configuration:config
                                                    from:self
                                   destinationCompletion:^(UIImage *edited, NSString *destinationTag) {
                                       if (!edited)
                                           return;
                                       [SPKTrimSaveCoordinator routeEditedImage:edited
                                                                  toDestination:(destinationTag ?: @"gallery")
                                                                                metadata:item.galleryMetadata
                                                                      presenter:weakSelf
                                                                     completion:nil];
                                   }];
}

// Reads the photo again from the disk.
- (void)refreshDisplayedImageForItem:(SPKMediaItem *)item {
    if (!item)
        return;
    NSURL *url = item.galleryFile ? [item.galleryFile fileURL] : (item.resolvedFileURL ?: item.fileURL);
    UIImage *fresh = url ? [UIImage imageWithContentsOfFile:url.path] : nil;
    if (!fresh)
        return;
    [self syncItemFileURLToGalleryFile:item];
    item.image = fresh;
    UIViewController *currentVC = self.pageViewController.viewControllers.firstObject;
    if ([currentVC isKindOfClass:[SPKFullScreenImageViewController class]] &&
        ((SPKFullScreenImageViewController *)currentVC).mediaItem == item) {
        [(SPKFullScreenImageViewController *)currentVC preloadContent];
    }
}

- (void)saveTrimResultToGallery:(SPKTrimResult *)result
                       fromItem:(SPKMediaItem *)item {
    // In the Gallery, the original can be replaced.
    __weak typeof(self) weakSelf = self;
    [SPKTrimSaveCoordinator saveResult:result
                            originFile:item.galleryFile
                        fallbackSource:(SPKGallerySource)item.gallerySaveSource
                            folderPath:nil
                             presenter:self
                            completion:^(BOOL didChange) {
                                // The file has another name now.
                                if (didChange) {
                                    [weakSelf syncItemFileURLToGalleryFile:item];
                                    [weakSelf refreshDisplayedVideoForItem:item];
                                }
                            }];
}

// Loads the new video.
- (void)refreshDisplayedVideoForItem:(SPKMediaItem *)item {
    if (!item.galleryFile)
        return;
    NSURL *url = [item.galleryFile fileURL];
    if (!url)
        return;
    SPKFullScreenVideoViewController *videoVC = [self currentVideoViewController];
    if (videoVC && videoVC.mediaItem == item) {
        [videoVC reloadWithFileURL:url];
    }
}

// The file has another name now.
- (void)syncItemFileURLToGalleryFile:(SPKMediaItem *)item {
    if (!item.galleryFile)
        return;
    NSURL *url = [item.galleryFile fileURL];
    if (!url)
        return;
    item.fileURL = url;
    item.resolvedFileURL = nil;
}

- (void)updateGalleryOriginButton {
    if (!_galleryOriginItem)
        return;

    SPKGalleryFile *file = self.currentItem.galleryFile;
    BOOL hasOriginal = file.hasOpenableOriginalMedia;
    BOOL hasProfile = file.hasOpenableProfile;
    NSInteger actionCount = (hasOriginal ? 1 : 0) + (hasProfile ? 1 : 0);

    _galleryOriginItemVisible = (file != nil);
    _galleryOriginItem.target = nil;
    _galleryOriginItem.action = nil;

    // Nothing can be opened.
    if (actionCount <= 0) {
        _galleryOriginItemVisible = NO;
        _galleryOriginItem.menu = nil;
        [self rebuildBottomToolbarItems];
        return;
    }

    _galleryOriginItem.enabled = YES;

    if (actionCount == 1) {
        NSString *resourceName = hasProfile ? @"user_circle" : @"external_link";
        NSString *label = hasProfile ? @"Open profile" : [self.currentItem.galleryFile openOriginalActionTitle];
        _galleryOriginItem.image = SPKMediaChromeBottomBarIcon(resourceName);
        _galleryOriginItem.accessibilityLabel = label;
        _galleryOriginItem.menu = nil;
        _galleryOriginItem.target = self;
        _galleryOriginItem.action = @selector(performSingleGalleryOriginAction);
        [self rebuildBottomToolbarItems];
        return;
    }

    _galleryOriginItem.image = SPKMediaChromeBottomBarIcon(@"more");
    _galleryOriginItem.accessibilityLabel = @"More";
    _galleryOriginItem.menu = [self galleryOriginMenuForCurrentItem];
    [self rebuildBottomToolbarItems];
}

#pragma mark - Toolbar Toggle

- (void)toggleToolbar {
    _isToolbarVisible = !_isToolbarVisible;
    UINavigationController *navigationController = self.navigationController;
    BOOL visible = _isToolbarVisible;

    navigationController.navigationBar.userInteractionEnabled = visible;
    navigationController.toolbar.userInteractionEnabled = visible;
    [self updateCurrentVideoPlayerControlInsetsAnimated:YES];

    // Uses the whole screen without the bars, together with them.
    self.chromeToggleInProgress = YES;
    self.currentContentInsets =
        visible ? self.mediaContentBarInsets : UIEdgeInsetsZero;

    // iOS moves the bars itself, which works on every version.
    navigationController.navigationBar.alpha = 1.0;
    navigationController.toolbar.alpha = 1.0;
    [navigationController setNavigationBarHidden:!visible animated:YES];
    // Without buttons.
    [navigationController setToolbarHidden:(_previewOnly ? YES : !visible) animated:YES];

    [UIView animateWithDuration:UINavigationControllerHideShowBarDuration
        delay:0.0
        options:UIViewAnimationOptionCurveEaseInOut |
                UIViewAnimationOptionBeginFromCurrentState
        animations:^{
            [self setNeedsStatusBarAppearanceUpdate];
            [navigationController setNeedsStatusBarAppearanceUpdate];
            self.infoOverlay.alpha =
                (visible && !self.liveTextHighlightActive) ? 1.0 : 0.0;
            for (UIViewController *controller in self.pageViewController
                     .viewControllers) {
                [self applyMediaContentBarInsetsToController:controller];
            }
        }
        completion:^(__unused BOOL finished) {
            self.chromeToggleInProgress = NO;
            [self updateCurrentVideoPlayerControlInsetsAnimated:NO];
        }];
}

#pragma mark - Current Item

- (SPKMediaItem *)currentItem {
    return [self itemAtIndex:_currentIndex];
}

- (NSURL *)currentFileURL {
    SPKMediaItem *item = [self currentItem];
    NSURL *bestURL =
        [[SPKMediaCacheManager sharedManager] bestAvailableFileURLForItem:item];
    return bestURL ?: item.fileURL;
}

- (NSURL *)currentOperationURL {
    SPKMediaItem *item = [self currentItem];
    if (item.fileURL && !item.fileURL.isFileURL) {
        return item.fileURL;
    }
    return [self currentFileURL];
}

- (SPKGallerySaveMetadata *)metadataForMediaItem:(SPKMediaItem *)item {
    if (item.galleryMetadata) {
        if (item.sourceMediaObject && !item.galleryMetadata.importPostedDate) {
            NSString *preservedURL = [item.galleryMetadata.sourceMediaURLString copy];
            [SPKGalleryOriginController populateMetadata:item.galleryMetadata
                                               fromMedia:item.sourceMediaObject];
            if (preservedURL.length > 0 && [preservedURL containsString:@"img_index"]) {
                item.galleryMetadata.sourceMediaURLString = preservedURL;
            }
        }
        return item.galleryMetadata;
    }

    if (item.title.length == 0 && item.gallerySaveSource < 0) {
        return nil;
    }

    SPKGallerySaveMetadata *meta = [[SPKGallerySaveMetadata alloc] init];
    SPKGallerySource fallbackSource =
        SPKGallerySourceForPlaybackSource(self.playbackSource);
    meta.source = item.gallerySaveSource >= 0 ? (int16_t)item.gallerySaveSource
                                              : (int16_t)fallbackSource;
    if (item.title.length > 0) {
        meta.sourceUsername = item.title;
    }
    if (item.sourceMediaObject) {
        [SPKGalleryOriginController populateMetadata:meta
                                           fromMedia:item.sourceMediaObject];
    }
    return meta;
}

static SPKAudioSource SPKAudioSourceForGallerySource(SPKGallerySource source) {
    switch (source) {
    case SPKGallerySourceFeed:
        return SPKAudioSourceFeed;
    case SPKGallerySourceReels:
        return SPKAudioSourceReels;
    case SPKGallerySourceStories:
        return SPKAudioSourceStories;
    case SPKGallerySourceDMs:
        return SPKAudioSourceDMs;
    case SPKGallerySourceAudioPage:
        return SPKAudioSourceAudioPage;
    default:
        return SPKAudioSourceOther;
    }
}

// A sound is saved as a sound. NO for anything else.
- (BOOL)performAudioActionForCurrentItem:(SPKAudioAction)action identifier:(NSString *)identifier {
    SPKMediaItem *item = [self currentItem];
    if (item.mediaType != SPKMediaItemTypeAudio)
        return NO;
    NSURL *url = [self currentOperationURL];
    if (!url)
        return YES;
    SPKGallerySaveMetadata *meta = [self metadataForCurrentItem];
    SPKGallerySource gallerySource = meta ? (SPKGallerySource)meta.source : SPKGallerySourceForPlaybackSource(self.playbackSource);
    SPKAudioItem *audio = [SPKAudioItem itemWithURL:url source:SPKAudioSourceForGallerySource(gallerySource)];
    audio.artist = meta.sourceUsername;
    audio.title = meta.customName ?: item.galleryFile.customName;
    audio.mediaIdentifier = meta.sourceMediaPK;
    [SPKAudioDownloadCoordinator performAction:action
                                          item:audio
                                     presenter:self
                                    sourceView:[self bottomBarAnchorView]
                                      metadata:meta
                        notificationIdentifier:identifier];
    return YES;
}

// For a sound, instead of Photos.
- (void)saveAudioToFiles {
    [self performAudioActionForCurrentItem:SPKAudioActionSaveToFiles identifier:kSPKNotificationDownloadAudio];
}

// Copies the sound. It must be on the phone.
- (BOOL)copyAudioForCurrentItem {
    SPKMediaItem *item = [self currentItem];
    if (item.mediaType != SPKMediaItemTypeAudio)
        return NO;
    NSURL *url = [self currentFileURL];
    NSData *data = url.isFileURL ? [NSData dataWithContentsOfURL:url options:NSDataReadingMappedIfSafe error:nil] : nil;
    if (!data) {
        SPKNotify(kSPKNotificationMediaPreviewCopy, @"Could not copy the audio.", nil,
                  @"error_filled", SPKNotificationToneError);
        return YES;
    }
    UTType *type = [UTType typeWithFilenameExtension:url.pathExtension.lowercaseString];
    // A video file can hold only a sound.
    if (!type || ![type conformsToType:UTTypeAudio])
        type = UTTypeMPEG4Audio;
    [UIPasteboard generalPasteboard].items = @[ @{type.identifier : data} ];
    SPKNotify(kSPKNotificationMediaPreviewCopy, @"Copied audio to clipboard", nil,
              @"circle_check_filled", SPKNotificationToneSuccess);
    return YES;
}

- (SPKGallerySaveMetadata *)metadataForCurrentItem {
    return [self metadataForMediaItem:[self currentItem]];
}

// The download deletes its own temporary file.
- (void)saveLocalFileURLToPhotos:(NSURL *)fileURL {
    if (!fileURL)
        return;

    SPKMediaItem *item = [self currentItem];
    SPKGallerySaveMetadata *meta = [self metadataForCurrentItem];
    NSString *ext =
        fileURL.pathExtension.length
            ? fileURL.pathExtension
            : (item.mediaType == SPKMediaItemTypeVideo ? @"mp4" : @"jpg");
    [SPKDownloadHelpers
        submitLocalFileURL:fileURL
                 extension:ext
               destination:SPKDownloadDestinationPhotos
                  metadata:meta
            notificationID:kSPKNotificationMediaPreviewSavePhotos
                 presenter:self
                anchorView:[self bottomBarAnchorView]
             sourceSurface:SPKDownloadSurfaceForPlaybackSource(
                               self.playbackSource)];
}

#pragma mark - Playback Suppression

- (BOOL)shouldUseLifecycleSuppressingPresentation {
    if (self.isFromGallery) {
        return YES;
    }

    switch (self.playbackSource) {
    case SPKFullScreenPlaybackSourceFeed:
    case SPKFullScreenPlaybackSourceReels:
    case SPKFullScreenPlaybackSourceProfile:
    case SPKFullScreenPlaybackSourceStories:
    case SPKFullScreenPlaybackSourceDirect:
    case SPKFullScreenPlaybackSourceInstants:
        return YES;
    case SPKFullScreenPlaybackSourceUnknown:
    default:
        return NO;
    }
}

- (BOOL)shouldUseExplicitPlaybackCallbacks {
    switch (self.playbackSource) {
    case SPKFullScreenPlaybackSourceStories:
    case SPKFullScreenPlaybackSourceDirect:
    case SPKFullScreenPlaybackSourceInstants:
        return YES;
    case SPKFullScreenPlaybackSourceFeed:
    case SPKFullScreenPlaybackSourceReels:
    case SPKFullScreenPlaybackSourceProfile:
    case SPKFullScreenPlaybackSourceUnknown:
    default:
        return NO;
    }
}

- (void)beginPreviewPlaybackSuppressionIfNeeded {
    if ([self shouldUseExplicitPlaybackCallbacks] && self.pausePlaybackBlock &&
        !self.explicitPlaybackPauseActive) {
        self.pausePlaybackBlock();
        self.explicitPlaybackPauseActive = YES;
    }
}

- (void)restorePreviewPlaybackIfNeeded {
    if (self.explicitPlaybackPauseActive && self.resumePlaybackBlock) {
        self.resumePlaybackBlock();
    }
    self.explicitPlaybackPauseActive = NO;
}

#pragma mark - Actions

- (void)closeTapped {
    UIViewController *dismissTarget = self.navigationController ?: self;
    [dismissTarget
        dismissViewControllerAnimated:YES
                           completion:^{
                               [self cleanupAll];
                               dispatch_async(dispatch_get_main_queue(), ^{
                                   [self restorePreviewPlaybackIfNeeded];
                               });
                               if ([self.delegate
                                       respondsToSelector:@selector(fullScreenMediaPlayerDidDismiss)]) {
                                   [self.delegate fullScreenMediaPlayerDidDismiss];
                               }
                           }];
}

- (void)favoriteTapped {
    SPKMediaItem *item = [self currentItem];
    if (!item.galleryFile)
        return;

    item.galleryFile.isFavorite = !item.galleryFile.isFavorite;
    [[SPKGalleryCoreDataStack shared] saveContext];
    [self updateFavoriteButton];

    UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc]
        initWithStyle:UIImpactFeedbackStyleLight];
    [haptic impactOccurred];
}

// Never from the Gallery, which has its own selection.
- (NSArray<SPKDownloadItemRequest *> *)bulkDownloadItemsForPreview {
    NSMutableArray<SPKDownloadItemRequest *> *items = [NSMutableArray array];
    NSInteger index = 0;
    for (SPKMediaItem *mediaItem in self.items) {
        SPKDownloadMediaKind kind = (mediaItem.mediaType == SPKMediaItemTypeVideo)
                                        ? SPKDownloadMediaKindVideo
                                        : SPKDownloadMediaKindImage;
        SPKGallerySaveMetadata *metadata = [self metadataForMediaItem:mediaItem];
        if (mediaItem.image && !mediaItem.fileURL) {
            NSString *staged =
                [SPKDownloadHelpers stageImageForDownload:mediaItem.image];
            if (staged) {
                SPKDownloadItemRequest *req = [SPKDownloadItemRequest
                    itemWithLocalPath:staged
                            mediaKind:SPKDownloadMediaKindImage];
                req.preferredFileExtension = @"png";
                req.metadata = metadata;
                req.index = index;
                req.expectedFilenameStem = [[SPKDownloadHelpers
                    preferredFilenameForURL:[NSURL fileURLWithPath:staged]
                                  mediaKind:SPKDownloadMediaKindImage
                                   metadata:metadata]
                    stringByDeletingPathExtension];
                [items addObject:req];
            }
            index++;
            continue;
        }
        NSURL *resolvedURL = [[SPKMediaCacheManager sharedManager]
                                 bestAvailableFileURLForItem:mediaItem]
                                 ?: mediaItem.fileURL;
        if (!resolvedURL) {
            index++;
            continue;
        }
        NSString *extension =
            resolvedURL.pathExtension.length > 0
                ? resolvedURL.pathExtension
                : (kind == SPKDownloadMediaKindVideo ? @"mp4" : @"jpg");
        SPKDownloadItemRequest *req =
            resolvedURL.isFileURL
                ? [SPKDownloadItemRequest itemWithLocalPath:resolvedURL.path
                                                  mediaKind:kind]
                : [SPKDownloadItemRequest itemWithRemoteURL:resolvedURL
                                                  mediaKind:kind];
        req.preferredFileExtension = extension;
        req.metadata = metadata;
        req.index = index;
        req.linkString = [self downloadLinkStringForItem:mediaItem]
                             ?: resolvedURL.absoluteString;
        req.expectedFilenameStem = [[SPKDownloadHelpers
            preferredFilenameForURL:resolvedURL
                          mediaKind:kind
                           metadata:metadata]
            stringByDeletingPathExtension];
        [items addObject:req];
        index++;
    }
    return items;
}

// The link for the chosen quality. A file or a sound is copied as it is.
- (nullable NSString *)downloadLinkStringForItem:(SPKMediaItem *)item {
    NSURL *fileURL = item.fileURL;
    BOOL isImage = item.mediaType == SPKMediaItemTypeImage;
    BOOL isVideo = item.mediaType == SPKMediaItemTypeVideo;
    if (item.sourceMediaObject && fileURL && !fileURL.isFileURL && (isImage || isVideo)) {
        NSURL *linkURL = [SPKMediaQualityManager downloadLinkURLForMediaObject:item.sourceMediaObject
                                                                      photoURL:isImage ? fileURL : nil
                                                                      videoURL:isVideo ? fileURL : nil
                                                          photoQualityOverride:nil];
        if (linkURL.absoluteString.length > 0)
            return linkURL.absoluteString;
    }
    NSString *linkString = fileURL.absoluteString;
    if (linkString.length == 0) {
        linkString = [[SPKMediaCacheManager sharedManager] bestAvailableFileURLForItem:item].absoluteString;
    }
    return linkString.length > 0 ? linkString : nil;
}

- (NSArray<NSString *> *)bulkDownloadLinksForPreview {
    NSMutableOrderedSet<NSString *> *links = [NSMutableOrderedSet orderedSet];
    for (SPKMediaItem *item in self.items) {
        NSString *linkString = [self downloadLinkStringForItem:item];
        if (linkString.length > 0) {
            [links addObject:linkString];
        }
    }
    return links.array;
}

- (void)copyAllDownloadLinks {
    __weak typeof(self) weakSelf = self;
    if ([self beginFetching4KCandidatesForItem:[self currentItem]
                                    identifier:kSPKActionCopyDownloadLink
                                         retry:^{
                                             [weakSelf copyAllDownloadLinks];
                                         }]) {
        return;
    }
    [self copyDownloadLinks:[self bulkDownloadLinksForPreview]];
}

- (void)copyDownloadLinksForItems:(NSArray<SPKDownloadItemRequest *> *)items {
    NSMutableOrderedSet<NSString *> *links = [NSMutableOrderedSet orderedSet];
    for (SPKDownloadItemRequest *req in items) {
        if (req.linkString.length > 0) {
            [links addObject:req.linkString];
        }
    }
    [self copyDownloadLinks:links.array];
}

- (void)copyDownloadLinks:(NSArray<NSString *> *)links {
    [[SPKNotificationCenter shared] dismissTransientProgressPill];
    if (links.count == 0) {
        SPKNotify(kSPKActionCopyDownloadLink, @"No links available", nil,
                  @"error_filled", SPKNotificationToneError);
        return;
    }

    [UIPasteboard generalPasteboard].string =
        [links componentsJoinedByString:@"\n"];
    BOOL plural = links.count > 1;
    SPKNotify(
        kSPKActionCopyDownloadLink,
        SPKCopiedDownloadURLTitleForPlaybackSource(self.playbackSource, plural),
        plural ? [NSString stringWithFormat:@"%lu items", (unsigned long)links.count] : nil,
        @"circle_check_filled", SPKNotificationToneSuccess);
}

- (void)copyDownloadURLForCurrentItem {
    SPKMediaItem *item = [self currentItem];
    __weak typeof(self) weakSelf = self;
    if ([self beginFetching4KCandidatesForItem:item
                                    identifier:kSPKActionCopyDownloadLink
                                         retry:^{
                                             [weakSelf copyDownloadURLForCurrentItem];
                                         }]) {
        return;
    }
    NSURL *fileURL = item.fileURL;
    BOOL isImage = item.mediaType == SPKMediaItemTypeImage;
    BOOL isVideo = item.mediaType == SPKMediaItemTypeVideo;
    if (item.sourceMediaObject && fileURL && !fileURL.isFileURL && (isImage || isVideo)) {
        [[SPKNotificationCenter shared] dismissTransientProgressPill];
        [SPKMediaQualityManager resolveDownloadLinkForMediaObject:item.sourceMediaObject
                                                         photoURL:isImage ? fileURL : nil
                                                         videoURL:isVideo ? fileURL : nil
                                                        presenter:self
                                                       sourceView:[self bottomBarAnchorView]
                                                       completion:^(NSURL *url) {
                                                           NSString *linkString = url.absoluteString;
                                                           [weakSelf copyDownloadLinks:linkString.length > 0 ? @[ linkString ] : @[]];
                                                       }];
        return;
    }
    NSString *linkString = [self downloadLinkStringForItem:item];
    [self copyDownloadLinks:linkString.length > 0 ? @[ linkString ] : @[]];
}

// Saves several items with the usual quality options. NO for files.
- (BOOL)performNativeBulkIdentifier:(NSString *)identifier
                       forBulkItems:(NSArray<SPKDownloadItemRequest *> *)bulkItems
                      sourceSurface:(SPKDownloadSourceSurface)surface {
    if (_isFromGallery || bulkItems.count == 0)
        return NO;
    NSMutableArray *mediaObjects = [NSMutableArray arrayWithCapacity:bulkItems.count];
    id parentMedia = nil;
    NSString *username = nil;
    for (SPKDownloadItemRequest *req in bulkItems) {
        SPKMediaItem *mediaItem = [self itemAtIndex:req.index];
        if (!mediaItem.sourceMediaObject)
            return NO;
        [mediaObjects addObject:mediaItem.sourceMediaObject];
        parentMedia = parentMedia ?: mediaItem.parentMediaObject;
        username = username ?: (mediaItem.title.length ? mediaItem.title : mediaItem.galleryMetadata.sourceUsername);
    }
    return SPKPerformBulkDownloadForMediaObjects(mediaObjects,
                                                 SPKActionButtonSourceForPlaybackSource(self.playbackSource),
                                                 username,
                                                 parentMedia,
                                                 identifier,
                                                 self,
                                                 [self bottomBarAnchorView],
                                                 surface);
}

- (UIMenu *)bulkActionsMenu {
    NSArray<SPKDownloadItemRequest *> *bulkItems =
        [self bulkDownloadItemsForPreview];
    if (bulkItems.count < 2)
        return nil;

    SPKActionButtonSource source =
        SPKActionButtonSourceForPlaybackSource(self.playbackSource);
    NSArray<NSString *> *identifiers =
        SPKConfiguredBulkActionIdentifiersForSource(source);
    if (identifiers.count == 0)
        return nil;

    SPKDownloadSourceSurface surface =
        SPKDownloadSurfaceForPlaybackSource(self.playbackSource);
    __weak typeof(self) weakSelf = self;
    NSMutableArray<UIMenuElement *> *children = [NSMutableArray array];
    for (NSString *identifier in identifiers) {
        NSString *title = SPKActionButtonTitleForIdentifier(identifier);
        UIImage *image = SPKActionButtonMenuIconForIdentifier(identifier);
        UIAction *action = [UIAction
            actionWithTitle:title
                      image:image
                 identifier:nil
                    handler:^(__unused UIAction *a) {
                        typeof(self) strongSelf = weakSelf;
                        if (!strongSelf)
                            return;
                        if ([strongSelf performNativeBulkIdentifier:identifier
                                                       forBulkItems:bulkItems
                                                      sourceSurface:surface])
                            return;
                        if (![SPKDownloadHelpers
                                performBulkDownloadIdentifier:identifier
                                                        items:bulkItems
                                                    presenter:strongSelf
                                                   anchorView:[strongSelf
                                                                  bottomBarAnchorView]
                                                sourceSurface:surface]) {
                            if ([identifier
                                    isEqualToString:kSPKActionDownloadAllLinks]) {
                                [strongSelf copyAllDownloadLinks];
                            }
                        }
                    }];
        [children addObject:action];
    }

    // Chooses some of the photos.
    UIAction *selectMediaAction = [UIAction
        actionWithTitle:[NSString stringWithFormat:@"Select media • %lu",
                                                   (unsigned long)bulkItems.count]
                  image:[SPKAssetUtils menuIconNamed:@"carousel"]
             identifier:nil
                handler:^(__unused UIAction *a) {
                    typeof(self) strongSelf = weakSelf;
                    if (strongSelf)
                        [strongSelf presentBulkSelectionForItems:bulkItems
                                                     identifiers:identifiers
                                                   sourceSurface:surface];
                }];
    UIMenu *selectGroup = [UIMenu menuWithTitle:@""
                                          image:nil
                                     identifier:nil
                                        options:UIMenuOptionsDisplayInline
                                       children:@[ selectMediaAction ]];
    UIMenu *destinationGroup = [UIMenu menuWithTitle:@""
                                               image:nil
                                          identifier:nil
                                             options:UIMenuOptionsDisplayInline
                                            children:children];
    return [UIMenu menuWithTitle:@"" children:@[ destinationGroup, selectGroup ]];
}

- (void)presentBulkSelectionForItems:(NSArray<SPKDownloadItemRequest *> *)bulkItems
                         identifiers:(NSArray<NSString *> *)identifiers
                       sourceSurface:(SPKDownloadSourceSurface)surface {
    // The buttons in a fixed order, only those that can be used.
    NSArray<NSString *> *selectMediaOrder = @[
        kSPKActionDownloadAllLibrary, kSPKActionDownloadAllShare,
        kSPKActionDownloadAllClipboard, kSPKActionDownloadAllGallery,
        kSPKActionDownloadAllLinks
    ];
    NSMutableArray<SPKBulkSelectionDestination *> *destinations =
        [NSMutableArray array];
    for (NSString *identifier in selectMediaOrder) {
        if (![identifiers containsObject:identifier])
            continue;
        [destinations
            addObject:[SPKBulkSelectionDestination
                          destinationWithIdentifier:identifier
                                              title:SPKActionButtonTitleForIdentifier(
                                                        identifier)
                                           iconName:SPKActionDescriptorIconName(
                                                        identifier)]];
    }

    NSMutableArray<SPKBulkSelectionItem *> *selectionItems =
        [NSMutableArray array];
    for (SPKDownloadItemRequest *req in bulkItems) {
        BOOL isVideo = (req.mediaKind == SPKDownloadMediaKindVideo);
        SPKMediaItem *mediaItem = [self itemAtIndex:req.index];
        UIImage *thumb = mediaItem.thumbnail ?: mediaItem.image;
        if (thumb) {
            [selectionItems
                addObject:[SPKBulkSelectionItem itemWithThumbnailImage:thumb
                                                               isVideo:isVideo]];
        } else {
            NSURL *thumbURL = mediaItem.resolvedFileURL ?: mediaItem.fileURL;
            [selectionItems
                addObject:[SPKBulkSelectionItem itemWithThumbnailURL:thumbURL
                                                             isVideo:isVideo]];
        }
    }

    __weak typeof(self) weakSelf = self;
    [SPKBulkMediaSelectionViewController
        presentFromViewController:self
                            items:selectionItems
                     destinations:destinations
                       completion:^(NSIndexSet *selectedIndexes,
                                    NSString *destinationIdentifier) {
                           typeof(self) strongSelf = weakSelf;
                           if (!strongSelf || selectedIndexes.count == 0)
                               return;
                           NSArray<SPKDownloadItemRequest *> *selected =
                               [bulkItems objectsAtIndexes:selectedIndexes];
                           if ([strongSelf performNativeBulkIdentifier:destinationIdentifier
                                                          forBulkItems:selected
                                                         sourceSurface:surface])
                               return;
                           if ([SPKDownloadHelpers
                                   performBulkDownloadIdentifier:destinationIdentifier
                                                           items:selected
                                                       presenter:strongSelf
                                                      anchorView:
                                                          [strongSelf
                                                              bottomBarAnchorView]
                                                   sourceSurface:surface]) {
                               return;
                           }
                           if ([destinationIdentifier
                                   isEqualToString:kSPKActionDownloadAllLinks]) {
                               [strongSelf copyDownloadLinksForItems:selected];
                           }
                       }];
}

- (void)saveToPhotos {
    if ([self handleRemoteOperationWithAction:SPKDownloadDestinationPhotos
                           feedbackIdentifier:
                               kSPKNotificationMediaPreviewSavePhotos]) {
        return;
    }

    NSURL *url = [self currentOperationURL];
    SPKMediaItem *item = [self currentItem];
    if (!url && !item.image)
        return;

    if (url.isFileURL) {
        [self saveLocalFileURLToPhotos:url];
        return;
    }

    if (!url && item.image) {
        NSData *jpegData = UIImageJPEGRepresentation(item.image, 0.85);
        if (jpegData) {
            SPKGallerySaveMetadata *meta = [self metadataForCurrentItem];
            NSString *fileName =
                SPKFileNameForMedia([NSURL fileURLWithPath:@"preview.jpg"],
                                    SPKGalleryMediaTypeImage, meta);
            NSURL *tempURL =
                [NSURL fileURLWithPath:[NSTemporaryDirectory()
                                           stringByAppendingPathComponent:fileName]];
            if ([jpegData writeToURL:tempURL atomically:YES]) {
                [self saveLocalFileURLToPhotos:tempURL];
                return;
            }
        }
        return;
    }

    NSString *ext = url.pathExtension;
    if (ext.length == 0)
        ext = item.mediaType == SPKMediaItemTypeVideo ? @"mp4" : @"jpg";

    [SPKDownloadHelpers
           downloadURL:url
             extension:ext
           destination:SPKDownloadDestinationPhotos
              metadata:[self metadataForCurrentItem]
        notificationID:kSPKNotificationMediaPreviewSavePhotos
             presenter:self
         sourceSurface:SPKDownloadSurfaceForPlaybackSource(self.playbackSource)];
}

// The 4K versions are looked for once per post. YES when it has started: `retry` runs again at
// the end.
- (BOOL)beginFetching4KCandidatesForItem:(SPKMediaItem *)item
                              identifier:(NSString *)identifier
                                   retry:(void (^)(void))retry {
    if (item.mediaType != SPKMediaItemTypeImage)
        return NO;
    if (![SPKUtils getBoolPref:@"downloads_fetch_4k_images"])
        return NO;

    // Only when the quality needs them.
    NSString *photoQuality = [SPKUtils getStringPref:@"downloads_photo_quality"] ?: @"high";
    if (![photoQuality isEqualToString:@"max"] && ![photoQuality isEqualToString:@"always_ask"])
        return NO;

    // The post, not the photo of the carousel.
    NSString *mediaPK = [self metadataForCurrentItem].sourceMediaPK;
    if (mediaPK.length == 0)
        return NO;
    if ([SPKMediaQualityManager hasWebPhotoCandidatesFetchedForPK:mediaPK])
        return NO;

    if (identifier.length > 0 && SPKActionShowsCandidateFetchPill(identifier)) {
        [[SPKNotificationCenter shared] beginTransientProgressWithTitle:@"Fetching 4K candidates..."
                                                               onCancel:nil];
    }
    [SPKInstagramAPI fetchWebMediaInfoForPK:mediaPK
                                 completion:^(NSDictionary *response, NSError *error) {
                                     [SPKMediaQualityManager markWebPhotoCandidatesFetchedForPK:mediaPK];
                                     if (response) {
                                         [SPKMediaQualityManager cacheWebCandidatesFromResponse:response];
                                     }
                                     dispatch_async(dispatch_get_main_queue(), ^{
                                         if (retry)
                                             retry();
                                     });
                                 }];
    return YES;
}

- (BOOL)handleRemoteOperationWithAction:(SPKDownloadDestination)destination
                     feedbackIdentifier:(NSString *)feedbackIdentifier {
    SPKMediaItem *item = [self currentItem];
    NSURL *url = [self currentOperationURL];
    if (!item.sourceMediaObject || !item.fileURL || item.fileURL.isFileURL) {
        return NO;
    }

    __weak typeof(self) weakSelf = self;
    if ([self beginFetching4KCandidatesForItem:item
                                    identifier:feedbackIdentifier
                                         retry:^{
                                             [weakSelf handleRemoteOperationWithAction:destination
                                                                    feedbackIdentifier:feedbackIdentifier];
                                         }]) {
        return YES;
    }

    NSURL *sourceURL = item.fileURL ?: url;
    NSURL *photoURL = item.mediaType == SPKMediaItemTypeImage ? sourceURL : nil;
    NSURL *videoURL = item.mediaType == SPKMediaItemTypeVideo ? sourceURL : nil;
    BOOL showProgress = SPKNotificationIsEnabled(feedbackIdentifier);
    return [SPKMediaQualityManager
        handleDownloadDestination:destination
                       identifier:feedbackIdentifier
                        presenter:self
                       sourceView:[self bottomBarAnchorView]
                      mediaObject:item.sourceMediaObject
                         photoURL:photoURL
                         videoURL:videoURL
                  galleryMetadata:[self metadataForCurrentItem]
                     showProgress:showProgress
                    sourceSurface:SPKDownloadSurfaceForPlaybackSource(
                                      self.playbackSource)];
}

- (BOOL)handleRemoteCopyOperation {
    SPKMediaItem *item = [self currentItem];
    if (!item.sourceMediaObject || !item.fileURL || item.fileURL.isFileURL) {
        return NO;
    }

    __weak typeof(self) weakSelf = self;
    if ([self beginFetching4KCandidatesForItem:item
                                    identifier:kSPKNotificationMediaPreviewCopy
                                         retry:^{
                                             [weakSelf handleRemoteCopyOperation];
                                         }]) {
        return YES;
    }

    NSURL *sourceURL = item.fileURL;
    BOOL showProgress =
        SPKNotificationIsEnabled(kSPKNotificationMediaPreviewCopy);
    return [SPKMediaQualityManager
        handleCopyActionWithIdentifier:kSPKNotificationMediaPreviewCopy
                             presenter:self
                            sourceView:[self bottomBarAnchorView]
                           mediaObject:item.sourceMediaObject
                              photoURL:(item.mediaType == SPKMediaItemTypeImage
                                            ? sourceURL
                                            : nil)
                              videoURL:(item.mediaType == SPKMediaItemTypeVideo
                                            ? sourceURL
                                            : nil)
                       galleryMetadata:[self metadataForCurrentItem]
                          showProgress:showProgress
                         sourceSurface:SPKDownloadSurfaceForPlaybackSource(
                                           self.playbackSource)];
}

- (void)saveToGallery {
    if ([self performAudioActionForCurrentItem:SPKAudioActionSaveToGallery identifier:kSPKNotificationMediaPreviewSaveGallery]) {
        return;
    }
    if ([self handleRemoteOperationWithAction:SPKDownloadDestinationGallery
                           feedbackIdentifier:
                               kSPKNotificationMediaPreviewSaveGallery]) {
        return;
    }

    NSURL *targetURL = [self currentOperationURL];
    SPKMediaItem *item = [self currentItem];

    if (!targetURL && !item.image) {
        SPKNotify(kSPKNotificationMediaPreviewSaveGallery, @"No media to save", nil,
                  @"media", SPKNotificationToneError);
        return;
    }

    SPKGalleryMediaType galleryType =
        (item.mediaType == SPKMediaItemTypeVideo && targetURL)
            ? SPKGalleryMediaTypeVideo
            : SPKGalleryMediaTypeImage;

    if (targetURL.isFileURL &&
        [[NSFileManager defaultManager] fileExistsAtPath:targetURL.path]) {
        [self gallerySaveLocalFile:targetURL mediaType:galleryType];
        return;
    } else if (!targetURL && item.image) {
        NSData *jpegData = UIImageJPEGRepresentation(item.image, 0.85);
        if (jpegData) {
            NSString *tempPath = [NSTemporaryDirectory()
                stringByAppendingPathComponent:
                    [[NSUUID UUID].UUIDString stringByAppendingPathExtension:@"jpg"]];
            NSURL *tempURL = [NSURL fileURLWithPath:tempPath];
            [jpegData writeToURL:tempURL atomically:YES];
            // The download deletes its own temporary file.
            [self gallerySaveLocalFile:tempURL mediaType:SPKGalleryMediaTypeImage];
            return;
        }
    }

    NSString *ext = targetURL.pathExtension;
    if (ext.length == 0)
        ext = galleryType == SPKGalleryMediaTypeVideo ? @"mp4" : @"jpg";

    SPKGallerySaveMetadata *meta = [self metadataForCurrentItem];

    [SPKDownloadHelpers
           downloadURL:targetURL
             extension:ext
           destination:SPKDownloadDestinationGallery
              metadata:meta
        notificationID:kSPKNotificationMediaPreviewSaveGallery
             presenter:self
         sourceSurface:SPKDownloadSurfaceForPlaybackSource(self.playbackSource)];
}

- (void)gallerySaveLocalFile:(NSURL *)localURL
                   mediaType:(SPKGalleryMediaType)galleryType {
    SPKGallerySaveMetadata *meta = [self metadataForCurrentItem];
    NSString *ext =
        localURL.pathExtension.length
            ? localURL.pathExtension
            : (galleryType == SPKGalleryMediaTypeVideo ? @"mp4" : @"jpg");
    [SPKDownloadHelpers
        submitLocalFileURL:localURL
                 extension:ext
               destination:SPKDownloadDestinationGallery
                  metadata:meta
            notificationID:kSPKNotificationMediaPreviewSaveGallery
                 presenter:self
                anchorView:[self bottomBarAnchorView]
             sourceSurface:SPKDownloadSurfaceForPlaybackSource(
                               self.playbackSource)];
}

- (void)shareMedia {
    if ([self performAudioActionForCurrentItem:SPKAudioActionShare identifier:kSPKNotificationMediaPreviewShare]) {
        return;
    }
    if ([self
            handleRemoteOperationWithAction:SPKDownloadDestinationShare
                         feedbackIdentifier:kSPKNotificationMediaPreviewShare]) {
        return;
    }

    NSURL *url = [self currentOperationURL];
    SPKMediaItem *item = [self currentItem];
    if (!url && !item.image)
        return;

    if (url.isFileURL || (!url && item.image)) {
        id activityItem = url;
        SPKGallerySaveMetadata *meta = [self metadataForCurrentItem];
        if (url.isFileURL) {
            SPKGalleryMediaType mediaType = (item.mediaType == SPKMediaItemTypeVideo)
                                                ? SPKGalleryMediaTypeVideo
                                                : SPKGalleryMediaTypeImage;
            NSString *fileName = SPKFileNameForMedia(url, mediaType, meta);
            if (![url.lastPathComponent isEqualToString:fileName]) {
                NSURL *targetURL = [NSURL
                    fileURLWithPath:[NSTemporaryDirectory()
                                        stringByAppendingPathComponent:fileName]];
                [[NSFileManager defaultManager] removeItemAtURL:targetURL error:nil];
                if ([[NSFileManager defaultManager] copyItemAtURL:url
                                                            toURL:targetURL
                                                            error:nil]) {
                    activityItem = targetURL;
                }
            }
        } else if (item.image) {
            NSData *jpegData = UIImageJPEGRepresentation(item.image, 0.85);
            NSString *fileName =
                SPKFileNameForMedia([NSURL fileURLWithPath:@"preview.jpg"],
                                    SPKGalleryMediaTypeImage, meta);
            NSURL *targetURL =
                [NSURL fileURLWithPath:[NSTemporaryDirectory()
                                           stringByAppendingPathComponent:fileName]];
            [[NSFileManager defaultManager] removeItemAtURL:targetURL error:nil];
            if (jpegData && [jpegData writeToURL:targetURL atomically:YES]) {
                activityItem = targetURL;
            } else {
                activityItem = item.image;
            }
        }
        SPKNotify(kSPKNotificationMediaPreviewShare, @"Opened share sheet", nil,
                  @"share", SPKNotificationToneInfo);
        UIActivityViewController *acVC = [[UIActivityViewController alloc]
            initWithActivityItems:@[ activityItem ]
            applicationActivities:nil];
        if ([UIDevice currentDevice].userInterfaceIdiom ==
            UIUserInterfaceIdiomPad) {
            UIView *anchor = [self bottomBarAnchorView];
            acVC.popoverPresentationController.sourceView = anchor;
            acVC.popoverPresentationController.sourceRect = anchor.bounds;
        }
        [self presentViewController:acVC animated:YES completion:nil];
        return;
    }

    NSString *ext = url.pathExtension;
    if (ext.length == 0)
        ext = item.mediaType == SPKMediaItemTypeVideo ? @"mp4" : @"jpg";

    [SPKDownloadHelpers
           downloadURL:url
             extension:ext
           destination:SPKDownloadDestinationShare
              metadata:[self metadataForCurrentItem]
        notificationID:kSPKNotificationMediaPreviewShare
             presenter:self
         sourceSurface:SPKDownloadSurfaceForPlaybackSource(self.playbackSource)];
}

- (void)copyMedia {
    if ([self copyAudioForCurrentItem]) {
        return;
    }
    if ([self handleRemoteCopyOperation]) {
        return;
    }

    SPKMediaItem *item = [self currentItem];
    NSURL *url = [self currentFileURL];
    if (!url && !item.image)
        return;

    if (item.mediaType == SPKMediaItemTypeImage || (!url && item.image)) {
        NSData *imageData = url ? [NSData dataWithContentsOfURL:url] : nil;
        UIImage *image = item.image ?: [UIImage imageWithData:imageData];
        if (image) {
            [[UIPasteboard generalPasteboard] setImage:image];
            SPKNotify(kSPKNotificationMediaPreviewCopy, @"Copied photo to clipboard",
                      nil, @"circle_check_filled", SPKNotificationToneSuccess);
        }
    } else {
        NSData *data = [NSData dataWithContentsOfURL:url];
        if (data) {
            [[UIPasteboard generalPasteboard] setData:data
                                    forPasteboardType:@"public.mpeg-4"];
            SPKNotify(kSPKNotificationMediaPreviewCopy, @"Copied video to clipboard",
                      nil, @"circle_check_filled", SPKNotificationToneSuccess);
        }
    }
}

- (void)deleteFromGallery {
    SPKMediaItem *item = [self currentItem];
    if (!item.galleryFile)
        return;

    __weak typeof(self) weakSelf = self;
    [SPKDialog presentFromController:self
                                 title:@"Delete this file"
                               message:@"It is removed from the gallery for good."
                               actions:@[
                                   [SPKDialogAction
                                       actionWithTitle:@"Cancel"
                                                 style:SPKDialogActionStyleCancel
                                               handler:nil],
                                   [SPKDialogAction
                                       actionWithTitle:@"Delete"
                                                 style:
                                                     SPKDialogActionStyleDestructive
                                               handler:^{
                                                   [weakSelf
                                                       performDeleteCurrentItem];
                                               }],
                               ]];
}

- (void)performDeleteCurrentItem {
    SPKMediaItem *item = [self currentItem];
    if (!item.galleryFile)
        return;

    NSInteger deletedIndex = _currentIndex;
    NSError *err;
    [item.galleryFile removeWithError:&err];
    if (err) {
        SPKNotify(kSPKNotificationMediaPreviewDeleteGallery, @"Failed to delete",
                  err.localizedDescription, @"error_filled",
                  SPKNotificationToneError);
        return;
    }

    if (_galleryFiles) {
        NSMutableArray *mutableFiles = [_galleryFiles mutableCopy];
        [mutableFiles removeObjectAtIndex:deletedIndex];
        _galleryFiles = [mutableFiles copy];
    } else {
        NSMutableArray *mutableItems = [_items mutableCopy];
        [mutableItems removeObjectAtIndex:deletedIndex];
        _items = [mutableItems copy];
    }
    _isSingleItemMode = ([self itemCount] <= 1);

    if ([self.delegate respondsToSelector:@selector(fullScreenMediaPlayerDidDeleteFileAtIndex:)]) {
        [self.delegate fullScreenMediaPlayerDidDeleteFileAtIndex:deletedIndex];
    }

    if ([self itemCount] == 0) {
        SPKNotify(kSPKNotificationMediaPreviewDeleteGallery,
                  @"Deleted from Gallery", nil, @"circle_check_filled",
                  SPKNotificationToneSuccess);
        [self closeTapped];
        return;
    }

    for (UIViewController *controller in self.controllerCache.allValues) {
        if ([controller respondsToSelector:@selector(cleanup)]) {
            [(id)controller cleanup];
        }
    }
    [self.controllerCache removeAllObjects];
    // The numbers have changed, so the items are created again.
    [self.lazyItems removeAllObjects];

    _currentIndex = MIN(deletedIndex, [self itemCount] - 1);
    UIViewController *newVC = [self viewControllerForIndex:_currentIndex];
    if (newVC) {
        [_pageViewController
            setViewControllers:@[ newVC ]
                     direction:UIPageViewControllerNavigationDirectionForward
                      animated:YES
                    completion:nil];
    }
    [self prepareViewControllerForDisplay:newVC];
    [self prepareAdjacentViewControllersAroundIndex:_currentIndex];
    [self updateUI];
    SPKNotify(kSPKNotificationMediaPreviewDeleteGallery, @"Deleted from Gallery",
              nil, @"circle_check_filled", SPKNotificationToneSuccess);
}

#pragma mark - Swipe to Dismiss

- (void)setupDismissGesture {
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc]
        initWithTarget:self
                action:@selector(handlePanDismiss:)];
    pan.delegate = self;
    pan.maximumNumberOfTouches = 1;
    [self.view addGestureRecognizer:pan];
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    UIViewController *currentVC = _pageViewController.viewControllers.firstObject;
    if ([self isViewControllerZoomed:currentVC]) {
        return NO;
    }
    return YES;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
    shouldRecognizeSimultaneouslyWithGestureRecognizer:
        (UIGestureRecognizer *)otherGestureRecognizer {
    return YES;
}

- (void)handlePanDismiss:(UIPanGestureRecognizer *)pan {
    CGPoint translation = [pan translationInView:self.view];
    CGPoint velocity = [pan velocityInView:self.view];

    if (pan.state == UIGestureRecognizerStateBegan) {
        _dismissPanDecided = NO;
        _dismissPanIsVertical = NO;
        _pageScrollView.scrollEnabled = YES;
        return;
    }

    CGFloat tx = translation.x;
    CGFloat ty = translation.y;

    if (!_dismissPanDecided) {
        CGFloat mag = hypot(tx, ty);
        if (mag < kDismissAxisLockSlop) {
            if (pan.state == UIGestureRecognizerStateEnded ||
                pan.state == UIGestureRecognizerStateCancelled) {
                [self resetDismissInteractiveStateAnimated:NO];
            }
            return;
        }
        _dismissPanDecided = YES;
        _dismissPanIsVertical = fabs(ty) >= fabs(tx);
        _pageScrollView.scrollEnabled = !_dismissPanIsVertical;
    }

    if (!_dismissPanIsVertical) {
        if (pan.state == UIGestureRecognizerStateEnded ||
            pan.state == UIGestureRecognizerStateCancelled) {
            [self resetDismissInteractiveStateAnimated:NO];
        }
        return;
    }

    [self beginInteractiveDismissalIfNeeded];
    if (!self.interactiveDismissTransitionContext)
        return;

    CGFloat dy = ty;
    CGFloat absDy = fabs(dy);
    CGFloat maximumBackdropDelta =
        MAX(1.0, CGRectGetHeight(self.view.bounds) / 2.0);
    CGFloat deltaRatio = MIN(1.0, absDy / maximumBackdropDelta);
    CGFloat backdropAlpha =
        1.0 - (deltaRatio * (1.0 - kDismissFinalBackdropAlpha));

    switch (pan.state) {
    case UIGestureRecognizerStateChanged: {
        [self updateInteractiveDismissalWithVerticalDelta:dy
                                            backdropAlpha:backdropAlpha];
        break;
    }
    case UIGestureRecognizerStateEnded:
    case UIGestureRecognizerStateCancelled: {
        CGFloat dismissDistance =
            kDismissDistanceRatio * CGRectGetHeight(self.view.bounds);
        BOOL commit = pan.state != UIGestureRecognizerStateCancelled &&
                      absDy > dismissDistance;
        if (commit) {
            CGFloat direction = dy >= 0.0 ? 1.0 : -1.0;
            CGFloat finalCenterY = self.interactiveDismissAnchorPoint.y +
                                   direction * CGRectGetHeight(self.view.bounds);
            CGFloat vy = MAX(fabs(velocity.y), kDismissMinimumVelocity);
            CGFloat duration =
                fabs(finalCenterY - _pageViewController.view.center.y) / vy;
            duration = MIN(duration, kDismissMaximumDuration);
            duration = MAX(kDismissMinimumDuration, duration);

            // The glass of iOS 26 has to be hidden apart.
            if (@available(iOS 26.0, *)) {
                [self.navigationController setToolbarHidden:YES animated:YES];
            }

            [UIView animateWithDuration:duration
                delay:0
                options:UIViewAnimationOptionCurveEaseOut |
                        UIViewAnimationOptionBeginFromCurrentState
                animations:^{
                    self->_pageViewController.view.center =
                        CGPointMake(self.interactiveDismissAnchorPoint.x, finalCenterY);
                    self.presentationBackdropView.alpha = 0.0;
                    self.navigationController.navigationBar.alpha = 0.0;
                    self.navigationController.toolbar.alpha = 0.0;
                    self.infoOverlay.transform = CGAffineTransformMakeTranslation(
                        0.0, finalCenterY - self.interactiveDismissAnchorPoint.y);
                    self.infoOverlay.alpha = 0.0;
                }
                completion:^(BOOL finished) {
                    [self finishInteractiveDismissal];
                }];
        } else {
            CGFloat duration =
                fabs(velocity.y) * kDismissReturnVelocityAnimationRatio + 0.2;
            [self removeTransitionToViewForCancelledInteractiveDismissalIfNeeded];
            [UIView animateWithDuration:duration
                delay:0
                options:UIViewAnimationOptionCurveEaseOut |
                        UIViewAnimationOptionBeginFromCurrentState
                animations:^{
                    self->_pageViewController.view.center =
                        self.interactiveDismissAnchorPoint;
                    self.presentationBackdropView.alpha = 1.0;
                    CGFloat alpha = self->_isToolbarVisible ? 1.0 : 0.0;
                    self.navigationController.navigationBar.alpha = alpha;
                    self.navigationController.toolbar.alpha = alpha;
                    self.infoOverlay.transform = CGAffineTransformIdentity;
                    self.infoOverlay.alpha = [self infoOverlayVisibleAlpha];
                }
                completion:^(BOOL finished) {
                    UIViewController *currentVC =
                        self->_pageViewController.viewControllers.firstObject;
                    if ([currentVC
                            isKindOfClass:[SPKFullScreenImageViewController class]]) {
                        [(SPKFullScreenImageViewController *)currentVC resetZoomIfNeeded];
                    } else if ([currentVC
                                   isKindOfClass:[SPKFullScreenVideoViewController class]]) {
                        [(SPKFullScreenVideoViewController *)currentVC resetZoomIfNeeded];
                    }
                    [self cancelInteractiveDismissal];
                }];
        }
        _dismissPanDecided = NO;
        _pageScrollView.scrollEnabled = YES;
        break;
    }
    case UIGestureRecognizerStateFailed: {
        if (self.interactiveDismissTransitionContext) {
            [self removeTransitionToViewForCancelledInteractiveDismissalIfNeeded];
            [self cancelInteractiveDismissal];
        } else if (_dismissPanDecided && _dismissPanIsVertical) {
            [self resetDismissInteractiveStateAnimated:YES];
        }
        _dismissPanDecided = NO;
        _dismissPanIsVertical = NO;
        _pageScrollView.scrollEnabled = YES;
        break;
    }
    default:
        break;
    }
}

- (void)resetDismissInteractiveStateAnimated:(BOOL)animated {
    _dismissPanDecided = NO;
    _dismissPanIsVertical = NO;
    _pageScrollView.scrollEnabled = YES;
    void (^animations)(void) = ^{
        self->_pageViewController.view.transform = CGAffineTransformIdentity;
        self->_pageViewController.view.center =
            SPKCenterForBounds(self.view.bounds);
        self.presentationBackdropView.alpha = 1.0;
        CGFloat alpha = self->_isToolbarVisible ? 1.0 : 0.0;
        self.navigationController.navigationBar.alpha = alpha;
        self.navigationController.toolbar.alpha = alpha;
        self.infoOverlay.transform = CGAffineTransformIdentity;
        self.infoOverlay.alpha = [self infoOverlayVisibleAlpha];
    };
    if (animated) {
        [UIView animateWithDuration:0.25 animations:animations];
    } else {
        animations();
    }
}

#pragma mark - Interactive Dismissal Transition

- (void)beginInteractiveDismissalIfNeeded {
    if (self.interactiveDismissalInProgress)
        return;

    self.interactiveDismissalInProgress = YES;
    self.interactiveDismissAnchorPoint = self.pageViewController.view.center;
    UIViewController *dismissTarget = self.navigationController ?: self;
    [dismissTarget dismissViewControllerAnimated:YES completion:nil];
}

- (void)updateInteractiveDismissalWithVerticalDelta:(CGFloat)verticalDelta
                                      backdropAlpha:(CGFloat)backdropAlpha {
    id<UIViewControllerContextTransitioning> transitionContext =
        self.interactiveDismissTransitionContext;
    UIView *fromView =
        [transitionContext viewForKey:UITransitionContextFromViewKey];
    UIView *toView = [transitionContext viewForKey:UITransitionContextToViewKey];

    if (toView && !toView.superview) {
        UIViewController *toViewController = [transitionContext
            viewControllerForKey:UITransitionContextToViewControllerKey];
        toView.frame =
            [transitionContext finalFrameForViewController:toViewController];
        if (![toView isDescendantOfView:transitionContext.containerView]) {
            [transitionContext.containerView addSubview:toView];
        }
        [transitionContext.containerView bringSubviewToFront:fromView ?: self.view];
    }

    self.pageViewController.view.center =
        CGPointMake(self.interactiveDismissAnchorPoint.x,
                    self.interactiveDismissAnchorPoint.y + verticalDelta);
    self.presentationBackdropView.alpha = backdropAlpha;
    CGFloat fade = (self.isToolbarVisible ? 1.0 : 0.0) * backdropAlpha;
    self.navigationController.navigationBar.alpha = MAX(0.0, fade);
    self.navigationController.toolbar.alpha = MAX(0.0, fade);
    // Moves and fades with the photo.
    self.infoOverlay.transform = CGAffineTransformMakeTranslation(0.0, verticalDelta);
    self.infoOverlay.alpha = MAX(0.0, fade) * [self infoOverlayVisibleAlpha];
}

- (void)removeTransitionToViewForCancelledInteractiveDismissalIfNeeded {
    id<UIViewControllerContextTransitioning> transitionContext =
        self.interactiveDismissTransitionContext;
    if (transitionContext.presentationStyle != UIModalPresentationFullScreen)
        return;

    UIView *toView = [transitionContext viewForKey:UITransitionContextToViewKey];
    [toView removeFromSuperview];
}

- (void)finishInteractiveDismissal {
    id<UIViewControllerContextTransitioning> transitionContext =
        self.interactiveDismissTransitionContext;
    [transitionContext finishInteractiveTransition];
    [transitionContext
        completeTransition:!transitionContext.transitionWasCancelled];
    self.interactiveDismissTransitionContext = nil;
    self.interactiveDismissalInProgress = NO;

    [self cleanupAll];
    dispatch_async(dispatch_get_main_queue(), ^{
        [self restorePreviewPlaybackIfNeeded];
    });
    if ([self.delegate
            respondsToSelector:@selector(fullScreenMediaPlayerDidDismiss)]) {
        [self.delegate fullScreenMediaPlayerDidDismiss];
    }
}

- (void)cancelInteractiveDismissal {
    id<UIViewControllerContextTransitioning> transitionContext =
        self.interactiveDismissTransitionContext;
    [transitionContext cancelInteractiveTransition];
    [transitionContext completeTransition:NO];
    self.interactiveDismissTransitionContext = nil;
    self.interactiveDismissalInProgress = NO;
    self.pageViewController.view.transform = CGAffineTransformIdentity;
    self.pageViewController.view.center = SPKCenterForBounds(self.view.bounds);
    self.infoOverlay.transform = CGAffineTransformIdentity;
    self.infoOverlay.alpha = [self infoOverlayVisibleAlpha];
}

- (id<UIViewControllerAnimatedTransitioning>)
    animationControllerForPresentedController:(UIViewController *)presented
                         presentingController:(UIViewController *)presenting
                             sourceController:(UIViewController *)source {
    self.presentingTransition = YES;
    return self;
}

- (id<UIViewControllerAnimatedTransitioning>)
    animationControllerForDismissedController:(UIViewController *)dismissed {
    self.presentingTransition = NO;
    return self;
}

- (id<UIViewControllerInteractiveTransitioning>)
    interactionControllerForDismissal:
        (id<UIViewControllerAnimatedTransitioning>)animator {
    return self.interactiveDismissalInProgress ? self : nil;
}

- (NSTimeInterval)transitionDuration:
    (id<UIViewControllerContextTransitioning>)transitionContext {
    return self.presentingTransition ? kPresentationFadeDuration
                                     : kDismissFadeDuration;
}

- (void)animateTransition:
    (id<UIViewControllerContextTransitioning>)transitionContext {
    if (self.presentingTransition) {
        UIView *toView =
            [transitionContext viewForKey:UITransitionContextToViewKey];
        UIViewController *toViewController = [transitionContext
            viewControllerForKey:UITransitionContextToViewControllerKey];
        toView.frame =
            [transitionContext finalFrameForViewController:toViewController];
        toView.alpha = 0.0;
        [transitionContext.containerView addSubview:toView];

        [UIView animateWithDuration:kPresentationFadeDuration
            delay:0
            options:UIViewAnimationOptionCurveEaseOut
            animations:^{
                toView.alpha = 1.0;
            }
            completion:^(__unused BOOL finished) {
                [transitionContext
                    completeTransition:!transitionContext.transitionWasCancelled];
            }];
        return;
    }

    UIView *fromView =
        [transitionContext viewForKey:UITransitionContextFromViewKey];
    UIView *toView = [transitionContext viewForKey:UITransitionContextToViewKey];

    // Shows the screen behind during the fade, or it would be black.
    if (toView && !toView.superview) {
        UIViewController *toViewController = [transitionContext
            viewControllerForKey:UITransitionContextToViewControllerKey];
        toView.frame =
            [transitionContext finalFrameForViewController:toViewController];
        if (![toView isDescendantOfView:transitionContext.containerView]) {
            [transitionContext.containerView addSubview:toView];
        }
        [transitionContext.containerView bringSubviewToFront:fromView ?: self.view];
    }

    // The glass of iOS 26 has to be hidden apart.
    if (@available(iOS 26.0, *)) {
        [self.navigationController setToolbarHidden:YES animated:YES];
    }

    [UIView animateWithDuration:kDismissFadeDuration
        delay:0
        options:UIViewAnimationOptionCurveEaseOut
        animations:^{
            self.pageViewController.view.alpha = 0.0;
            self.presentationBackdropView.alpha = 0.0;
            self.navigationController.navigationBar.alpha = 0.0;
            self.navigationController.toolbar.alpha = 0.0;
            self.infoOverlay.alpha = 0.0;
        }
        completion:^(__unused BOOL finished) {
            BOOL completed = !transitionContext.transitionWasCancelled;
            if (!completed) {
                self.pageViewController.view.alpha = 1.0;
                self.presentationBackdropView.alpha = 1.0;
                self.infoOverlay.alpha = [self infoOverlayVisibleAlpha];
                [toView removeFromSuperview];
            }
            [transitionContext completeTransition:completed];
        }];
}

- (void)startInteractiveTransition:
    (id<UIViewControllerContextTransitioning>)transitionContext {
    self.interactiveDismissTransitionContext = transitionContext;
}

#pragma mark - Cleanup

- (void)cleanupAll {
    for (UIViewController *controller in self.controllerCache.allValues) {
        if ([controller respondsToSelector:@selector(cleanup)]) {
            [(id)controller cleanup];
        }
    }
    [self.controllerCache removeAllObjects];
}

@end
