#import "SPKTrimEditorViewController.h"
#import "../../AssetUtils.h"
#import "../../Utils.h"
#import "../Gallery/SPKGalleryFile.h"
#import "../PhotoEdit/SPKPhotoEditorViewController.h"
#import "../UI/SPKChipBar.h"
#import "../UI/SPKMediaChrome.h"
#import "SPKTrimScrubberView.h"
#import "SPKVideoCropContentView.h"
#import "SPKVideoCropViewController.h"

#import <AVFoundation/AVFoundation.h>

// The icons of Instagram's own player.
static UIImage *SPKTrimPlayerIcon(NSString *name, CGFloat pointSize) {
    return [SPKAssetUtils instagramIconNamed:name
                                   pointSize:pointSize
                               renderingMode:UIImageRenderingModeAlwaysTemplate];
}

static NSString *SPKTrimFormatTime(NSTimeInterval seconds) {
    if (seconds < 0.0 || !isfinite(seconds))
        seconds = 0.0;
    NSInteger total = (NSInteger)llround(seconds);
    return [NSString stringWithFormat:@"%ld:%02ld", (long)(total / 60), (long)(total % 60)];
}

@interface SPKTrimEditorViewController () <SPKTrimScrubberViewDelegate, SPKChipBarDelegate>
@property (nonatomic, strong) SPKTrimConfiguration *configuration;
@property (nonatomic, strong) AVURLAsset *asset;
@property (nonatomic, strong) AVPlayer *player;
@property (nonatomic, strong) AVPlayerLayer *playerLayer;
@property (nonatomic, strong) id timeObserver;

@property (nonatomic, strong) UIView *playerContainer;
@property (nonatomic, strong) UIImageView *audioArtworkView;
@property (nonatomic, assign) BOOL waveformLoaded;
@property (nonatomic, strong) UIButton *playPauseButton;
@property (nonatomic, strong) UIButton *editFrameButton;            // takes the place of the play button
@property (nonatomic, strong) UIButton *revertFrameButton;          // forgets the change made to the image
@property (nonatomic, strong) UIImageView *editedFramePreview;      // shows the changed image
@property (nonatomic, copy, nullable) NSURL *pendingEditedFrameURL; // the changed image
@property (nonatomic, strong) UIView *bottomContent;
@property (nonatomic, strong) UILabel *timeLabel;
@property (nonatomic, strong) SPKTrimScrubberView *scrubber;
@property (nonatomic, strong) SPKChipBar *modeChips;
@property (nonatomic, copy) NSArray<NSNumber *> *availableModes;
@property (nonatomic, strong) UIBarButtonItem *doneMenuItem;
@property (nonatomic, strong) UIBarButtonItem *cropItem;
@property (nonatomic, strong) UIBarButtonItem *doneItem;
@property (nonatomic, copy, nullable) SPKTrimCrop *pendingCrop; // the crop
@property (nonatomic, assign) BOOL seedingLockedCrop;          // prevents an endless loop
@property (nonatomic, strong) UIView *cropPreviewHost;                  // shows only the cropped part
@property (nonatomic, strong) SPKVideoCropContentView *cropPreviewContent;
@property (nonatomic, assign) CGSize orientedSize;

@property (nonatomic, assign) BOOL isPlaying;
@property (nonatomic, assign) BOOL playerReady;
@property (nonatomic, assign) BOOL scrubberInteracting;
@property (nonatomic, assign) BOOL finished;
@end

@implementation SPKTrimEditorViewController

- (instancetype)initWithConfiguration:(SPKTrimConfiguration *)configuration {
    self = [super init];
    if (self) {
        _configuration = configuration;
        self.title = configuration.title.length > 0 ? configuration.title : @"Trim";
    }
    return self;
}

+ (void)presentWithConfiguration:(SPKTrimConfiguration *)configuration
                            from:(UIViewController *)presenter
                      completion:(void (^)(SPKTrimResult *_Nullable))completion {
    if (!configuration.sourceURL || !presenter) {
        if (completion)
            completion(nil);
        return;
    }
    SPKTrimEditorViewController *editor = [[self alloc] initWithConfiguration:configuration];
    editor.completion = completion;
    // With the bars of iOS, in glass since iOS 26.
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:editor];
    nav.modalPresentationStyle = UIModalPresentationFullScreen;
    // Always dark, so the white buttons are readable.
    nav.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    [presenter presentViewController:nav animated:YES completion:nil];
}

- (void)dealloc {
    if (_timeObserver && _player) {
        [_player removeTimeObserver:_timeObserver];
    }
    // Deletes a changed image that was not saved.
    if (_pendingEditedFrameURL) {
        [[NSFileManager defaultManager] removeItemAtURL:_pendingEditedFrameURL error:NULL];
    }
}

- (UIStatusBarStyle)preferredStatusBarStyle {
    return UIStatusBarStyleLightContent;
}

