#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, SPKTableCell) {
    SPKTableCellStatic,
    SPKTableCellLink,
    SPKTableCellSwitch,
    SPKTableCellStepper,
    SPKTableCellButton,
    SPKTableCellMenu,
    SPKTableCellNavigation,
    SPKTableCellTextField,
    SPKTableCellValue,
    SPKTableCellStorageBar,
    SPKTableCellGroup,
};

/// Sent when a value shown beside a row changes, so open pages update it.
FOUNDATION_EXPORT NSNotificationName const SPKSettingAccessoryTextDidChangeNotification;

///

@interface SPKSetting : NSObject

@property (nonatomic, readonly) SPKTableCell type;

/// Storage bar only: the size of each part and the total.
@property (nonatomic, copy, nullable) NSArray<NSNumber *> *barFractions;
@property (nonatomic, copy, nullable) NSString *barValue;
@property (nonatomic, copy, nullable) NSString *barLegend;

@property (nonatomic, strong) NSString *title;
@property (nonatomic, strong) NSString *subtitle;

/// The explanation shown by the ⓘ button of the section. Leave it nil when the title says it
/// all.
@property (nonatomic, copy, nullable) NSString *helpText;

@property (nonatomic, strong, nullable) UIImage *icon;
@property (nonatomic, strong, nullable) UIColor *iconTintColor;
@property (nonatomic, copy, nullable) UIImage * (^iconProvider)(void);
@property (nonatomic, copy, nullable) NSString * (^accessoryTextProvider)(void);
/// A red icon in place of the arrow, for a button row that deletes something.
@property (nonatomic, strong, nullable) UIImage *trailingIcon;
@property (nonatomic, copy, nullable) BOOL (^enabledProvider)(void);
/// YES hides the row completely.
@property (nonatomic, copy, nullable) BOOL (^hiddenProvider)(void);
/// The setting to turn on while this row is hidden or disabled ("Turn on Swipe to close"). A
/// hidden row stays in the search.
@property (nonatomic, copy, nullable) NSString *requirementText;
@property (nonatomic, strong, nullable) UIColor *tintColor;
@property (nonatomic, strong) NSString *defaultsKey;

@property (nonatomic, strong) NSURL *url;

@property (nonatomic) BOOL requiresRestart;

/// For a switch named after what it shows, over a setting that hides it: on while the setting
/// is off.
@property (nonatomic) BOOL invertsSwitchValue;

@property (nonatomic) double min;
@property (nonatomic) double max;
@property (nonatomic) double step;
@property (nonatomic, copy, nullable) NSString *unit;

@property (nonatomic, copy, nullable) NSString *placeholder;
@property (nonatomic) UIKeyboardType keyboardType;

@property (nonatomic, copy) void (^action)(void);
@property (nonatomic, copy, nullable) BOOL (^switchValueProvider)(void);
@property (nonatomic, copy, nullable) void (^switchChangeHandler)(BOOL isOn);

@property (nonatomic, strong) UIMenu *baseMenu;

/// A switch that only turns others on or off, so it is not a change of its own.
@property (nonatomic) BOOL drivesOthers;

/// For a menu whose choice is not saved as it is picked.
@property (nonatomic, copy, nullable) NSString * (^menuValueProvider)(void);
@property (nonatomic, copy, nullable) void (^menuChangeHandler)(NSString *value);

/// For a text field whose text is not saved as it is typed.
@property (nonatomic, copy, nullable) NSString * (^textValueProvider)(void);
@property (nonatomic, copy, nullable) void (^textChangeHandler)(NSString *text);

/// What the banner says once the switch is changed. It is read after the change, and nil says
/// only on or off.
@property (nonatomic, copy, nullable) NSString * (^stateTextProvider)(void);

/// Group rows only: one question with several answers, each a switch. Their icons are drawn in
/// the row, and the panel shows them all under `choicesTitle`.
@property (nonatomic, copy, nullable) NSArray<SPKSetting *> *choices;
@property (nonatomic, copy, nullable) NSString *choicesTitle;
/// NO for a group that is not turned on or off as a whole.
@property (nonatomic) BOOL hasMasterSwitch;

/// More settings, in the same format as a page. They open in a panel from the bottom.
@property (nonatomic, copy, nullable) NSArray * (^panelSectionsProvider)(void);
/// The title of the panel, when it is not the one of the row.
@property (nonatomic, copy, nullable) NSString *panelTitle;
/// The rows of the panel drawn before the switch: the icon of the first one, ••• for the others.
@property (nonatomic, copy, nullable) NSArray<SPKSetting *> *rounds;
@property (nonatomic) BOOL hasMoreRound;

