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
@property (nonatomic, copy, nullable) BOOL (^enabledProvider)(void);
/// YES hides the row completely.
@property (nonatomic, copy, nullable) BOOL (^hiddenProvider)(void);
/// The setting to turn on while this row is hidden or disabled ("Turn on Swipe to close"). A
/// hidden row stays in the search.
@property (nonatomic, copy, nullable) NSString *requirementText;
@property (nonatomic, strong, nullable) UIColor *tintColor;
@property (nonatomic, strong) NSString *defaultsKey;

@property (nonatomic, strong) NSURL *url;
@property (nonatomic, strong) NSURL *imageUrl;

/// Shows the round picture of an account or a group. An expired address is renewed for an
/// account, not for a group.
@property (nonatomic, copy, nullable) NSString *avatarPK;
@property (nonatomic, copy, nullable) NSString *avatarURLString;
@property (nonatomic) BOOL avatarIsGroup;

@property (nonatomic) BOOL requiresRestart;

/// For a switch named after what it shows, over a setting that hides it: on while the setting
/// is off.
@property (nonatomic) BOOL invertsSwitchValue;

/// Turned off when this switch is turned on, for two options that share a gesture.
@property (nonatomic, copy, nullable) NSString *mutuallyExclusiveDefaultsKey;

@property (nonatomic) double min;
@property (nonatomic) double max;
@property (nonatomic) double step;
@property (nonatomic, copy) NSString *label;
@property (nonatomic, copy) NSString *singularLabel;

@property (nonatomic, copy, nullable) NSString *placeholder;
@property (nonatomic) UIKeyboardType keyboardType;

@property (nonatomic, copy) void (^action)(void);
@property (nonatomic, copy, nullable) BOOL (^switchValueProvider)(void);
@property (nonatomic, copy, nullable) void (^switchChangeHandler)(BOOL isOn);
/// YES when this switch changes other rows. They reload; the switch itself keeps its animation.
@property (nonatomic) BOOL reloadsTableOnSwitchChange;

@property (nonatomic, strong) UIMenu *baseMenu;
@property (nonatomic, strong, nullable) NSDictionary *userInfo;

@property (nonatomic, strong) NSArray *navSections;
@property (nonatomic, strong) UIViewController *navViewController;

/// Opens the page only once `allow` is called, for a page behind a lock.
@property (nonatomic, copy, nullable) void (^navigationGate)(void (^allow)(void));
@property (nonatomic, copy, nullable) NSArray * (^searchSectionsProvider)(void);
@property (nonatomic, copy, nullable) NSString *searchKeywords;

+ (instancetype)staticCellWithTitle:(NSString *)title
                           subtitle:(NSString *)subtitle
                               icon:(nullable UIImage *)icon;

+ (instancetype)linkCellWithTitle:(NSString *)title
                         subtitle:(NSString *)subtitle
                         imageUrl:(NSString *)imageUrl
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

+ (instancetype)stepperCellWithTitle:(NSString *)title
                            subtitle:(NSString *)subtitle
                                icon:(nullable UIImage *)icon
                         defaultsKey:(NSString *)defaultsKey
                                 min:(double)min
                                 max:(double)max
                                step:(double)step
                               label:(NSString *)label
                       singularLabel:(NSString *)singularLabel;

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
                         viewController:(UIViewController *)viewController;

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

#pragma mark - Instance methods

- (UIMenu *)menuForButton:(nullable UIButton *)button;

@end

NS_ASSUME_NONNULL_END