#pragma mark - Lifecycle

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SPKUtils SPKColor_InstagramBackground] ?: [UIColor blackColor];

    NSMutableArray<NSNumber *> *modes = [NSMutableArray array];
    if (_configuration.mediaKind == SPKTrimMediaKindVideo) {
        [modes addObject:@(SPKTrimResultModeTrimmedVideo)];
        if (_configuration.allowsFrameOnly) {
            [modes addObject:@(SPKTrimResultModeFrameOnly)];
        }
        // A video can be saved as a sound only. Without a sound, it shows an error.
        if (_configuration.allowsAudioOnly) {
            [modes addObject:@(SPKTrimResultModeTrimmedAudio)];
        }
    } else if (_configuration.mediaKind == SPKTrimMediaKindAudio) {
        [modes addObject:@(SPKTrimResultModeTrimmedAudio)];
    }
    _availableModes = [modes copy];

    [self setupChrome];
    [self setupPlayerContainer];
    [self setupBottomContent];
    [self loadAsset];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    // The choice of the mode is in the page, not in the bar.
    [self.navigationController setToolbarHidden:YES animated:NO];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.playerLayer.frame = self.playerContainer.bounds;
    [self layoutCropPreview];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self.player pause];
}

#pragma mark - Setup

- (void)setupChrome {
    UIBarButtonItem *cancelItem = SPKMediaChromeTopBarButtonItem(@"close", self, @selector(cancelTapped));
    cancelItem.accessibilityLabel = @"Cancel";

    // A menu when there are several places to save, else a simple button.
    UIBarButtonItem *doneItem;
    if (_configuration.doneOptions.count > 0) {
        // A real button of the bar, so iOS places it well.
        doneItem = [[UIBarButtonItem alloc] initWithImage:SPKMediaChromeTopBarIcon(@"check")
                                                    menu:[self buildDoneMenu]];
        doneItem.tintColor = [SPKUtils SPKColor_InstagramPrimaryText];
        doneItem.accessibilityLabel = @"Save";
        if (@available(iOS 16.0, *)) {
            doneItem.preferredMenuElementOrder = UIContextMenuConfigurationElementOrderFixed;
        }
        self.doneMenuItem = doneItem;
    } else {
        doneItem = SPKMediaChromeTopBarButtonItemWithStyle(@"check", self, @selector(doneTapped), UIBarButtonItemStyleDone, [SPKUtils SPKColor_InstagramBlue], @"Save");
    }
    self.doneItem = doneItem;
    if (_configuration.mediaKind == SPKTrimMediaKindVideo && _configuration.allowsCrop) {
        // The crop has its own page.
        self.cropItem = SPKMediaChromeTopBarButtonItem(@"crop", self, @selector(cropTapped));
        self.cropItem.accessibilityLabel = @"Crop";
    }
    SPKMediaChromeSetLeadingTopBarItems(self.navigationItem, @[ cancelItem ]);
    [self refreshTrailingTopBarItems];
}

// Only for a video. It is added and removed with the mode, on its own.
- (void)refreshTrailingTopBarItems {
    if (!self.doneItem)
        return;
    BOOL cropApplies = (self.cropItem != nil && [self currentSelectedMode] == SPKTrimResultModeTrimmedVideo);
    if (cropApplies) {
        SPKMediaChromeSetTrailingTopBarItemGroups(self.navigationItem, @[ @[ self.cropItem ], @[ self.doneItem ] ]);
    } else {
        SPKMediaChromeSetTrailingTopBarItems(self.navigationItem, @[ self.doneItem ]);
    }
}

#pragma mark - Crop

// Opens the crop. It is applied at the end, with the cut.
- (void)cropTapped {
    [self.player pause];
    self.isPlaying = NO;
    [self updatePlaybackControls];
    __weak typeof(self) weakSelf = self;
    [SPKVideoCropViewController presentForVideoURL:self.configuration.sourceURL
                                 lockedAspectRatio:self.configuration.lockedCropAspectRatio
                                       initialCrop:self.pendingCrop
                                             title:@"Crop"
                                              from:self
                                        completion:^(SPKTrimCrop *crop) {
                                            [weakSelf applyCrop:crop];
                                        }];
}

/// With a fixed shape, starts from the largest part in the center, or the result would have
/// black bands.
- (void)seedLockedAspectCropIfNeeded {
    CGFloat ratio = self.configuration.lockedCropAspectRatio;
    if (ratio <= 0.0 || self.pendingCrop || !self.configuration.allowsCrop || self.seedingLockedCrop)
        return;
    CGSize oriented = self.orientedSize;
    if (oriented.width <= 0.0 || oriented.height <= 0.0)
        return;

    CGSize box = (oriented.width / oriented.height > ratio)
                     ? CGSizeMake(oriented.height * ratio, oriented.height)
                     : CGSizeMake(oriented.width, oriented.width / ratio);
    CGRect normalized = CGRectMake((oriented.width - box.width) / 2.0 / oriented.width,
                                   (oriented.height - box.height) / 2.0 / oriented.height,
                                   box.width / oriented.width,
                                   box.height / oriented.height);
    SPKTrimCrop *seed = [SPKTrimCrop cropWithNormalizedRect:normalized rotationQuarters:0 mirrored:NO];
    // Already the right shape.
    if (seed.isIdentity)
        return;
    self.seedingLockedCrop = YES;
    [self applyCrop:seed];
    self.seedingLockedCrop = NO;
}

