#import "../Utils.h"
#import "SPKSetting.h"
#import "SPKSettingsRowState.h"
#import "TweakSettings.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

NS_ASSUME_NONNULL_BEGIN

@class SPKSettingsPanelViewController;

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
- (SPKSetting *)settingForSender:(id)sender;
- (void)replaceSections:(NSArray *)sections;
/// Keeps the page on screen for the next launch. Call it right before a restart.
+ (void)keepPageForRestart;
/// Puts that page back once, on top of the main one.
- (void)reopenPageAfterRestart;
/// Opens a panel over the page, which saves the changes made in it.
- (void)openPanel:(SPKSettingsPanelViewController *)panel;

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
/// The value beside a title. Its size follows the text size of iOS.
FOUNDATION_EXPORT UIFont *SPKSettingsValueFont(void);

NS_ASSUME_NONNULL_END
