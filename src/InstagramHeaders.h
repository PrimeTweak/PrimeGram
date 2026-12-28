#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <CoreMedia/CoreMedia.h>
#import <AVFoundation/AVFoundation.h>
#import <CoreLocation/CoreLocation.h>

// Declared first, so any class below can refer to another one.
@class IGAccountSwitcher;
@class IGActionableConfirmationToastView;
@class IGActionableConfirmationToastViewModel;
@class IGAppCoordinator;
@class IGAudioStatusAnnouncer;
@class IGBadgedNavigationButton;
@class IGBaseMedia;
@class IGBrowserController;
@class IGBrowserNavigationController;
@class IGBrowserSession;
@class IGCommentCell;
@class IGCommentRichCaptionView;
@class IGCommentThreadConfiguration;
@class IGCommentThreadViewController;
@class IGCoreTextView;
@class IGCreationActionBarButton;
@class IGCreationActionBarLabeledButton;
@class IGDSMenuItem;
@class IGDSSegmentedPillBarView;
@class IGDate;
@class IGDirectAggregatedMediaViewerViewController;
@class IGDirectCommandSystemResult;
@class IGDirectCommandSystemRow;
@class IGDirectCommandSystemViewModel;
@class IGDirectGatingService;
@class IGDirectInboxCameraMediaCoordinator;
@class IGDirectInboxCameraMediaFeature;
@class IGDirectInboxHeaderCellViewModel;
@class IGDirectInboxNavigationHeaderView;
@class IGDirectInboxSuggestedThreadCellViewModel;
@class IGDirectInboxSwiftViewController;
@class IGDirectInboxViewController;
@class IGDirectLeftAlignedTitleView;
@class IGDirectMediaPickerConfig;
@class IGDirectRecipientCellViewModel;
@class IGDirectRecipientListViewController;
@class IGDirectShareRecipient;
@class IGDirectThreadThemePickerOption;
@class IGDirectThreadViewController;
@class IGDirectThreadViewDrawingViewController;
@class IGDirectTypingStatus;
@class IGDirectTypingStatusService;
@class IGDirectVisualMessage;
@class IGDirectVisualMessageViewerController;
@class IGDiscoveryGridItem;
@class IGExploreChipBarView;
@class IGExploreGridViewController;
@class IGExploreViewController;
@class IGFeedItem;
@class IGFeedItemHeaderCoreTextView;
@class IGFeedItemMediaCell;
@class IGFeedItemPagePhotoCell;
@class IGFeedItemTextCell;
@class IGFeedItemUFICell;
@class IGFeedItemVideoView;
@class IGFeedPhotoView;
@class IGFollowButtonViewConfiguration;
@class IGFriendsMapSecondaryButtonsStackView;
@class IGGalleryAssetProvider;
@class IGGalleryDataSource;
@class IGGalleryImageStickerView;
@class IGGalleryVideoStickerModel;
@class IGGalleryVideoStickerView;
@class IGHomeFeedHeaderView;
@class IGImageSpecifier;
@class IGImageView;
@class IGInstagramAppDelegate;
@class IGLabelItemViewModel;
@class IGLabelSupplementaryView;
@class IGLiquidGlassInteractiveTabBar;
@class IGLocationManager;
@class IGMainAppScrollingContainerViewController;
@class IGMainAppSurfaceIntent;
@class IGMedia;
@class IGPageMediaView;
@class IGPhoto;
@class IGPostItem;
@class IGPresenceManager;
@class IGPresencePeriodicScheduler;
@class IGProfileConfig;
@class IGProfilePictureImageView;
@class IGProfileViewController;
@class IGQuickSnapExperimentationHelper;
@class IGQuickSnapPresentationManager;
@class IGRefreshControl;
@class IGRepostModel;
@class IGSearchBar;
@class IGSearchBarDonutButton;
@class IGSearchResultViewModel;
@class IGSeeAllItemConfiguration;
@class IGShimmeringGridView;
@class IGStatefulVideoPlayer;
@class IGStickerGalleryViewController;
@class IGStoriesMidcardsController;
@class IGStoryColorPaletteView;
@class IGStoryEyedropperToggleButton;
@class IGStoryFullscreenDefaultFooterView;
@class IGStoryFullscreenOverlayView;
@class IGStoryFullscreenSectionController;
@class IGStoryMediaCompositionEditingViewController;
@class IGStoryMediaSeenStateStore;
@class IGStoryPogSeenStateStore;
@class IGStorySeenStateStore;
@class IGStoryStickerTrayViewController;
@class IGStoryTextEntryViewController;
@class IGStoryTrayViewModel;
@class IGStoryVideoView;
@class IGStoryViewerDataStore;
@class IGStoryViewerItemSeenReporter;
@class IGStoryViewerViewController;
@class IGStoryViewerViewModel;
@class IGStoryViewersListViewController;
@class IGStyledString;
@class IGSundialFeedViewController;
@class IGSundialViewerCarouselCell;
@class IGSundialViewerPhotoCell;
@class IGSundialViewerVerticalUFI;
@class IGSundialViewerVideoCell;
@class IGTabBarButton;
@class IGTabBarController;
@class IGTabBarControllerSwipeCoordinator;
@class IGTabBarViewControllerManager;
@class IGTallNavigationBarView;
@class IGTapButton;
@class IGThreadedLocationManager;
@class IGUFIButtonBarView;
@class IGUFIButtonWithCountsView;
@class IGUFIInteractionCountsView;
@class IGURLHandler;
@class IGUnifiedVideoCaptionView;
@class IGUnifiedVideoCollectionView;
@class IGUser;
@class IGUserReference;
@class IGUserSession;
@class IGVideo;
@class IGVideoClip;
@class IGViewController;
@class IGWindow;
@class _TtC19IGSundialAutoScroll19IGSundialAutoScroll;
@class _TtC19IGSundialFeedFooter24IGSundialViewerBottomBar;
@class _TtC19IGSundialFeedFooter30IGSundialViewerBottomBarConfig;
@class _TtC19IGSundialFeedFooter37IGSundialViewerBottomBarCommentConfig;
@class _TtC19IGSundialFeedFooter42IGSundialViewerBottomBarCommentContentView;
@class _TtC27IGGalleryDestinationToolbar31IGGalleryDestinationToolbarView;
@class _TtC29IGConsumerSubsStoryPeekPlugin30IGConsumerSubsStoryPeekManager;
@class _TtC32IGSundialOrganicCTAContainerView32IGSundialOrganicCTAContainerView;
#include <objc/NSObject.h>

