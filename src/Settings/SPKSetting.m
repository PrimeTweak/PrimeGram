#import "SPKSetting.h"

@interface SPKSetting ()

@property (nonatomic, readwrite) SPKTableCell type;

- (instancetype)initWithType:(SPKTableCell)type NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

@end

///

NSNotificationName const SPKSettingAccessoryTextDidChangeNotification = @"SPKSettingAccessoryTextDidChangeNotification";

@implementation SPKSetting

- (instancetype)initWithType:(SPKTableCell)type {
    self = [super init];

    if (self) {
        self.type = type;
    }

    return self;
}

+ (instancetype)staticCellWithTitle:(NSString *)title
                           subtitle:(NSString *)subtitle
                               icon:(nullable UIImage *)icon {
    SPKSetting *setting = [[self alloc] initWithType:SPKTableCellStatic];

    setting.title = title;
    setting.subtitle = subtitle;
    setting.icon = icon;

    return setting;
}

+ (instancetype)linkCellWithTitle:(NSString *)title
                         subtitle:(NSString *)subtitle
                         imageUrl:(NSString *)imageUrl
                              url:(NSString *)url {
    SPKSetting *setting = [[self alloc] initWithType:SPKTableCellLink];

    setting.title = title;
    setting.subtitle = subtitle;

    setting.imageUrl = [NSURL URLWithString:imageUrl];
    setting.url = [NSURL URLWithString:url];

    return setting;
}

+ (instancetype)switchCellWithTitle:(NSString *)title
                               icon:(nullable UIImage *)icon
                        defaultsKey:(NSString *)defaultsKey {
    return [self switchCellWithTitle:title subtitle:@"" icon:icon defaultsKey:defaultsKey];
}

+ (instancetype)switchCellWithTitle:(NSString *)title
                               icon:(nullable UIImage *)icon
                        defaultsKey:(NSString *)defaultsKey
                    requiresRestart:(BOOL)requiresRestart {
    SPKSetting *setting = [self switchCellWithTitle:title subtitle:@"" icon:icon defaultsKey:defaultsKey];
    setting.requiresRestart = requiresRestart;
    return setting;
}

+ (instancetype)switchCellWithTitle:(NSString *)title
                           subtitle:(NSString *)subtitle
                               icon:(UIImage *)icon
                        defaultsKey:(NSString *)defaultsKey {
    SPKSetting *setting = [[self alloc] initWithType:SPKTableCellSwitch];

    setting.title = title;
    setting.subtitle = subtitle;
    setting.icon = icon;
    setting.defaultsKey = defaultsKey;

    return setting;
}

+ (instancetype)stepperCellWithTitle:(NSString *)title
                                icon:(UIImage *)icon
                         defaultsKey:(NSString *)defaultsKey
                                 min:(double)min
                                 max:(double)max
                                step:(double)step
                                unit:(NSString *)unit {
    SPKSetting *setting = [[self alloc] initWithType:SPKTableCellStepper];

    setting.title = title;
    setting.icon = icon;
    setting.defaultsKey = defaultsKey;
    setting.min = min;
    setting.max = max;
    setting.step = step;
    setting.unit = unit;

    return setting;
}

+ (instancetype)groupCellWithTitle:(NSString *)title
                              icon:(UIImage *)icon
                      choicesTitle:(NSString *)choicesTitle
                           choices:(NSArray<SPKSetting *> *)choices {
    SPKSetting *setting = [[self alloc] initWithType:SPKTableCellGroup];

    setting.title = title;
    setting.icon = icon;
    setting.choicesTitle = choicesTitle;
    setting.choices = choices;
    setting.hasMasterSwitch = YES;

    return setting;
}

+ (instancetype)buttonCellWithTitle:(NSString *)title
                           subtitle:(nullable NSString *)subtitle
                               icon:(nullable UIImage *)icon
                             action:(void (^)(void))action {
    SPKSetting *setting = [[self alloc] initWithType:SPKTableCellButton];

    setting.title = title;
    setting.subtitle = subtitle;

    setting.icon = icon;
    setting.action = action;

    return setting;
}

#pragma mark + menuCellWithTitle

+ (instancetype)menuCellWithTitle:(NSString *)title
                             icon:(nullable UIImage *)icon
                             menu:(UIMenu *)menu {
    return [self menuCellWithTitle:title subtitle:@"" icon:icon menu:menu];
}

+ (instancetype)menuCellWithTitle:(NSString *)title
                         subtitle:(nullable NSString *)subtitle
                             icon:(nullable UIImage *)icon
                             menu:(UIMenu *)menu {
    SPKSetting *setting = [[self alloc] initWithType:SPKTableCellMenu];

    setting.title = title;
    setting.subtitle = subtitle;

    setting.icon = icon;
    setting.baseMenu = menu;

    return setting;
}

+ (instancetype)navigationCellWithTitle:(NSString *)title
                               subtitle:(nullable NSString *)subtitle
                                   icon:(nullable UIImage *)icon
                            navSections:(NSArray *)navSections {
    SPKSetting *setting = [[self alloc] initWithType:SPKTableCellNavigation];

    setting.title = title;
    setting.subtitle = subtitle;

    setting.icon = icon;
    setting.navSections = navSections;

    return setting;
}

+ (instancetype)navigationCellWithTitle:(NSString *)title
                               subtitle:(nullable NSString *)subtitle
                                   icon:(nullable UIImage *)icon
                         viewController:(nullable UIViewController *)viewController {
    SPKSetting *setting = [[self alloc] initWithType:SPKTableCellNavigation];

    setting.title = title;
    setting.subtitle = subtitle;

    setting.icon = icon;
    setting.navViewController = viewController;

    return setting;
}

+ (instancetype)textFieldCellWithTitle:(NSString *)title
                           placeholder:(nullable NSString *)placeholder
                          keyboardType:(UIKeyboardType)keyboardType
                           defaultsKey:(NSString *)defaultsKey {
    SPKSetting *setting = [[self alloc] initWithType:SPKTableCellTextField];

    setting.title = title;
    setting.placeholder = placeholder;
    setting.keyboardType = keyboardType;
    setting.defaultsKey = defaultsKey;

    return setting;
}

+ (instancetype)valueCellWithTitle:(NSString *)title
                          subtitle:(nullable NSString *)subtitle
                              icon:(nullable UIImage *)icon {
    SPKSetting *setting = [[self alloc] initWithType:SPKTableCellValue];

    setting.title = title;
    setting.subtitle = subtitle;
    setting.icon = icon;

    return setting;
}

+ (instancetype)storageBarCellWithFractions:(NSArray<NSNumber *> *)fractions
                                      value:(NSString *)value
                                     legend:(NSString *)legend {
    SPKSetting *setting = [self new];
    setting->_type = SPKTableCellStorageBar;
    setting.title = value;
    setting.barFractions = fractions;
    setting.barValue = value;
    setting.barLegend = legend;
    return setting;
}

@end