- (void)applyCrop:(SPKTrimCrop *)crop {
    self.pendingCrop = (crop && !crop.isIdentity) ? crop : nil;
    // Cancelling keeps the fixed shape.
    if (!self.pendingCrop && self.configuration.lockedCropAspectRatio > 0.0) {
        [self seedLockedAspectCropIfNeeded];
        return;
    }
    // Colored while there is a crop.
    UIColor *tint = self.pendingCrop ? [SPKUtils SPKColor_InstagramBlue]
                                     : ([SPKUtils SPKColor_InstagramPrimaryText] ?: [UIColor whiteColor]);
    self.cropItem.tintColor = tint;
    UIView *custom = self.cropItem.customView;
    if ([custom isKindOfClass:[UIButton class]]) {
        ((UIButton *)custom).tintColor = tint;
    }
    [self updateCropPreview];
}

// Shows what the result will be. The video can only be in one place, so it is moved.
- (void)updateCropPreview {
    SPKTrimCrop *crop = self.pendingCrop;
    BOOL active = (crop != nil && self.orientedSize.width > 0.0 && self.orientedSize.height > 0.0 &&
                   [self currentSelectedMode] == SPKTrimResultModeTrimmedVideo);

    if (!active) {
        self.cropPreviewHost.hidden = YES;
        self.cropPreviewContent.playerLayer.player = nil;
        self.playerLayer.player = self.player;
        self.playerLayer.hidden = ([self currentSelectedMode] == SPKTrimResultModeTrimmedAudio ||
                                   self.configuration.mediaKind == SPKTrimMediaKindAudio);
        return;
    }

    if (!self.cropPreviewHost) {
        self.cropPreviewHost = [[UIView alloc] init];
        self.cropPreviewHost.backgroundColor = [UIColor blackColor];
        self.cropPreviewHost.clipsToBounds = YES;
        [self.playerContainer insertSubview:self.cropPreviewHost atIndex:0];
        self.cropPreviewContent = [[SPKVideoCropContentView alloc] initWithPlayer:nil
                                                                     orientedSize:self.orientedSize];
        [self.cropPreviewHost addSubview:self.cropPreviewContent];
    }
    self.cropPreviewContent.rotationQuarters = crop.rotationQuarters;
    self.cropPreviewContent.mirrored = crop.mirrored;
    self.playerLayer.player = nil;
    self.playerLayer.hidden = YES;
    self.cropPreviewContent.playerLayer.player = self.player;
    self.cropPreviewHost.hidden = NO;
    [self layoutCropPreview];
}

- (void)layoutCropPreview {
    SPKTrimCrop *crop = self.pendingCrop;
    if (!crop || self.cropPreviewHost.hidden)
        return;
    CGRect pane = self.playerContainer.bounds;
    CGRect pixels = [crop pixelRectForOrientedSize:self.orientedSize];
    CGSize rotated = [crop rotatedSizeForOrientedSize:self.orientedSize];
    if (pixels.size.width <= 0.0 || pixels.size.height <= 0.0 ||
        pane.size.width <= 0.0 || pane.size.height <= 0.0) {
        return;
    }

    // Places the picture so the kept part fills the frame.
    CGFloat scale = MIN(pane.size.width / pixels.size.width, pane.size.height / pixels.size.height);
    CGSize box = CGSizeMake(pixels.size.width * scale, pixels.size.height * scale);
    self.cropPreviewHost.frame = CGRectMake(CGRectGetMidX(pane) - box.width / 2.0,
                                            CGRectGetMidY(pane) - box.height / 2.0,
                                            box.width, box.height);
    self.cropPreviewContent.frame = CGRectMake(-pixels.origin.x * scale,
                                               -pixels.origin.y * scale,
                                               rotated.width * scale,
                                               rotated.height * scale);
}