#ifdef __cplusplus
#define _Bool bool
#endif

@interface NSURL ()
@end

@interface IGActionableConfirmationToastViewModel : NSObject {
    NSString *_text_annotatedTitleText;
    NSString *_text_annotatedSubtitleText;
}
@end

// Instagram's own banner, used for every message of PrimeGram.
@interface IGActionableConfirmationToastView : UIView
- (void)configureWithViewModel:(id)model;
@end

@interface IGActionSheetController : UIViewController
@property (readonly, nonatomic) UIView *contentContainerView;
@property (readonly, nonatomic) UIView *overlayView;
@end

@interface IGViewController : UIViewController
@end

@interface IGDSDefaultPartialModalSheetViewController : UIViewController
- (void)_didPan:(UIPanGestureRecognizer *)pan; // target of _verticalPanGesture
- (BOOL)disablePanToClose;
- (BOOL)disableVerticalPan;
- (unsigned long long)targetSheetState; // 0 closed, 1 partial, 2 expanded
@end

@interface IGShimmeringGridView : UIView
@end

@interface IGExploreGridViewController : IGViewController
- (void)spk_updateExploreGridVisibility;
@end

@interface UIImage ()
- (NSString *)ig_imageName;
@end

// Instagram offers no way to create one from Objective-C, so its variables are filled directly.
@interface IGUserReference : NSObject
- (nullable NSString *)pk;
- (nullable NSString *)username;
- (nullable id)user;
@end

@interface IGURLHandler : NSObject
+ (BOOL)openInternalURL:(id)url presentationConfig:(nullable id)config controller:(nullable id)controller animated:(BOOL)animated userSession:(id)session annotation:(nullable id)annotation;
+ (void)openURL:(id)url userSession:(id)session completionHandler:(nullable id /* block */)handler;
@end

@interface IGProfileConfig : NSObject
- (instancetype)initWithUserReference:(id)userReference userSession:(id)userSession previousAnalyticsModule:(nullable NSString *)module;
- (instancetype)initWithUserReference:(id)userReference userSession:(id)userSession;
@end

@interface IGProfileViewController : UIViewController
- (instancetype)initWithConfiguration:(id)configuration accountSwitcherPresenter:(nullable id)presenter isMainProfileSurface:(BOOL)isMainProfileSurface;
- (id)user;
@end

// Profile header stat (posts / followers / following). The count arrives pre-formatted.
@interface IGStatButton : UIControl
- (void)setCount:(id)count;
@end

@interface IGLiquidGlassInteractiveTabBar : UIView
- (instancetype)initWithFrame:(CGRect)frame;
- (void)setConfig:(id)config;
@end

@interface IGTabBarController : UIViewController
@property (readonly, nonatomic) UIView *tabBar;
@property (readonly, nonatomic) UIViewController *selectedViewController;
- (void)_exploreButtonLongPressed:(id)gesture;
- (void)_updateTabBarVisibilityForController:(id)controller;
- (id)_buttonForTabBarSurface:(id)surface;
- (IGMainAppSurfaceIntent *)selectedTabBarSurface;
- (void)_createAndConfigureReelsButtonIfNeeded;
- (void)_timelineButtonPressed;
- (void)_discoverVideoButtonPressed;
- (void)_directInboxButtonPressed;
- (void)_exploreButtonPressed;
- (void)_profileButtonPressed;
- (UINavigationController *)discoverVideoNavigationController;
- (UINavigationController *)navigationViewControllerForAppSurfaceIntent:(IGMainAppSurfaceIntent *)intent;
- (void)setSelectedTabBarSurface:(IGMainAppSurfaceIntent *)surface animated:(BOOL)animated;
@end