/// A button row drawn as the main button of its panel.
@property (nonatomic) BOOL prominent;
/// A circle or a menu that closes its panel once picked, when only one answer can be.
@property (nonatomic) BOOL closesPanel;
/// A button row that leaves its panel open.
@property (nonatomic) BOOL keepsPanel;
/// Moves a row of a panel to the right, for a folder inside another one.
@property (nonatomic) CGFloat indentation;
@property (nonatomic, strong, nullable) NSDictionary *userInfo;

@property (nonatomic, strong) NSArray *navSections;
@property (nonatomic, strong) UIViewController *navViewController;
/// Builds the page when it opens, for one that depends on a setting.
@property (nonatomic, copy, nullable) UIViewController * (^navViewControllerProvider)(void);

/// Opens the page only once `allow` is called, for a page behind a lock.
@property (nonatomic, copy, nullable) void (^navigationGate)(void (^allow)(void));
@property (nonatomic, copy, nullable) NSArray * (^searchSectionsProvider)(void);
@property (nonatomic, copy, nullable) NSString *searchKeywords;
/// What to hold in Instagram to use the setting. Hold gestures lists every row that has one.
@property (nonatomic, copy, nullable) NSString *holdPlace;
/// For a row that opens a page: what that page saves, so it can be listed among the changes.
@property (nonatomic, copy, nullable) NSArray<NSString *> *pageKeys;
/// Left out of the search, for one of the many actions of a menu.
@property (nonatomic) BOOL unlisted;

+ (instancetype)staticCellWithTitle:(NSString *)title
                           subtitle:(NSString *)subtitle
                               icon:(nullable UIImage *)icon;

+ (instancetype)linkCellWithTitle:(NSString *)title
                             icon:(nullable UIImage *)icon
                              url:(NSString *)url;

+ (instancetype)switchCellWithTitle:(NSString *)title
                               icon:(nullable UIImage *)icon
                        defaultsKey:(NSString *)defaultsKey;

+ (instancetype)switchCellWithTitle:(NSString *)title
                               icon:(nullable UIImage *)icon
                        defaultsKey:(NSString *)defaultsKey
                    requiresRestart:(BOOL)requiresRestart;

+ (instancetype)switchCellWithTitle:(NSString *)title
                           subtitle:(NSString *)subtitle
                               icon:(nullable UIImage *)icon
                        defaultsKey:(NSString *)defaultsKey;

/// `unit` follows the number, such as " s". Nothing for a plain number.
+ (instancetype)stepperCellWithTitle:(NSString *)title
                                icon:(nullable UIImage *)icon
                         defaultsKey:(NSString *)defaultsKey
                                 min:(double)min
                                 max:(double)max
                                step:(double)step
                                unit:(nullable NSString *)unit;

+ (instancetype)buttonCellWithTitle:(NSString *)title
                           subtitle:(nullable NSString *)subtitle
                               icon:(nullable UIImage *)icon
                             action:(void (^)(void))action;

+ (instancetype)menuCellWithTitle:(NSString *)title
                             icon:(nullable UIImage *)icon
                             menu:(UIMenu *)menu;

+ (instancetype)menuCellWithTitle:(NSString *)title
                         subtitle:(nullable NSString *)subtitle
                             icon:(nullable UIImage *)icon
                             menu:(UIMenu *)menu;

+ (instancetype)navigationCellWithTitle:(NSString *)title
                               subtitle:(nullable NSString *)subtitle
                                   icon:(nullable UIImage *)icon
                            navSections:(NSArray *)navSections;

+ (instancetype)navigationCellWithTitle:(NSString *)title
                               subtitle:(nullable NSString *)subtitle
                                   icon:(nullable UIImage *)icon
                         viewController:(nullable UIViewController *)viewController;

+ (instancetype)textFieldCellWithTitle:(NSString *)title
                           placeholder:(nullable NSString *)placeholder
                          keyboardType:(UIKeyboardType)keyboardType
                           defaultsKey:(NSString *)defaultsKey;

+ (instancetype)valueCellWithTitle:(NSString *)title
                          subtitle:(nullable NSString *)subtitle
                              icon:(nullable UIImage *)icon;

/// A bar with a total, for a number that is only read.
+ (instancetype)storageBarCellWithFractions:(NSArray<NSNumber *> *)fractions
                                      value:(NSString *)value
                                     legend:(nullable NSString *)legend;

/// The switch turns every choice on or off. It is on while one of them is.
+ (instancetype)groupCellWithTitle:(NSString *)title
                              icon:(nullable UIImage *)icon
                      choicesTitle:(NSString *)choicesTitle
                           choices:(NSArray<SPKSetting *> *)choices;

@end

NS_ASSUME_NONNULL_END
