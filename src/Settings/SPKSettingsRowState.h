#import <UIKit/UIKit.h>

#import "SPKSetting.h"

NS_ASSUME_NONNULL_BEGIN

// What a settings row shows right now: its state, its value, and what its panel holds.

BOOL SPKSettingsRowIsHidden(SPKSetting *row);
BOOL SPKSettingsRowEnabled(SPKSetting *row);

/// What a switch shows, whichever way its setting is worded. A group is on while one of its
/// choices is.
BOOL SPKSettingsSwitchRowIsOn(SPKSetting *row);
/// YES when the setting behind the switch is on, even for a switch named after what it shows.
BOOL SPKSettingsSwitchRowIsActive(SPKSetting *row);

/// Where a row saves its value.
NSArray<NSString *> *SPKSettingsRowKeys(SPKSetting *row);
/// YES when a saved value is not the one PrimeGram comes with. A group answers through its choices.
BOOL SPKSettingsRowIsChanged(SPKSetting *row);

/// The icon of a row, which can follow its setting.
UIImage *_Nullable SPKSettingsRowIcon(SPKSetting *row);
/// The value beside the title: a choice, a number, a count or a name.
NSString *_Nullable SPKSettingsRowValue(SPKSetting *row);

/// The choices of a menu row, inner menus included.
NSArray<UICommand *> *SPKSettingsMenuCommands(UIMenu *_Nullable menu);
BOOL SPKSettingsCommandIsPicked(SPKSetting *row, UICommand *command);
/// NO when a choice needs another setting first.
BOOL SPKSettingsCommandIsAvailable(UICommand *command);

/// The number of a stepper row, kept inside its limits.
double SPKSettingsStepperRowValue(SPKSetting *row);

/// The rows of the list that apply right now.
NSArray<SPKSetting *> *SPKSettingsVisibleRows(NSArray<SPKSetting *> *_Nullable rows);

/// A section whose switches are drawn as a grid of circles.
NSDictionary *SPKPanelCircles(NSString *title, NSArray<SPKSetting *> *rows);
BOOL SPKPanelSectionIsCircles(NSDictionary *section);
/// The same grid, where holding one of the first `count` circles moves it. `move` gets its place
/// before and after.
NSDictionary *SPKPanelMovableCircles(NSString *title, NSArray<SPKSetting *> *rows, NSUInteger count, void (^move)(NSUInteger from, NSUInteger to));
NSUInteger SPKPanelMovableCount(NSDictionary *section);
void (^_Nullable SPKPanelMoveHandler(NSDictionary *section))(NSUInteger from, NSUInteger to);
/// Plain rows that start with their icon, under a line.
NSDictionary *SPKPanelIconRows(NSArray<SPKSetting *> *rows);
BOOL SPKPanelSectionShowsIcons(NSDictionary *section);

/// Everything the panel of a row holds, its own choices first. Hidden rows are included.
NSArray<NSDictionary *> *SPKSettingsPanelSections(SPKSetting *row);
/// YES when a tap on the row opens its panel.
BOOL SPKSettingsRowOpensPanel(SPKSetting *row);
/// The rows a panel adds to the page, for the search, the counts and the backups.
NSArray<SPKSetting *> *SPKSettingsPanelRows(SPKSetting *row);

NS_ASSUME_NONNULL_END