@interface IGMainAppScrollingContainerViewController : UIViewController
@end

@interface IGDirectInboxNavigationHeaderView : UIView
@property (readonly, nonatomic) UIButton *messageButton;
@end

@interface IGTallNavigationBarView : UIView
@end

@interface UIView (RCTViewUnmounting)
@property (retain, nonatomic) UIViewController *viewController;
@end

@interface IGImageSpecifier : NSObject
@property (readonly, nonatomic) NSURL *url;
@end

@interface IGVideo : NSObject
- (id)allVideoURLs;
@end

@interface IGPhoto : NSObject
- (id)imageURLForWidth:(CGFloat)width;
@end

@interface IGBaseMedia : NSObject
@property (retain, nonatomic) id explorePostInFeed;
@end

@interface IGMedia : IGBaseMedia
@property (readonly) IGVideo *video;
@property (readonly) IGPhoto *photo;
- (BOOL)isClipsMedia;
@end

@interface IGPageMediaView : UIView
@property (readonly) NSMutableArray<IGPostItem *> *items;
@end

@interface IGFeedItem : NSObject
@property long long likeCount;
@property (readonly) IGVideo *video;
- (BOOL)isSponsored;
@end

@interface IGImageView : UIImageView
@property (retain, nonatomic) IGImageSpecifier *imageSpecifier;
@end

@interface IGFeedItemPagePhotoCell : UICollectionViewCell
@property (nonatomic, strong) id post;
@property (nonatomic, strong) IGPostItem *pagePhotoPost;
@end

@interface IGFeedItemMediaCell : UICollectionViewCell
@property (retain, nonatomic) IGMedia *post;
@end

@interface IGFeedPhotoView : UIView
@property (nonatomic, strong) id delegate;
@end

@interface IGFeedItemVideoView : UIView
@property (nonatomic, strong) id delegate;
@end


@interface IGSundialViewerVideoCell : UIView
@property (readonly, nonatomic) IGMedia *video;
@end

@interface IGSundialViewerPhotoCell : UIView
@end

@interface IGSundialViewerCarouselCell : UIView
@end

@interface IGStatefulVideoPlayer : NSObject
- (void)playWithReason:(long long)reason callsiteContext:(id)context;
- (void)seekToTime:(double)time preciseTime:(BOOL)preciseTime;
@end

@interface IGStoryFullscreenSectionController : NSObject
@property (nonatomic, strong, readwrite) IGMedia *currentStoryItem;
- (BOOL)audioEnabled;
- (void)setAudioEnabled:(BOOL)enabled reason:(long long)reason;
- (void)didUpdateToObject:(id)object;
- (void)didSelectItemAtIndex:(long long)index;
- (id)overlayView;
@end

@interface IGStoriesMidcardsController : NSObject
- (void)fetchMidcards;
- (BOOL)_isEligibleForAYPromo;
@end

@interface IGStoryVideoView : UIView
@property (nonatomic, readonly) BOOL isAudioAvailable;
@end

@interface IGStoryFullscreenOverlayView : UIView
@end

// Its real parent is IGViewController; UIViewController is enough for the methods used here.
@interface IGStoryViewerViewController : UIViewController
@end

@interface IGDirectVisualMessageViewerController : UIViewController
+ (instancetype)sharedInstance;
- (BOOL)isAudioEnabledForSoundBehavior:(long long)behavior;
- (void)_announceForDeviceStateChangesIfNeededForAudioEnabled:(BOOL)enabled reason:(long long)reason;
- (void)scrollViewDidEndDecelerating:(id)scrollView;
@end

// The full-screen viewer of a photo or video in a chat.
@interface IGDirectAggregatedMediaViewerViewController : UIViewController
- (void)scrollViewDidEndDecelerating:(id)scrollView;
@end

// The reels viewer opened from a reel shared in a chat.
@interface IGDirectReplySundialFeedViewController : UIViewController
- (void)_handleShareButtonTap;
- (void)directReplySundialButtonTrayDidTapShareToThreadButton;
@end

@interface IGDirectVisualMessage : NSObject
- (id)rawVideo;
@end

@interface IGUser : NSObject
@property NSInteger followStatus;
@property (copy) NSString *username;
@end

@interface IGCoreTextView : UIView
@property (nonatomic, copy) IGStyledString *styledString;
@property (nonatomic, weak) id linkHandler;
@property (nonatomic, strong) NSString *text;
- (void)addHandleLongPress;                                     // new
- (void)handleLongPress:(UILongPressGestureRecognizer *)sender; // new
@end

@interface IGUserSession : NSObject
@property (readonly, nonatomic) IGUser *user;
@property (readonly, nonatomic) id audioStatusAnnouncing;
@end

@interface IGWindow : UIWindow
@property (nonatomic) __weak IGUserSession *userSession;
@end

