#import "../Utils.h"
#import "SPKSetting.h"
#import "TweakSettings.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

NS_ASSUME_NONNULL_BEGIN

@interface SPKSettingsViewController : UIViewController <UITableViewDataSource, UITableViewDelegate, UISearchResultsUpdating>

- (instancetype)initWithTitle:(NSString *)title sections:(NSArray *)sections reduceMargin:(BOOL)reduceMargin;
- (instancetype)init;

/// Builds the leading and trailing bar buttons. Runs on load and on every
/// appearance, and resets both sets, so a subclass adding its own button must
/// override this and re-add after calling super rather than installing it once.
- (void)setupNavigationItems;

@property (nonatomic, strong, readonly) UITableView *tableView;
@property (nonatomic, strong, readonly) NSArray *sections;

@property (nonatomic, assign) BOOL searchesAllSettings;

/// Table style for this page. Defaults to UITableViewStyleGrouped; override
/// to return UITableViewStylePlain for a flat, edge-to-edge list.
- (UITableViewStyle)preferredTableViewStyle;

- (void)switchChanged:(UISwitch *)sender;
/// Applies a menu selection to its `defaultsKey`. Exposed so pages whose rows depend
/// on a menu's value (titles, footers) can override, call super, and rebuild.
- (void)menuChanged:(UICommand *)command;
- (SPKSetting *)settingForSender:(id)sender;
- (void)replaceSections:(NSArray *)sections;

@end

/// The settings page look, for screens that keep a table of their own. Section header:
/// 14 pt Semibold, #65676B; with a target, its ⓘ button, tagged with `section`, sends
/// `helpAction` with the button. Nil when there is neither a title nor a target.
FOUNDATION_EXPORT UIView *_Nullable SPKSettingsSectionHeaderView(NSString *_Nullable title, NSInteger section, id _Nullable target, SEL _Nullable helpAction);
/// Height of that header at the table's width; for a nil header, the gap of an untitled section.
FOUNDATION_EXPORT CGFloat SPKSettingsSectionHeaderHeight(UIView *_Nullable header, NSInteger section, UITableView *tableView);
/// The band drawn between groups, and its height.
FOUNDATION_EXPORT UIView *SPKSettingsGroupBandView(void);
FOUNDATION_EXPORT CGFloat SPKSettingsGroupBandHeight(void);
/// The ⓘ button, filled while its section hides rows.
FOUNDATION_EXPORT UIButton *SPKSettingsHelpButton(BOOL hidesRows);
/// What the switch of a row shows, whichever way its preference is worded.
FOUNDATION_EXPORT BOOL SPKSettingsSwitchRowIsOn(SPKSetting *row);
/// The current choice of a menu row.
FOUNDATION_EXPORT NSString *_Nullable SPKSettingsMenuRowValue(SPKSetting *row);
/// Value text beside a row title: 14 pt Regular, scaled with Dynamic Type.
FOUNDATION_EXPORT UIFont *SPKSettingsValueFont(void);

NS_ASSUME_NONNULL_END