- (void)setupPlayerContainer {
    // The video, with nothing over it.
    _playerContainer = [[UIView alloc] init];
    _playerContainer.translatesAutoresizingMaskIntoConstraints = NO;
    _playerContainer.backgroundColor = [SPKUtils SPKColor_InstagramBackground] ?: [UIColor blackColor];
    [self.view addSubview:_playerContainer];

    [NSLayoutConstraint activateConstraints:@[
        [_playerContainer.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [_playerContainer.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_playerContainer.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
    ]];

    // The changed image covers the video.
    _editedFramePreview = [[UIImageView alloc] init];
    _editedFramePreview.translatesAutoresizingMaskIntoConstraints = NO;
    _editedFramePreview.contentMode = UIViewContentModeScaleAspectFit;
    _editedFramePreview.backgroundColor = [UIColor blackColor];
    _editedFramePreview.hidden = YES;
    [_playerContainer addSubview:_editedFramePreview];
    [NSLayoutConstraint activateConstraints:@[
        [_editedFramePreview.topAnchor constraintEqualToAnchor:_playerContainer.topAnchor],
        [_editedFramePreview.bottomAnchor constraintEqualToAnchor:_playerContainer.bottomAnchor],
        [_editedFramePreview.leadingAnchor constraintEqualToAnchor:_playerContainer.leadingAnchor],
        [_editedFramePreview.trailingAnchor constraintEqualToAnchor:_playerContainer.trailingAnchor],
    ]];
}

- (void)setupBottomContent {
    _bottomContent = [[UIView alloc] init];
    _bottomContent.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_bottomContent];

    _timeLabel = [[UILabel alloc] init];
    _timeLabel.translatesAutoresizingMaskIntoConstraints = NO;
    _timeLabel.textColor = [SPKUtils SPKColor_InstagramSecondaryText] ?: [UIColor whiteColor];
    _timeLabel.font = [UIFont monospacedDigitSystemFontOfSize:13.0 weight:UIFontWeightMedium];
    _timeLabel.textAlignment = NSTextAlignmentCenter;
    [_bottomContent addSubview:_timeLabel];

    // The play button, on the left of the images.
    _playPauseButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _playPauseButton.translatesAutoresizingMaskIntoConstraints = NO;
    _playPauseButton.tintColor = [SPKUtils SPKColor_InstagramPrimaryText] ?: [UIColor whiteColor];
    [_playPauseButton setImage:SPKTrimPlayerIcon(@"video_play", 36.0) forState:UIControlStateNormal];
    [_playPauseButton addTarget:self action:@selector(togglePlayback) forControlEvents:UIControlEventTouchUpInside];
    _playPauseButton.accessibilityLabel = @"Play";
    [_bottomContent addSubview:_playPauseButton];

    // For a single image, this button opens the photo editor.
    _editFrameButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _editFrameButton.translatesAutoresizingMaskIntoConstraints = NO;
    _editFrameButton.tintColor = [SPKUtils SPKColor_InstagramPrimaryText] ?: [UIColor whiteColor];
    [_editFrameButton setImage:SPKTrimPlayerIcon(@"crop", 24.0) forState:UIControlStateNormal];
    [_editFrameButton addTarget:self action:@selector(editFrameTapped) forControlEvents:UIControlEventTouchUpInside];
    _editFrameButton.accessibilityLabel = @"Edit Frame";
    _editFrameButton.hidden = YES;
    [_bottomContent addSubview:_editFrameButton];

    // Takes the place of the images: forgets the change.
    _revertFrameButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _revertFrameButton.translatesAutoresizingMaskIntoConstraints = NO;
    _revertFrameButton.tintColor = [SPKUtils SPKColor_InstagramPrimaryText] ?: [UIColor whiteColor];
    [_revertFrameButton setImage:SPKTrimPlayerIcon(@"arrow_ccw", 24.0) forState:UIControlStateNormal];
    [_revertFrameButton addTarget:self action:@selector(revertFrameTapped) forControlEvents:UIControlEventTouchUpInside];
    _revertFrameButton.accessibilityLabel = @"Revert Edit";
    _revertFrameButton.hidden = YES;
    [_bottomContent addSubview:_revertFrameButton];

    _scrubber = [[SPKTrimScrubberView alloc] init];
    _scrubber.translatesAutoresizingMaskIntoConstraints = NO;
    _scrubber.minimumDuration = _configuration.minimumDuration;
    _scrubber.maximumDuration = _configuration.maximumDuration;
    _scrubber.delegate = self;
    [_bottomContent addSubview:_scrubber];

    [NSLayoutConstraint activateConstraints:@[
        [_bottomContent.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor
                                                     constant:14.0],
        [_bottomContent.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor
                                                      constant:-14.0],
        [_bottomContent.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor
                                                    constant:-8.0],

        [_timeLabel.topAnchor constraintEqualToAnchor:_bottomContent.topAnchor],
        [_timeLabel.centerXAnchor constraintEqualToAnchor:_bottomContent.centerXAnchor],

        [_playPauseButton.leadingAnchor constraintEqualToAnchor:_bottomContent.leadingAnchor],
        [_playPauseButton.centerYAnchor constraintEqualToAnchor:_scrubber.centerYAnchor],
        [_playPauseButton.widthAnchor constraintEqualToConstant:40.0],
        [_playPauseButton.heightAnchor constraintEqualToConstant:40.0],

        [_editFrameButton.leadingAnchor constraintEqualToAnchor:_playPauseButton.leadingAnchor],
        [_editFrameButton.centerYAnchor constraintEqualToAnchor:_playPauseButton.centerYAnchor],
        [_editFrameButton.widthAnchor constraintEqualToAnchor:_playPauseButton.widthAnchor],
        [_editFrameButton.heightAnchor constraintEqualToAnchor:_playPauseButton.heightAnchor],

        [_revertFrameButton.trailingAnchor constraintEqualToAnchor:_bottomContent.trailingAnchor],
        [_revertFrameButton.centerYAnchor constraintEqualToAnchor:_playPauseButton.centerYAnchor],

        [_scrubber.topAnchor constraintEqualToAnchor:_timeLabel.bottomAnchor
                                            constant:10.0],
        [_scrubber.leadingAnchor constraintEqualToAnchor:_playPauseButton.trailingAnchor
                                                constant:10.0],
        [_scrubber.trailingAnchor constraintEqualToAnchor:_bottomContent.trailingAnchor],
        [_scrubber.heightAnchor constraintEqualToConstant:52.0],
        [_scrubber.bottomAnchor constraintEqualToAnchor:_bottomContent.bottomAnchor],
    ]];

    // The choice of the mode, when there are several. They share the width.
    if (self.availableModes.count > 1) {
        _modeChips = [[SPKChipBar alloc] init];
        _modeChips.translatesAutoresizingMaskIntoConstraints = NO;
        _modeChips.delegate = self;
        _modeChips.distributesToFit = YES;
        [self rebuildModeChipItems];
        _modeChips.selectedIndex = 0;
        [self.view addSubview:_modeChips];
        [NSLayoutConstraint activateConstraints:@[
            [_modeChips.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor],
            [_modeChips.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor],
            [_modeChips.bottomAnchor constraintEqualToAnchor:_bottomContent.topAnchor
                                                    constant:-4.0],
            // Above the modes
            [_playerContainer.bottomAnchor constraintEqualToAnchor:_modeChips.topAnchor
                                                          constant:-4.0],
        ]];
    } else {
        // Above the buttons
        [_playerContainer.bottomAnchor constraintEqualToAnchor:_bottomContent.topAnchor constant:-8.0].active = YES;
    }
}

// Writes the modes, again if one is removed.
- (void)rebuildModeChipItems {
    if (!_modeChips)
        return;
    NSMutableArray<NSString *> *titles = [NSMutableArray array];
    NSMutableArray<NSString *> *symbols = [NSMutableArray array];
    NSMutableArray<NSString *> *selectedSymbols = [NSMutableArray array];
    for (NSNumber *modeNum in self.availableModes) {
        SPKTrimResultMode mode = modeNum.integerValue;
        if (mode == SPKTrimResultModeTrimmedVideo) {
            [titles addObject:@"Trim video"];
            [symbols addObject:@"video"];
            [selectedSymbols addObject:@"video_filled"];
        } else if (mode == SPKTrimResultModeFrameOnly) {
            [titles addObject:@"Frame only"];
            [symbols addObject:@"photo"];
            [selectedSymbols addObject:@"photo_filled"];
        } else if (mode == SPKTrimResultModeTrimmedAudio) {
            [titles addObject:@"Audio only"];
            [symbols addObject:@"audio"];
            [selectedSymbols addObject:@"audio_filled"];
        }
    }
    [_modeChips setItems:titles symbols:symbols selectedSymbols:selectedSymbols];
}

// Without a sound, "Audio only" is removed. This is known a little later.
- (void)pruneAudioModeIfSilent {
    if (![self.availableModes containsObject:@(SPKTrimResultModeTrimmedAudio)])
        return;
    if ([self.asset tracksWithMediaType:AVMediaTypeAudio].count > 0)
        return;

    NSMutableArray<NSNumber *> *modes = [self.availableModes mutableCopy];
    [modes removeObject:@(SPKTrimResultModeTrimmedAudio)];
    self.availableModes = modes;

    // Keeps a valid choice.
    if (_modeChips.selectedIndex >= (NSInteger)modes.count) {
        _modeChips.selectedIndex = 0;
    }
    [self rebuildModeChipItems];
    // One mode left: nothing to choose.
    _modeChips.hidden = (modes.count <= 1);
}

#pragma mark - Asset loading

- (void)loadAsset {
    NSURL *url = _configuration.sourceURL;
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:nil];
    self.asset = asset;

    __weak typeof(self) weakSelf = self;
    [asset loadValuesAsynchronouslyForKeys:@[ @"duration", @"tracks" ]
                         completionHandler:^{
                             dispatch_async(dispatch_get_main_queue(), ^{
                                 __strong typeof(weakSelf) strongSelf = weakSelf;
                                 if (!strongSelf)
                                     return;
                                 NSError *err = nil;
                                 AVKeyValueStatus status = [asset statusOfValueForKey:@"duration" error:&err];
                                 if (status != AVKeyValueStatusLoaded) {
                                     [strongSelf failWithMessage:@"This file could not be opened for trimming."];
                                     return;
                                 }
                                 [strongSelf configurePlayerAndScrubber];
                             });
                         }];
}