@interface IGStyledString : NSObject
@property (retain, nonatomic) NSMutableAttributedString *attributedString;
- (void)appendString:(id)arg1;
- (void)setURL:(id)url range:(NSRange)range;
- (void)setColor:(id)color range:(NSRange)range;
@end

@interface IGInstagramAppDelegate : NSObject <UIApplicationDelegate>
@end

@interface IGTapButton : UIButton
- (void)setEDR:(_Bool)edr;
@end

// The list of people who viewed a story of the account. `_item` is that story.
@interface IGStoryViewersListViewController : UIViewController
@end

// The "Who viewed this story" header, where the search button goes.
@interface IGLabelSupplementaryView : UICollectionReusableView
@end

@interface IGLabelItemViewModel : NSObject
@end

@interface IGDirectInboxSuggestedThreadCellViewModel : NSObject
@end

// The chats of the inbox.
@interface IGDirectInboxListAdapterDataSource : NSObject
- (id)objectsForListAdapter:(id)adapter;
@end

// Aggregate unread counts behind the app's badges.
@interface IGBadgeData : NSObject
@property (readonly, nonatomic) unsigned long long directMessagesServerCalculated;
@property (readonly, nonatomic) NSNumber *directMessagesClientCalculated;
@end

@interface IGDirectInboxHeaderCellViewModel : NSObject
- (id)identifier;
- (id)title;
@end

@interface IGSearchResultViewModel : NSObject
- (id)title;
- (NSUInteger)itemType;
@end

@interface IGDirectShareRecipient : NSObject
- (NSString *)threadName;
- (BOOL)isBroadcastChannel;
- (BOOL)isMetaAiBot;
- (BOOL)isConnectedAIBot;
@end

// The share sheet's recipient grid, fed by its own IGListAdapter.
@interface IGDirectRecipientListViewController : UIViewController
@property (readonly, nonatomic) UICollectionView *collectionView;
@property (readonly, nonatomic) id listAdapter;
@end

@interface IGDirectRecipientCellViewModel : NSObject
- (id)recipient;
- (NSInteger)sectionType;
@end

// The title of a chat, with the "Active now" line under the name.
@interface IGDirectLeftAlignedTitleView : UIView
@property (nonatomic, retain) id titleViewModel;
- (id)delegate;
- (id)_currentSubtitleViewModel;
- (void)setTitleViewModel:(id)titleViewModel;
- (void)animationCoordinatorDidUpdate:(id)coordinator;
@end

// A chat row of the inbox. `socialContextText` is its "Active" line.
@interface IGDSSegmentedPillBarView : UIView
- (id)delegate;
- (CGSize)sizeThatFits:(CGSize)size expanded:(BOOL)expanded;
@end

@interface IGHomeFeedHeaderView : UIView
@end

@interface IGHomeFeedHeaderViewController
- (void)headerDidLongPressLogo:(id)arg1;
@end

@interface IGSearchBarDonutButton : UIView
@end

@interface IGDirectCommandSystemViewModel : NSObject
- (id)row;
@end

@interface IGDirectCommandSystemRow : NSObject
@end

@interface IGDirectCommandSystemResult : NSObject
- (id)title;
- (id)commandString;
@end

@interface IGUnifiedVideoCollectionView : UICollectionView
@end

@interface IGBadgedNavigationButton : UIView
- (void)addLongPressGestureRecognizer; // new
@end

@interface IGSearchBar : UIView
- (id)rightAccessoryButtonDelegate;
@end

// Builds the menu of a chat in the inbox, and opens the chat when its preview is tapped.
@interface _TtC24IGDirectInboxContextMenu35IGDirectInboxContextMenuCoordinator : NSObject
- (UICollectionView *)collectionView;
- (id)threadOpener;
@end

@interface _TtC40IGDirectInboxThreadNavigationCoordinator40IGDirectInboxThreadNavigationCoordinator : NSObject
- (void)handleThreadNavigationFrom:(id)threadKey threadSubtype:(NSUInteger)threadSubtype;
@end

@interface IGDirectThreadMetadata : NSObject
@property (readonly, nonatomic) NSUInteger threadSubtype;
@end

// A row of the inbox.
@interface IGDirectInboxThreadCellViewModel : NSObject
@property (readonly, nonatomic) id threadKey;
@property (readonly, nonatomic) IGDirectThreadMetadata *threadMetadata;
@end

@interface _TtC39IGDirectLightweightThreadViewController39IGDirectLightweightThreadViewController : UIViewController
- (id)initWithUserSession:(id)session threadId:(id)threadId shouldApplyThreadTheme:(BOOL)shouldApplyThreadTheme onLoadCompletion:(id)completion;
- (void)setShouldHideHeader:(BOOL)shouldHideHeader;
- (void)setShouldSkipScrollToNewMessagesSeparator:(BOOL)shouldSkip;
@end

@interface IGDirectMediaPickerConfig : NSObject
@end

