#pragma once

#import "../UI/SPKChrome.h"
#import "../Downloads/SPKDownloadTypes.h"
#import "ActionButtonLookupUtils.h"
#import <UIKit/UIKit.h>

@class SPKGallerySaveMetadata;

typedef NS_ENUM(NSInteger, SPKActionButtonSource) {
    SPKActionButtonSourceFeed = 1,
    SPKActionButtonSourceReels = 2,
    SPKActionButtonSourceStories = 3,
    SPKActionButtonSourceDirect = 4,
    SPKActionButtonSourceProfile = 5,
    SPKActionButtonSourceInstants = 6
};

FOUNDATION_EXPORT NSString *const kSPKActionNone;
FOUNDATION_EXPORT NSString *const kSPKActionDownloadLibrary;
FOUNDATION_EXPORT NSString *const kSPKActionDownloadShare;
FOUNDATION_EXPORT NSString *const kSPKActionCopyDownloadLink;
FOUNDATION_EXPORT NSString *const kSPKActionCopyMedia;
FOUNDATION_EXPORT NSString *const kSPKActionDownloadGallery;
FOUNDATION_EXPORT NSString *const kSPKActionTrimSave;
FOUNDATION_EXPORT NSString *const kSPKActionEditSave;
FOUNDATION_EXPORT NSString *const kSPKActionDownloadAudio;
FOUNDATION_EXPORT NSString *const kSPKActionDownloadAudioShare;
FOUNDATION_EXPORT NSString *const kSPKActionDownloadAudioGallery;
FOUNDATION_EXPORT NSString *const kSPKActionPlayAudio;
FOUNDATION_EXPORT NSString *const kSPKActionCopyAudioURL;
FOUNDATION_EXPORT NSString *const kSPKActionDownloadAll;
FOUNDATION_EXPORT NSString *const kSPKActionDownloadAllLibrary;
FOUNDATION_EXPORT NSString *const kSPKActionDownloadAllShare;
FOUNDATION_EXPORT NSString *const kSPKActionDownloadAllGallery;
FOUNDATION_EXPORT NSString *const kSPKActionDownloadAllClipboard;
FOUNDATION_EXPORT NSString *const kSPKActionDownloadAllLinks;
FOUNDATION_EXPORT NSString *const kSPKActionExpand;
FOUNDATION_EXPORT NSString *const kSPKActionViewThumbnail;
FOUNDATION_EXPORT NSString *const kSPKActionCopyCaption;
FOUNDATION_EXPORT NSString *const kSPKActionCopyLink;
FOUNDATION_EXPORT NSString *const kSPKActionOpenTopicSettings;
FOUNDATION_EXPORT NSString *const kSPKActionDeletedMessagesLog;
FOUNDATION_EXPORT NSString *const kSPKActionRepost;
FOUNDATION_EXPORT NSString *const kSPKActionToggleStorySeenUserRule;
FOUNDATION_EXPORT NSString *const kSPKActionToggleStoryAutoSaveUserRule;
FOUNDATION_EXPORT NSString *const kSPKActionToggleDirectAutoSaveThreadRule;
FOUNDATION_EXPORT NSString *const kSPKActionToggleInstantsAutoSaveUserRule;
FOUNDATION_EXPORT NSString *const kSPKActionToggleProfileStorySeenUserRule;
FOUNDATION_EXPORT NSString *const kSPKActionToggleProfileMessagesSeenUserRule;
FOUNDATION_EXPORT NSString *const kSPKActionStoryMentionsSheet;
FOUNDATION_EXPORT NSString *const kSPKActionProfileCopyInfo;
FOUNDATION_EXPORT NSString *const kSPKActionProfileCopyID;
FOUNDATION_EXPORT NSString *const kSPKActionProfileCopyUsername;
FOUNDATION_EXPORT NSString *const kSPKActionProfileCopyName;
FOUNDATION_EXPORT NSString *const kSPKActionProfileCopyBio;
FOUNDATION_EXPORT NSString *const kSPKActionProfileCopyLink;
FOUNDATION_EXPORT NSString *const kSPKActionInstantsMarkSeen;
FOUNDATION_EXPORT NSString *const SPKActionButtonConfigurationDidChangeNotification;

@interface SPKActionMenuButton : SPKChromeButton
/// The button is always as visible as this view.
@property (nonatomic, weak, nullable) UIView *spk_alphaSource;
@end