- (void)configurePlayerAndScrubber {
    NSTimeInterval duration = CMTimeGetSeconds(self.asset.duration);
    if (duration <= 0.0 || !isfinite(duration)) {
        [self failWithMessage:@"This file has no playable duration."];
        return;
    }

    AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:self.asset];
    self.player = [AVPlayer playerWithPlayerItem:item];
    self.player.actionAtItemEnd = AVPlayerActionAtItemEndPause;

    BOOL isAudio = (self.configuration.mediaKind == SPKTrimMediaKindAudio);
    if (!isAudio) {
        // The video is shown; the image of a sound replaces it when needed.
        self.playerLayer = [AVPlayerLayer playerLayerWithPlayer:self.player];
        self.playerLayer.videoGravity = AVLayerVideoGravityResizeAspect;
        self.playerLayer.frame = self.playerContainer.bounds;
        [self.playerContainer.layer insertSublayer:self.playerLayer atIndex:0];
    }

    AVAssetTrack *videoTrack = [self.asset tracksWithMediaType:AVMediaTypeVideo].firstObject;
    if (videoTrack) {
        CGSize rendered = CGSizeApplyAffineTransform(videoTrack.naturalSize, videoTrack.preferredTransform);
        self.orientedSize = CGSizeMake(fabs(rendered.width), fabs(rendered.height));
        [self seedLockedAspectCropIfNeeded];
    }

    self.scrubber.duration = duration;
    // With a limit, starts with the longest part allowed.
    NSTimeInterval initialEnd = duration;
    if (self.configuration.maximumDuration > 0.0) {
        initialEnd = MIN(duration, self.configuration.maximumDuration);
    }
    [self.scrubber setStartTime:0.0 endTime:initialEnd];
    self.scrubber.playheadTime = 0.0;
    if (isAudio) {
        // A sound: its image and its waves.
        [self setAudioPresentation:YES];
    } else {
        [self.scrubber loadThumbnailsForAsset:self.asset];
    }

    __weak typeof(self) weakSelf = self;
    self.timeObserver = [self.player addPeriodicTimeObserverForInterval:CMTimeMake(1, 30)
                                                                  queue:dispatch_get_main_queue()
                                                             usingBlock:^(CMTime time) {
                                                                 [weakSelf playbackTimeChanged:CMTimeGetSeconds(time)];
                                                             }];

    self.playerReady = YES;
    [self updateTimeLabel];
    [self updatePlaybackControls];
    [self pruneAudioModeIfSilent];
}