@interface IGStoryEyedropperToggleButton : UIControl
@property (nonatomic, strong, readwrite) UIColor *color;

- (void)setPushedDown:(BOOL)pushedDown;

- (void)addLongPressGestureRecognizer; // new
@end

@interface IGStoryTextEntryViewController : UIViewController
- (void)textViewControllerDidUpdateWithColor:(id)color colorSource:(NSInteger)source textColorEffect:(id)effect;
@end

@interface IGStoryColorPaletteView : UIView
@end

@interface IGProfilePictureImageView : UIView
@property (nonatomic, readonly) IGUser *userGQL;
@end

@interface IGDiscoveryGridItem : NSObject
- (id)model;
@end

@interface _TtC27IGGalleryDestinationToolbar31IGGalleryDestinationToolbarView : UIView
@property (nonatomic, copy, readwrite) NSArray *tools;
@end

// Opens the preview of a story.
@interface _TtC29IGConsumerSubsStoryPeekPlugin30IGConsumerSubsStoryPeekManager : NSObject
@end

// The kind of story preview to open.
@interface IGStoryTrayController_objc : NSObject
- (id)initWithUserSession:(id)session
               dataController:(id)dataController
                   dataSource:(id)dataSource
               loggingContext:(id)loggingContext
              loggingDelegate:(id)loggingDelegate
                   entryPoint:(long long)entryPoint
     traySectionConfiguration:(id)sectionConfiguration
     storyViewerConfiguration:(id)viewerConfiguration
         controllerDataSource:(id)controllerDataSource
           controllerDelegate:(id)controllerDelegate;
@end

@interface _TtC31IGConsumerSubsStoryPeekManaging31IGConsumerSubsStoryPeekModeObjc : NSObject
+ (instancetype)peek;
@end

// Instagram's answer on whether a story can be previewed.
@interface _TtC31IGConsumerSubsStoryPeekManaging42IGConsumerSubsStoryPeekEligibilityDecision : NSObject
@property (nonatomic, readonly) BOOL isPeekEligible;
@property (nonatomic, readonly) BOOL isUpsellEligible;
- (instancetype)initWithIsPeekEligible:(BOOL)peekEligible isUpsellEligible:(BOOL)upsellEligible;
@end

// The long press on a post's profile picture.
@interface _TtC35IGFeedItemHeaderControllerStoryPeek46IGConsumerSubsStoryPeekFeedPostHeaderPresenter : NSObject
- (id)evaluateEligibilityWithReelViewModel:(id)model userSession:(id)session;
@end

@interface IGUFIInteractionCountsView : UIView
@end

@interface IGUFIButtonWithCountsView : UIView
@end

@interface IGLazyView : NSObject
@property (nonatomic) _Bool isHidden;
- (void)hide;
@end

@interface IGUFIButtonBarView : UIView
- (void)updateUFIWithButtonsConfig:(id)config interactionCountProvider:(id)provider;
@end

@interface IGSundialViewerVerticalUFI : UIView
// Native like control used as the source of the reel UFI's HDR/EDR tint.
@property (readonly, nonatomic) UIButton *ufiLikeButton;
- (void)didTapRepostButton;
- (void)didTapLikeButton;
@end

@interface IGMainAppSurfaceIntent : NSObject
- (id)tabStringFromSurfaceIntent;
@end

@interface IGSundialFeedViewController : UIViewController
- (void)finishPullToRefreshLoading;
@end

@interface IGRefreshControl : UIControl
@property (readonly, nonatomic) long long refreshState;
- (void)finishLoading;
@end

@interface IGDirectThreadViewDrawingViewController : UIViewController
- (void)drawingControls:controls didSelectColor:color;
@end

@interface IGFeedItemUFICell : UIView
- (void)UFIButtonBarDidTapOnRepost:(id)arg1;
@end

@interface IGStoryTrayViewModel : NSObject
@property (nonatomic, readonly) NSString *pk;
@property (nonatomic, readonly) BOOL isUnseenNux;
- (id)diffIdentifier;
@end

// The row of apps in the share sheet. `shareOptions` holds their numbers.
@interface _TtC22IGExternalShareOptions26IGExternalShareOptionsView : UIView
@property (nonatomic, copy) NSArray *shareOptions;
@end

@interface _TtC32IGSundialOrganicCTAContainerView32IGSundialOrganicCTAContainerView : UIView
@end

@interface IGCommentThreadViewController : UIViewController
// The comments, in the order they are shown.
- (NSArray *)objectsForListAdapter:(id)listAdapter;
@end

@interface IGSeeAllItemConfiguration : NSObject
@property (readonly, nonatomic) long long destination;
@end

@interface IGDSMenuItem : NSObject
@property (readonly, copy, nonatomic) NSString *title;
@end

@interface IGDirectThreadViewController : UIViewController
- (void)markLastMessageAsSeen;
@end

@interface IGTabBarButton : UIButton
- (void)addHandleLongPress; // new
@end

@interface IGStoryFullscreenDefaultFooterView : NSObject
@end

