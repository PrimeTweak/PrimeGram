#import <UIKit/UIKit.h>

#import "../Shared/ActionButton/ActionButtonCore.h"
#import "SPKSetting.h"
#import "SPKSettingsRowState.h"

@class SPKSettingsPictureView;

// How a page is written. A question with several answers is one group, drawn as rounds. The
// options of a switch are in its panel, and only while they apply. A switch is named after what
// it shows, so a black switch always means shown, or working.

NS_ASSUME_NONNULL_BEGIN

#ifdef __cplusplus
extern "C" {
#endif

/// `help` explains the whole section, behind its ⓘ button.
NSDictionary *SPKTopicSection(NSString *header, NSArray *rows, NSString *_Nullable help);
/// The rows drawn by the picture. The search and backups still see them. `sharedRows` belong to
/// another page.
NSDictionary *SPKTopicPictureSection(NSArray *rows, NSArray *sharedRows, SPKSettingsPictureView * (^makePicture)(void));
/// Rows that belong to one screen of the picture, and only show with it. `header` is for the
/// search: the control of the picture already names them.
NSDictionary *SPKTopicSceneSection(NSUInteger scene, NSString *header, NSArray *rows);
FOUNDATION_EXPORT NSString *const SPKTopicSectionSceneKey;
/// The rows of a picture section.
FOUNDATION_EXPORT NSString *const SPKTopicSectionPictureKey;
FOUNDATION_EXPORT NSString *const SPKTopicSectionSharedRowsKey;
/// A switch named after what it shows, over a setting that hides it. `keywords` keep the word
/// "hide" for the search.
SPKSetting *SPKVisibleSwitchSetting(NSString *title, NSString *iconName, NSString *hidingKey, NSString *_Nullable keywords);
FOUNDATION_EXPORT CGFloat const SPKSettingsCellIconPointSize;
UIImage *SPKSettingsIcon(NSString *name);
UIImage *SPKSettingsSystemIcon(NSString *name, CGFloat pointSize, UIImageSymbolWeight weight);
/// A phone that vibrates.
UIImage *SPKSettingsHapticsIcon(void);
SPKSetting *SPKSettingApplyIconTint(SPKSetting *setting, UIColor *_Nullable tintColor);
SPKSetting *SPKSettingApplySelectedMenuIcon(SPKSetting *setting, UIImage *_Nullable fallbackIcon);
SPKSetting *SPKTopicNavigationSetting(NSString *title, NSString *iconName, CGFloat iconSize, NSArray *sections);

SPKSetting *SPKSwitchSetting(NSString *title, NSString *iconName, NSString *key);
/// What the banner says when the switch is turned on, then off. Nil says only that it is off.
SPKSetting *SPKSettingApplyState(SPKSetting *setting, NSString *on, NSString *_Nullable off);
/// Shows that banner. A switch that waits, for a passcode or a place, says nothing yet.
void SPKSettingsAnnounceSwitch(SPKSetting *row, BOOL on);

/// Adds a panel to a row. `rounds` are the rows of the panel shown before the switch, and `more`
/// adds •••.
SPKSetting *SPKSettingApplyPanel(SPKSetting *setting, NSArray<SPKSetting *> *_Nullable rounds, BOOL more, NSArray * (^sections)(void));

/// These rows only show while `applies` says so. The search names what to change first.
void SPKSettingsApplyCondition(NSArray<SPKSetting *> *rows, NSString *requirement, BOOL (^applies)(void));

/// How a group names what its switch does: "All shown", "Always asks"…
typedef NS_ENUM(NSInteger, SPKGroupWording) {
    SPKGroupWordingPlaces,
    SPKGroupWordingThings,
    SPKGroupWordingBanners,
    SPKGroupWordingConfirmations,
    SPKGroupWordingTools,
    SPKGroupWordingOpenings,
    SPKGroupWordingContents,
};
SPKSetting *SPKGroupSetting(NSString *title, NSString *iconName, SPKGroupWording wording, NSArray<SPKSetting *> *choices);
SPKSetting *SPKConfirmationsSetting(NSArray<SPKSetting *> *choices);

/// The switch of the action button, drawn on the picture of its page.
SPKSetting *SPKActionButtonSwitchSetting(NSString *enabledKey);
/// The row that opens the page of the action button.
SPKSetting *SPKActionButtonRowSetting(SPKActionButtonSource source);

/// One choice of a menu row. `iconName` is for a row that shows the icon of its choice.
UICommand *SPKChoiceCommand(NSString *title, NSString *_Nullable iconName, NSString *defaultsKey, NSString *value, BOOL requiresRestart);

UIMenu *SPKReelsTapControlMenu(void);
UIMenu *SPKReelsAutoScrollDefaultMenu(void);
UIMenu *SPKMainFeedModeMenu(void);
UIMenu *SPKHiddenChatsRevealResetMenu(void);
UIMenu *SPKLastActiveFormatMenu(void);
UIMenu *SPKLiquidGlassTabBarStateMenu(void);
UIMenu *SPKScrollEdgeStyleMenu(void);
UIMenu *SPKSwipeCloseCommentsDirectionMenu(void);
UIMenu *SPKPlaybackSpeedScopeMenu(NSString *defaultsKey);
UIMenu *SPKCacheAutoClearMenu(void);
UIMenu *SPKLinkOpeningModeMenu(void);
UIMenu *SPKNotificationProgressSubtitleStyleMenu(void);
UIMenu *SPKNotificationPillPositionMenu(void);
UIMenu *SPKMediaVideoQualityMenu(void);
UIMenu *SPKMediaPhotoQualityMenu(void);
UIMenu *SPKAutoSaveDestinationMenu(void);
UIMenu *SPKAutoSaveVideoQualityMenu(void);
UIMenu *SPKAutoSavePhotoQualityMenu(void);
UIMenu *SPKAutoSaveFilterModeMenu(NSString *filterModeKey, NSString *subjectPlural);
UIMenu *SPKCommentSortModeMenu(void);

/// The screen on top, where a dialog can open.
UIViewController *SPKSettingsTopPresenter(void);

/// Reads the settings again on every open page, after a change made elsewhere, such as a lock.
void SPKSettingsRefreshOpenPages(void);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