// The image of a sound: three white bars.
- (UIImageView *)ensureAudioArtworkView {
    if (_audioArtworkView)
        return _audioArtworkView;
    // For a dark page.
    UIColor *barColor = [[SPKUtils SPKColor_InstagramPrimaryText]
                            resolvedColorWithTraitCollection:[UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleDark]]
                            ?: [UIColor whiteColor];
    UIImageView *art = [[UIImageView alloc] initWithImage:[SPKGalleryFile audioGlyphImageWithBarColor:barColor]];
    art.translatesAutoresizingMaskIntoConstraints = NO;
    art.contentMode = UIViewContentModeScaleAspectFit;
    art.hidden = YES;
    [self.playerContainer addSubview:art];
    [NSLayoutConstraint activateConstraints:@[
        [art.centerXAnchor constraintEqualToAnchor:self.playerContainer.centerXAnchor],
        [art.centerYAnchor constraintEqualToAnchor:self.playerContainer.centerYAnchor],
        [art.widthAnchor constraintEqualToConstant:150.0],
        [art.heightAnchor constraintEqualToConstant:150.0],
    ]];
    _audioArtworkView = art;
    return art;
}

// Shows the video or the image of the sound. The sound does not stop.
- (void)setAudioPresentation:(BOOL)audio {
    self.playerLayer.hidden = audio;
    [self ensureAudioArtworkView].hidden = !audio;
    // The cropped video hides too.
    if (audio) {
        self.cropPreviewHost.hidden = YES;
        self.cropPreviewContent.playerLayer.player = nil;
    } else {
        [self updateCropPreview];
    }
    if (audio) {
        // Also draws the waves.
        if (!self.waveformLoaded) {
            self.waveformLoaded = YES;
            [self.scrubber loadWaveformForAsset:self.asset];
        } else {
            self.scrubber.waveformMode = YES;
        }
    } else {
        self.scrubber.waveformMode = NO;
    }
}

#pragma mark - Playback

- (void)playbackTimeChanged:(NSTimeInterval)t {
    if (self.scrubberInteracting || self.scrubber.isFrameOnlyMode)
        return;
    self.scrubber.playheadTime = t;
    [self updateTimeLabel];
    // Starts again at the end of the part.
    if (self.isPlaying && t >= self.scrubber.endTime - 0.03) {
        [self seekToTime:self.scrubber.startTime];
    }
}

- (void)togglePlayback {
    if (self.scrubber.isFrameOnlyMode || !self.player)
        return;
    if (self.isPlaying) {
        [self.player pause];
        self.isPlaying = NO;
    } else {
        NSTimeInterval now = CMTimeGetSeconds(self.player.currentTime);
        if (now < self.scrubber.startTime || now >= self.scrubber.endTime - 0.03) {
            [self seekToTime:self.scrubber.startTime];
        }
        [self.player play];
        self.isPlaying = YES;
    }
    [self updatePlaybackControls];
}

// Play or pause. Not for a single image.
- (void)updatePlaybackControls {
    BOOL frameOnly = self.scrubber.isFrameOnlyMode;
    // "Edit" takes its place.
    self.playPauseButton.hidden = frameOnly;
    self.editFrameButton.hidden = !frameOnly;

    BOOL canPlay = self.playerReady && !frameOnly;
    [self.playPauseButton setImage:SPKTrimPlayerIcon(self.isPlaying ? @"video_pause" : @"video_play", 36.0)
                          forState:UIControlStateNormal];
    self.playPauseButton.accessibilityLabel = self.isPlaying ? @"Pause" : @"Play";
    self.playPauseButton.enabled = canPlay;
    self.playPauseButton.alpha = canPlay ? 1.0 : 0.35;
    [self updateFrameEditingUI];
}

// With a changed image, the choice of the image is locked and "Revert" shows.
- (void)updateFrameEditingUI {
    BOOL hasEdit = (self.pendingEditedFrameURL != nil);
    self.editedFramePreview.hidden = !hasEdit;
    self.scrubber.hidden = hasEdit;
    self.revertFrameButton.hidden = !hasEdit;
}

- (void)seekToTime:(NSTimeInterval)t {
    CMTime cm = CMTimeMakeWithSeconds(t, 600);
    [self.player seekToTime:cm toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero];
}

#pragma mark - Frame editing