@interface IGDirectThreadThemePickerOption : NSObject
@end

@interface IGCreationActionBarLabeledButton : NSObject
@property (readonly, nonatomic) IGCreationActionBarButton *button;
@end

@interface IGCommentThreadConfiguration : NSObject
@end

@interface IGStickerGalleryViewController : UIViewController
@property (retain, nonatomic) NSArray *preferredMediaTypes;
@end

@interface IGGalleryDataSource : NSObject
@property (retain, nonatomic) NSArray *preferredMediaTypes;
@end

@interface IGGalleryAssetProvider : NSObject
@property (retain, nonatomic) NSArray *preferredMediaTypes;
@end

@interface IGGalleryImageStickerView : UIView
- (id)initWithImage:(id)image showStyleEducation:(_Bool)education isCroppingEnabled:(_Bool)enabled;
@end

@interface IGVideoClip : NSObject
@property (nonatomic) CMTime endTime;
@property (nonatomic) CMTimeRange compositionTimeRange;
@property (nonatomic) CGSize renderSize;
- (id)initWithAsset:(id)asset position:(long long)position sourceType:(long long)type;
- (id)initWithAsset:(id)asset position:(long long)position sourceType:(long long)type shouldBeSquare:(_Bool)square;
@end

@interface IGGalleryVideoStickerModel : NSObject
- (id)initWithVideoClip:(id)clip;
@end

@interface IGGalleryVideoStickerView : UIView
- (id)initWithModel:(id)model audioStatusAnnouncing:(id)audioStatus;
@end

@interface IGStoryMediaCompositionEditingViewController : UIViewController
@property (readonly, nonatomic) id stickerController;
- (void)didAddSticker:(id)sticker;
- (void)setEditingControlsOverlayViewHidden:(_Bool)hidden animated:(_Bool)animated;
/// Pauses and resumes the story being edited, which keeps playing behind a sheet.
- (void)pause;
- (void)play;
@end

@interface IGStoryStickerTrayViewController : UIViewController
@end

static BOOL is_iPad() {
    if ([(NSString *)[UIDevice currentDevice].model hasPrefix:@"iPad"]) {
        return YES;
    }
    return NO;
}

static UIViewController *_Nullable _topMostController(UIViewController *_Nonnull cont) {
    UIViewController *topController = cont;
    while (topController.presentedViewController) {
        topController = topController.presentedViewController;
    }
    if ([topController isKindOfClass:[UINavigationController class]]) {
        UIViewController *visible = ((UINavigationController *)topController).visibleViewController;
        if (visible) {
            topController = visible;
        }
    }
    return (topController != cont ? topController : nil);
}
static UIViewController *_Nonnull topMostController() {
    UIViewController *topController = [UIApplication sharedApplication].keyWindow.rootViewController;
    UIViewController *next = nil;
    while ((next = _topMostController(topController)) != nil) {
        topController = next;
    }
    return topController;
}

@interface IGAccountSwitcher : NSObject
- (long long)switchToUser:(id)user destinationAppSurface:(id)surface destinationURL:(id)url entryPoint:(long long)point loggingData:(id)data;
- (long long)switchToUserWithPK:(id)pk destinationAppSurface:(id)surface destinationURL:(id)url entryPoint:(long long)point loggingData:(id)data;
@end

// Instagram's follow button. Its class is written in Swift, so it is described by what it can
// do.
@protocol SPKIGFollowButtonConforming <NSObject>
- (instancetype)initWithViewConfiguration:(id)configuration;
- (void)setViewConfiguration:(id)configuration;
@property (nonatomic) long long buttonState;
@property (nonatomic, readonly) UILabel *titleLabel;
@property (nonatomic) double minimumWidth;
@end

// Decides what happens to a notification received while the app is open. Instagram shows only
// its own.
@interface IGAppCoordinator : NSObject
- (void)userNotificationCenter:(id)center willPresentNotification:(id)notification withCompletionHandler:(id)handler;
@end

@interface IGAudioStatusAnnouncer : NSObject
+ (instancetype)sharedInstance;
- (BOOL)isAudioEnabledForSoundBehavior:(long long)behavior;
- (void)_announceForDeviceStateChangesIfNeededForAudioEnabled:(BOOL)enabled reason:(long long)reason;
@end

// Its replacement, which Instagram turns on account by account.
@interface _TtC10IGAudioKit28IGModernAudioStatusAnnouncer : NSObject
- (void)skipColdStartIfApplicationIsActive;
- (void)didBecomeActive;
@end

// Settings that Instagram's servers choose for messages.
@interface IGDirectGatingService : NSObject
- (long long)activeNowGracePeriod;
@end

// One person typing in one chat.
@interface IGDirectTypingStatus : NSObject
@property (readonly, nonatomic) NSString *threadId;
@property (readonly, nonatomic) NSString *userPk;
@property (readonly, nonatomic) NSDate *sentDate;
@property (readonly, nonatomic) BOOL isActive;
@end