typedef id _Nullable (^SPKActionButtonMediaResolver)(id context);
typedef NSInteger (^SPKActionButtonIndexResolver)(id context);
typedef NSString *_Nullable (^SPKActionButtonCaptionResolver)(id context, id _Nullable media, NSArray *entries, NSInteger currentIndex);
typedef BOOL (^SPKActionButtonRepostHandler)(id context);
typedef BOOL (^SPKActionButtonVisibilityResolver)(id context, NSString *identifier, id _Nullable media, NSArray *entries, NSInteger currentIndex);

@interface SPKActionButtonContext : NSObject
@property (nonatomic, assign) SPKActionButtonSource source;
@property (nonatomic, weak, nullable) UIView *view;
@property (nonatomic, weak, nullable) UIViewController *controller;
@property (nonatomic, assign) NSInteger currentIndexOverride;
@property (nonatomic, strong, nullable) id mediaOverride;
@property (nonatomic, copy, nullable) NSString *settingsTitle;
@property (nonatomic, copy, nullable) NSArray<NSString *> *supportedActions;
@property (nonatomic, copy, nullable) SPKActionButtonMediaResolver mediaResolver;
@property (nonatomic, copy, nullable) SPKActionButtonMediaResolver bulkMediaResolver;
@property (nonatomic, copy, nullable) SPKActionButtonIndexResolver currentIndexResolver;
@property (nonatomic, copy, nullable) SPKActionButtonCaptionResolver captionResolver;
@property (nonatomic, copy, nullable) SPKActionButtonRepostHandler repostHandler;
@property (nonatomic, copy, nullable) SPKActionButtonVisibilityResolver visibilityResolver;
@end

#ifdef __cplusplus
extern "C" {
#endif
UIButton *SPKActionButtonWithTag(UIView *container, NSInteger tag);
void SPKApplyButtonStyle(UIButton *button, SPKActionButtonSource source);
BOOL SPKIsDirectVisualViewerAncestor(UIView *view);
// YES from the opening of a menu to the end of its closing. The button must not be touched
// meanwhile, since iOS animates a copy of it.
BOOL SPKActionButtonMenuIsTransitioning(UIView *button);
void SPKConfigureActionButton(UIButton *button, SPKActionButtonContext *context);
SPKActionButtonContext *SPKActionButtonContextFromButton(UIButton *button);
NSString *SPKActionButtonTitleForIdentifier(NSString *identifier);
UIImage *SPKActionButtonMenuIconForIdentifier(NSString *identifier);
// The icon of the button when a tap opens the menu.
NSString *SPKActionButtonOpenMenuIconName(void);
/// The action chosen for a tap, under its name of today. kSPKActionNone opens the menu.
NSString *_Nullable SPKSavedTapActionForSource(SPKActionButtonSource source);
BOOL SPKExecuteActionIdentifier(NSString *identifier, SPKActionButtonContext *context, BOOL isDefaultTap);
/// Whether a message shows while the 4K versions are looked for. Always for "Edit and save",
/// which has no option for it.
BOOL SPKActionShowsCandidateFetchPill(NSString *identifier);
/// Finds the photo, the video and their details as a manual save would. Used by auto-save. NO
/// when there is neither.
BOOL SPKResolveGalleryDownloadForMedia(id _Nullable media,
                                       SPKActionButtonSource source,
                                       NSString *_Nullable fallbackUsername,
                                       NSURL *_Nullable *_Nullable outPhotoURL,
                                       NSURL *_Nullable *_Nullable outVideoURL,
                                       SPKGallerySaveMetadata *_Nullable *_Nullable outMetadata);
NSArray<NSString *> *SPKConfiguredBulkActionIdentifiersForSource(SPKActionButtonSource source);
/// Downloads several photos or videos, such as a carousel, with the usual quality options. NO
/// when one of them cannot be found.
BOOL SPKPerformBulkDownloadForMediaObjects(NSArray *mediaObjects,
                                           SPKActionButtonSource source,
                                           NSString *_Nullable username,
                                           id _Nullable parentMedia,
                                           NSString *identifier,
                                           UIViewController *_Nullable presenter,
                                           UIView *_Nullable anchorView,
                                           SPKDownloadSourceSurface surface);
NSArray *SPKActionButtonCarouselChildren(id _Nullable media);
void SPKArmPendingRepostFeedback(SPKActionButtonContext *context);
NSDictionary<NSString *, NSString *> *_Nullable SPKConsumePendingRepostFeedback(SPKActionButtonSource source);
void SPKPauseStoryPlaybackFromOverlaySubview(UIView *overlayView);
void SPKResumeStoryPlaybackFromOverlaySubview(UIView *overlayView);
#ifdef __cplusplus
}
#endif