// Opens the photo editor on this image. "Done" saves the result.
- (void)editFrameTapped {
    // The changed image, else the one of the video.
    UIImage *frame = self.pendingEditedFrameURL
                         ? [UIImage imageWithContentsOfFile:self.pendingEditedFrameURL.path]
                         : [self extractFrameAtSeconds:self.scrubber.frameTime];
    if (!frame) {
        [self failWithMessage:@"Couldn't read this frame."];
        return;
    }
    __weak typeof(self) weakSelf = self;
    // It is saved later, not there.
    SPKPhotoEditorConfiguration *configuration = [SPKPhotoEditorConfiguration freeformConfiguration];
    configuration.intermediateConfirm = YES;
    [SPKPhotoEditorViewController presentWithSourceImage:frame
                                           configuration:configuration
                                                    from:self
                                              completion:^(UIImage *edited) {
                                                  [weakSelf applyEditedFrame:edited];
                                              }];
}

// Forgets the change.
- (void)revertFrameTapped {
    [self clearPendingEditedFrame];
    [self seekToTime:self.scrubber.frameTime];
    [self updateTimeLabel];
    [self updateFrameEditingUI];
}

- (UIImage *)extractFrameAtSeconds:(NSTimeInterval)seconds {
    if (!self.asset)
        return nil;
    AVAssetImageGenerator *generator = [AVAssetImageGenerator assetImageGeneratorWithAsset:self.asset];
    generator.appliesPreferredTrackTransform = YES;
    generator.requestedTimeToleranceBefore = kCMTimeZero;
    generator.requestedTimeToleranceAfter = kCMTimeZero;
    CMTime time = CMTimeMakeWithSeconds(seconds, 600);
    CGImageRef cg = [generator copyCGImageAtTime:time actualTime:NULL error:NULL];
    if (!cg)
        return nil;
    UIImage *image = [UIImage imageWithCGImage:cg];
    CGImageRelease(cg);
    return image;
}

