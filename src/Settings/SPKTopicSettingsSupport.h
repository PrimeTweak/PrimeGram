#import <UIKit/UIKit.h>

#import "../Shared/ActionButton/ActionButtonCore.h"
#import "../Shared/ActionButton/SPKActionMenuSection.h"
#import "SPKSetting.h"

@class SPKSettingsPictureView;

// Order of the rows: switches, menus of switches, choices, pages, then actions. A row that
// depends on another sits under it and is hidden while that one is off.

NS_ASSUME_NONNULL_BEGIN

NSDictionary *SPKTopicSection(NSString *header, NSArray *rows, NSString *_Nullable footer);
/// The rows drawn by the picture. The search and backups still see them. `sharedRows` belong to
/// another page.
NSDictionary *SPKTopicPictureSection(NSArray *rows, NSArray *sharedRows, SPKSettingsPictureView * (^makePicture)(void));
/// The rows of a picture section.
FOUNDATION_EXPORT NSString *const SPKTopicSectionPictureKey;
FOUNDATION_EXPORT NSString *const SPKTopicSectionSharedRowsKey;
/// The setting that a page row shows as On or Off.
FOUNDATION_EXPORT NSString *const SPKSettingMasterSwitchKey;
/// A switch named after what it shows, over a setting that hides it. `keywords` keep the word
/// "hide" for the search.
SPKSetting *SPKVisibleSwitchSetting(NSString *title, NSString *iconName, NSString *hidingKey, NSString *_Nullable keywords);
/// The action button on a picture: a second way to its switch.
SPKSetting *SPKActionButtonPictureSetting(NSString *enabledKey);
FOUNDATION_EXPORT CGFloat const SPKSettingsCellIconPointSize;
UIImage *SPKSettingsIcon(NSString *name);
UIImage *SPKSettingsSystemIcon(NSString *name, CGFloat pointSize, UIImageSymbolWeight weight);
SPKSetting *SPKSettingApplyIconTint(SPKSetting *setting, UIColor *_Nullable tintColor);
SPKSetting *SPKSettingApplySelectedMenuIcon(SPKSetting *setting, UIImage *_Nullable fallbackIcon);
SPKSetting *SPKTopicNavigationSetting(NSString *title, NSString *iconName, CGFloat iconSize, NSArray *sections);
/// One row that opens the action button's settings and shows On or Off.
SPKSetting *SPKActionButtonRowSetting(NSString *enabledKey, NSArray<SPKSetting *> *rows);

SPKSetting *SPKActionButtonDefaultActionNavigationSetting(SPKActionButtonSource source);
SPKSetting *SPKActionButtonConfigurationNavigationSetting(SPKActionButtonSource source, NSString *topicTitle);
UIMenu *SPKReelsTapControlMenu(void);
UIMenu *SPKReelsAutoScrollDefaultMenu(void);
UIMenu *SPKMainFeedModeMenu(void);
UIMenu *SPKSeenButtonPositionMenu(void);
UIMenu *SPKHiddenChatsRevealResetMenu(void);
UIMenu *SPKLastActiveFormatMenu(void);
UIMenu *SPKLiquidGlassTabBarStateMenu(void);
UIMenu *SPKScrollEdgeStyleMenu(void);
UIMenu *SPKSwipeCloseCommentsDirectionMenu(void);
UIMenu *SPKStoryManualSeenModeMenu(void);
UIMenu *SPKPlaybackSpeedScopeMenu(NSString *defaultsKey);
UIMenu *SPKCacheAutoClearMenu(void);
UIMenu *SPKLinkOpeningModeMenu(void);
UIMenu *SPKNotificationProgressSubtitleStyleMenu(void);
UIMenu *SPKNotificationStyleMenu(void);
UIMenu *SPKNotificationPillPositionMenu(void);
UIMenu *SPKMediaVideoQualityMenu(void);
UIMenu *SPKMediaPhotoQualityMenu(void);
UIMenu *SPKAutoSaveDestinationMenu(void);
UIMenu *SPKAutoSaveVideoQualityMenu(void);
UIMenu *SPKAutoSavePhotoQualityMenu(void);
UIMenu *SPKAutoSaveFilterModeMenu(NSString *filterModeKey, NSString *subjectPlural);
UIMenu *SPKGalleryShortcutTargetMenu(void);
UIMenu *SPKCommentSortModeMenu(void);

/// The screen on top, where a dialog can open.
UIViewController *SPKSettingsTopPresenter(void);

/// Reloads the settings page on screen, after a change that is not a setting, such as a lock.
void SPKSettingsReloadPresenter(UIViewController *presenter);

NS_ASSUME_NONNULL_END