// Everyone who is typing, by chat.
@interface IGDirectTypingStatusService : NSObject
@property (readonly) NSDictionary *threadIdToTypingStatuses;
- (void)addListener:(id)listener;
@end

// The look of the follow button.
@interface IGFollowButtonViewConfiguration : NSObject
+ (instancetype)defaultButtonConfiguration;
@end

// Knows who is online. Its values answer "isActive".
@interface IGPresenceManager : NSObject
- (NSDictionary *)presenceStatesByUserPk;
@end

// The timer of IGPresenceManager.
@interface IGPresencePeriodicScheduler : NSObject
- (void)start;
- (void)stop;
@end

// The stories the viewer goes through when swiping from one person to the next.
@interface IGStoryViewerDataStore : NSObject
- (id)modelItems;
- (void)replaceModelItems:(id)items;
- (void)replaceModelItems:(id)items maxCount:(long long)count;
@end

@interface IGExploreChipBarView : UIView
- (void)configureWith:(id)topics;
- (CGSize)sizeThatFits:(CGSize)size expanded:(BOOL)expanded;
@end

@interface IGExploreViewController : IGViewController
- (void)spk_updateExploreShimmerVisibility;
@end

// One person's stories in the viewer. The id of an old highlight starts with
// "highlightRewind:".
@interface IGStoryViewerViewModel : NSObject
@property (nonatomic, readonly, copy) NSString *reelPK;
@end

@protocol IGSundialFeedSource <NSObject>
@property (readonly, nonatomic) BOOL isReelsHomeOrTab;
@end

@interface IGTabBarControllerSwipeCoordinator : NSObject
@end

@interface IGTabBarViewControllerManager : NSObject
@property (readonly, nonatomic) UINavigationController *savedCollectionsNavigationController;
@end

// What every version of Instagram's tab bar can do.
@protocol SPKTabBarViewRepresentable <NSObject>
@property (readonly, nonatomic) NSArray *buttons;
- (void)addTabButton:(id)button;
- (void)clearTabButtons;
- (void)setSelectedTabBarItemIndex:(NSInteger)index;
@end

// What Instagram's follow controller can do.
@protocol SPKFollowControlling <NSObject>
@property (nonatomic, readonly) BOOL canShowRelationshipSheetWhenFollowing;
// YES where the follow button becomes a Message button once followed.
@property (nonatomic, readonly) BOOL showMessageButtonWhenFollowing;
@end

// Where Instagram gets its fonts. The logo, story text and fixed-width numbers use other
// methods, left alone on purpose.
@interface UIFont (Instagram)
+ (UIFont *)ig_systemFontOfSize:(CGFloat)size weight:(CGFloat)weight;
+ (UIFont *)ig_systemFontOfSize:(CGFloat)size;
+ (UIFont *)ig_lightSystemFontOfSize:(CGFloat)size;
+ (UIFont *)ig_mediumSystemFontOfSize:(CGFloat)size;
+ (UIFont *)ig_semiboldSystemFontOfSize:(CGFloat)size;
+ (UIFont *)ig_boldSystemFontOfSize:(CGFloat)size;
+ (UIFont *)ig_heavySystemFontOfSize:(CGFloat)size;
+ (UIFont *)ig_italicSystemFontOfSize:(CGFloat)size;
+ (UIFont *)ig_systemDynamicFontOfSize:(CGFloat)size;
+ (UIFont *)ig_systemDynamicFontOfSize:(CGFloat)size weight:(CGFloat)weight;
+ (UIFont *)ig_lightSystemDynamicFontOfSize:(CGFloat)size;
+ (UIFont *)ig_semiboldSystemDynamicFontOfSize:(CGFloat)size;
+ (UIFont *)ig_boldSystemDynamicFontOfSize:(CGFloat)size;
+ (UIFont *)ig_heavySystemDynamicFontOfSize:(CGFloat)size;
@end

@interface UIViewController (FBIntentNavigation)
@end

// The auto scroll option of reels.
@interface _TtC19IGSundialAutoScroll19IGSundialAutoScroll : NSObject
- (void)setUserEnabled:(BOOL)enabled;
@end

@interface _TtC19IGSundialFeedFooter24IGSundialViewerBottomBar : UIView
@property (nonatomic, retain) _TtC19IGSundialFeedFooter30IGSundialViewerBottomBarConfig *config;
@end

// The bottom bar of a reel, with its comment field.
@interface _TtC19IGSundialFeedFooter30IGSundialViewerBottomBarConfig : NSObject
@end

@interface _TtC19IGSundialFeedFooter42IGSundialViewerBottomBarCommentContentView : UIView
@end

@interface _TtC19IGSundialFeedFooter37IGSundialViewerBottomBarCommentConfig : _TtC19IGSundialFeedFooter30IGSundialViewerBottomBarConfig
@end

// Repost carried by the reply sheet opened from a reel's repost bubble.
@interface IGRepostModel : NSObject
@property (readonly, copy, nonatomic) NSString *pk;
@property (readonly, copy, nonatomic) NSString *mediaId;
@property (readonly, copy, nonatomic) IGDate *createdAtDate;
@end