- (void)applyEditedFrame:(UIImage *)edited {
    NSData *data = edited ? UIImageJPEGRepresentation(edited, 0.85) : nil;
    if (!data)
        return;
    [self clearPendingEditedFrame];
    NSString *name = [[[NSProcessInfo processInfo] globallyUniqueString] stringByAppendingPathExtension:@"jpg"];
    NSURL *url = [[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:name];
    if (![data writeToURL:url options:NSDataWritingAtomic error:NULL])
        return;
    self.pendingEditedFrameURL = url;
    self.editedFramePreview.image = edited;
    [self updateTimeLabel];
    [self updateFrameEditingUI];
}

// Forgets the change and deletes its file.
- (void)clearPendingEditedFrame {
    if (self.pendingEditedFrameURL) {
        [[NSFileManager defaultManager] removeItemAtURL:self.pendingEditedFrameURL error:NULL];
        self.pendingEditedFrameURL = nil;
    }
    self.editedFramePreview.image = nil;
}

#pragma mark - Mode

- (void)chipBar:(SPKChipBar *)bar didSelectIndex:(NSInteger)index {
    [self applyMode:index];
}

- (void)applyMode:(NSInteger)index {
    SPKTrimResultMode mode = SPKTrimResultModeTrimmedVideo;
    if (index >= 0 && index < (NSInteger)self.availableModes.count) {
        mode = self.availableModes[index].integerValue;
    }
    // The change belongs to this image only.
    [self clearPendingEditedFrame];
    BOOL frameOnly = (mode == SPKTrimResultModeFrameOnly);
    BOOL audio = (mode == SPKTrimResultModeTrimmedAudio);
    // "Audio only" shows the sound. The chosen part stays the same.
    if (self.configuration.mediaKind == SPKTrimMediaKindVideo) {
        [self setAudioPresentation:audio];
    }
    if (frameOnly) {
        [self.player pause];
        self.isPlaying = NO;
        self.scrubber.frameOnlyMode = YES;
        [self seekToTime:self.scrubber.frameTime];
    } else {
        self.scrubber.frameOnlyMode = NO;
        [self seekToTime:self.scrubber.startTime];
    }
    [self updatePlaybackControls];
    [self updateTimeLabel];
    [self refreshDoneMenu];
    [self refreshTrailingTopBarItems];
    [self updateCropPreview];
}

- (void)updateTimeLabel {
    if (self.scrubber.isFrameOnlyMode) {
        NSString *suffix = self.pendingEditedFrameURL ? @"  •  edited" : @"";
        self.timeLabel.text = [NSString stringWithFormat:@"Frame • %@%@",
                                                         SPKTrimFormatTime(self.scrubber.frameTime), suffix];
        return;
    }
    NSTimeInterval dur = self.scrubber.endTime - self.scrubber.startTime;
    self.timeLabel.text = [NSString stringWithFormat:@"%@ – %@  •  %.1fs",
                                                     SPKTrimFormatTime(self.scrubber.startTime),
                                                     SPKTrimFormatTime(self.scrubber.endTime),
                                                     dur];
}

#pragma mark - SPKTrimScrubberViewDelegate

- (void)trimScrubberDidBeginInteraction:(SPKTrimScrubberView *)scrubber {
    self.scrubberInteracting = YES;
    if (self.isPlaying) {
        [self.player pause];
        self.isPlaying = NO;
        [self updatePlaybackControls];
    }
}

- (void)trimScrubber:(SPKTrimScrubberView *)scrubber didChangeStartTime:(NSTimeInterval)startTime {
    [self seekToTime:startTime];
    [self updateTimeLabel];
}

- (void)trimScrubber:(SPKTrimScrubberView *)scrubber didChangeEndTime:(NSTimeInterval)endTime {
    [self seekToTime:endTime];
    [self updateTimeLabel];
}

- (void)trimScrubber:(SPKTrimScrubberView *)scrubber didScrubToTime:(NSTimeInterval)time {
    [self seekToTime:time];
    [self updateTimeLabel];
}

- (void)trimScrubberDidEndInteraction:(SPKTrimScrubberView *)scrubber {
    self.scrubberInteracting = NO;
}

#pragma mark - Actions

- (void)cancelTapped {
    [self.player pause];
    [self finishWithResult:nil];
}

// The editor closes right away; the file is made afterwards, with a progress message.
- (UIMenu *)buildDoneMenu {
    // A sound goes to Files, since Photos refuses it.
    BOOL audioMode = ([self currentSelectedMode] == SPKTrimResultModeTrimmedAudio);
    NSMutableArray<UIMenuElement *> *children = [NSMutableArray array];
    __weak typeof(self) weakSelf = self;
    for (SPKTrimDoneOption *option in self.configuration.doneOptions) {
        NSString *title = option.title;
        NSString *identifier = option.identifier;
        NSString *iconName = option.iconName;
        if (audioMode) {
            if ([identifier isEqualToString:@"photos"] || [identifier isEqualToString:@"files"]) {
                title = @"Save audio to Files";
                identifier = @"files";
                iconName = @"audio_download";
            } else if ([identifier isEqualToString:@"share"]) {
                title = @"Share audio";
            } else if ([identifier isEqualToString:@"clipboard"]) {
                title = @"Copy audio";
            } else if ([identifier isEqualToString:@"gallery"]) {
                title = @"Save audio to Gallery";
            }
        }
        UIImage *image = iconName.length > 0
                             ? [SPKAssetUtils menuIconNamed:iconName]
                             : nil;
        UIAction *action = [UIAction actionWithTitle:title
                                               image:image
                                          identifier:nil
                                             handler:^(__unused UIAction *a) {
                                                 [weakSelf finishWithDestinationTag:identifier];
                                             }];
        [children addObject:action];
    }
    return [UIMenu menuWithTitle:@"" children:children];
}

// The chosen mode.
- (SPKTrimResultMode)currentSelectedMode {
    if (self.availableModes.count > 1) {
        NSInteger i = self.modeChips.selectedIndex;
        if (i >= 0 && i < (NSInteger)self.availableModes.count) {
            return self.availableModes[i].integerValue;
        }
    } else if (self.availableModes.count == 1) {
        return self.availableModes.firstObject.integerValue;
    }
    return (self.configuration.mediaKind == SPKTrimMediaKindAudio)
               ? SPKTrimResultModeTrimmedAudio
               : SPKTrimResultModeTrimmedVideo;
}

// The menu depends on the mode.
- (void)refreshDoneMenu {
    if (self.doneMenuItem)
        self.doneMenuItem.menu = [self buildDoneMenu];
}

- (void)doneTapped {
    [self finishWithDestinationTag:nil];
}

- (void)finishWithDestinationTag:(NSString *)destinationTag {
    [self.player pause];
    self.isPlaying = NO;

    SPKTrimResultMode currentMode = [self currentSelectedMode];

    SPKTrimResult *result;
    if (currentMode == SPKTrimResultModeFrameOnly) {
        result = [SPKTrimResult requestWithMode:SPKTrimResultModeFrameOnly
                                      sourceURL:self.configuration.sourceURL
                                   startSeconds:self.scrubber.frameTime
                                durationSeconds:0.0];
        // The changed image is used as it is. It is deleted later.
        if (self.pendingEditedFrameURL) {
            result.outputURL = self.pendingEditedFrameURL;
            self.pendingEditedFrameURL = nil;
        }
    } else if (currentMode == SPKTrimResultModeTrimmedAudio) {
        result = [SPKTrimResult requestWithMode:SPKTrimResultModeTrimmedAudio
                                      sourceURL:self.configuration.sourceURL
                                   startSeconds:self.scrubber.startTime
                                durationSeconds:(self.scrubber.endTime - self.scrubber.startTime)];
    } else {
        result = [SPKTrimResult requestWithMode:SPKTrimResultModeTrimmedVideo
                                      sourceURL:self.configuration.sourceURL
                                   startSeconds:self.scrubber.startTime
                                durationSeconds:(self.scrubber.endTime - self.scrubber.startTime)];
        result.crop = self.pendingCrop;
    }
    result.destinationTag = destinationTag;
    [self finishWithResult:result];
}

#pragma mark - Finish

- (void)failWithMessage:(NSString *)message {
    SPKNotify(@"spk.trim.editor", @"Trim failed", message, @"error_filled", SPKNotificationToneError);
}

- (void)finishWithResult:(SPKTrimResult *)result {
    if (self.finished)
        return;
    self.finished = YES;
    void (^completion)(SPKTrimResult *_Nullable) = self.completion;
    [self dismissViewControllerAnimated:YES
                             completion:^{
                                 if (completion)
                                     completion(result);
                             }];
}

@end
