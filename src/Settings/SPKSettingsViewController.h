#import "../Utils.h"
#import "SPKSetting.h"
#import "TweakSettings.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

NS_ASSUME_NONNULL_BEGIN

@interface SPKSettingsViewController : UIViewController <UITableViewDataSource, UITableViewDelegate, UISearchResultsUpdating>

- (instancetype)initWithTitle:(NSString *)title sections:(NSArray *)sections;
- (instancetype)init;

/// Creates the buttons of the title bar, at every appearance. A page with its own button adds
/// it after calling super.
- (void)setupNavigationItems;

@property (nonatomic, strong, readonly) UITableView *tableView;
@property (nonatomic, strong, readonly) NSArray *sections;

@property (nonatomic, assign) BOOL searchesAllSettings;

/// The style of the list. Override it for a flat list.
- (UITableViewStyle)preferredTableViewStyle;

- (void)switchChanged:(UISwitch *)sender;
/// Saves the choice of a menu. A page that depends on it can override this and call super.
- (void)menuChanged:(UICommand *)command;
- (SPKSetting *)settingForSender:(id)sender;
- (void)replaceSections:(NSArray *)sections;

@end

/// The section title of the settings pages, with its ⓘ button when a target is given. Nil when
/// it has neither.
FOUNDATION_EXPORT UIView *_Nullable SPKSettingsSectionHeaderView(NSString *_Nullable title, NSInteger section, id _Nullable target, SEL _Nullable helpAction);
/// Its height. Without a title, the space above the section.
FOUNDATION_EXPORT CGFloat SPKSettingsSectionHeaderHeight(UIView *_Nullable header, NSInteger section, UITableView *tableView);
/// The gray band between groups.
FOUNDATION_EXPORT UIView *SPKSettingsGroupBandView(void);
FOUNDATION_EXPORT CGFloat SPKSettingsGroupBandHeight(void);
/// The ⓘ button, filled while its section hides rows.
FOUNDATION_EXPORT UIButton *SPKSettingsHelpButton(BOOL hidesRows);
/// What a switch shows, whichever way its setting is worded.
FOUNDATION_EXPORT BOOL SPKSettingsSwitchRowIsOn(SPKSetting *row);
/// The current choice of a menu row.
FOUNDATION_EXPORT NSString *_Nullable SPKSettingsMenuRowValue(SPKSetting *row);
/// The value beside a title. Its size follows the text size of iOS.
FOUNDATION_EXPORT UIFont *SPKSettingsValueFont(void);

NS_ASSUME_NONNULL_END