// The loading placeholder of a grid, which has its own tile shape.
typedef struct {
    CGFloat columnSpacing;
    CGFloat rowSpacing;
    UIEdgeInsets insets;
    CGFloat mediasPerRow;
    CGFloat aspectRatio;
    CGFloat cellCornerRadius;
} SPKGridLayoutConfiguration;

// Which stories have been seen. Every story ring reads it.
@interface IGStoryPogSeenStateStore : NSObject
- (id)latestSeenMediaDateForReelPK:(id)reelPK;
- (void)setLatestSeenMediaDate:(id)date forReelPK:(id)reelPK;
- (void)setLatestSeenMediaDateForceUpdate:(id)date forReelPK:(id)reelPK;
- (void)archive;
@end

@interface IGStoryMediaSeenStateStore : NSObject
- (void)setSeenMediaId:(id)mediaId forReelPK:(id)reelPK;
@end

@interface IGStorySeenStateStore : NSObject
- (void)addSeenDateForStoryItem:(id)item reelPK:(id)reelPK;
- (void)removeSeenMediaIds:(id)mediaIds forReelPk:(id)reelPK;
@end

// Reports a story as seen.
@interface IGStoryViewerItemSeenReporter : NSObject
- (void)reportSeenItem:(id)item sectionController:(id)sectionController;
@end

@interface IGDirectInboxViewController : UIViewController
@end

// The inbox screen.
@interface IGDirectInboxSwiftViewController : UIViewController
@end

// Shows the Instants at the top of the inbox.
@interface IGDirectInboxCameraMediaCoordinator : NSObject
- (void)tryShowQuickSnapPeek;
@end

// Places the Instants at the top of the inbox.
@interface IGDirectInboxCameraMediaFeature : NSObject
- (UIViewController *)viewControllerForCameraMediaCoordinator;
@end

// Swift class; its class methods are @objc thunks, so only ObjC call sites see a hook.
@interface IGQuickSnapExperimentationHelper : NSObject
+ (BOOL)isQuicksnapEnabledInInbox:(id)session;
@end

// Swift class; its card view is shared by the Direct inbox and the profile corner stack.
@interface IGQuickSnapPresentationManager : NSObject
@property (readonly, nonatomic) UIView *cardView;
@end

// Category on IGUserSession in Instagram; respondsToSelector: before calling.
@interface IGUserSession (SPKQuickSnapPresentation)
- (IGQuickSnapPresentationManager *)quickSnapPresentationManager;
@end

// Instagram's in-app browser: the session is the request, the controller shows it.
@interface IGBrowserSession : NSObject
@property (readonly) id webAuthenticationRequest;
@property (retain, nonatomic) NSNumber *leadGenFormId;
@end

@interface IGBrowserController : NSObject
- (void)presentBrowserWithBrowserSession:(IGBrowserSession *)session viewController:(UIViewController *)controller presentingPanGesture:(id)gesture forceFreshLoad:(BOOL)forceFreshLoad;
@end

@interface IGBrowserNavigationController : UINavigationController
@property (readonly, nonatomic) IGBrowserSession *browserSession;
@end

// Swift class IGCommentCells.IGCommentCell, resolved at runtime.
@interface IGCommentCell : UIView
@property (readonly, nonatomic) UIView *commentView;
- (void)bindViewModel:(id)viewModel;
@end

// The caption sheet of a post or a reel.
@interface IGCommentRichCaptionView : UIView
- (void)configureWith:(id)viewModel;
- (void)setCoreTextLinkHandler:(id)handler;
@end

@interface IGFeedItemHeaderCoreTextView : UIView
@property (nonatomic, copy) IGStyledString *styledString;
@end

@interface IGFeedItemTextCell : UIView
@property (readonly, nonatomic) IGCoreTextView *coreTextView;
@property (readonly, nonatomic) IGStyledString *styledString;
- (void)setStyledString:(IGStyledString *)styledString;
- (void)updateStyledString;
@end

@interface IGUnifiedVideoCaptionView : UIView
@property (retain, nonatomic) id viewModel;
- (CGSize)sizeThatFits:(CGSize)size;
- (void)prepareForAnimationToExpansionPercentage:(double)percentage;
@end

// Instagram's location: the first class reads the phone, the second keeps the last position for
// the Friends Map.
@interface IGThreadedLocationManager : NSObject <CLLocationManagerDelegate>
@property (readonly, copy, nonatomic) CLLocation *location;
- (void)locationManager:(CLLocationManager *)manager didUpdateLocations:(NSArray<CLLocation *> *)locations;
@end

@interface IGLocationManager : NSObject
@property (retain) CLLocation *lastLocation;
- (void)locationManager:(id)manager didUpdateLocations:(NSArray<CLLocation *> *)locations;
@end

// The round buttons of the Friends Map.
@interface IGFriendsMapSecondaryButtonsStackView : UIView
- (void)didTapLocateButton;
@end
