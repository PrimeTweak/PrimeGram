#import <UIKit/UIKit.h>

#import "SPKSetting.h"

NS_ASSUME_NONNULL_BEGIN

// The menu that opens on a settings row, with an icon and a checkmark per option. It stays open
// until Done or a tap outside. The row shows "2 on", and the search finds each option.

@interface SPKToggleMenuItem : NSObject

+ (instancetype)itemWithTitle:(NSString *)title
                     iconName:(NSString *)iconName
                  defaultsKey:(NSString *)defaultsKey;

@property (nonatomic, copy, readonly) NSString *title;
@property (nonatomic, copy, readonly) NSString *iconName;
@property (nonatomic, copy, readonly) NSString *defaultsKey;

/// nil means always available. An unavailable item is pale and ignores taps.
@property (nonatomic, copy, nullable) BOOL (^enabledProvider)(void);

/// nil means always visible. A hidden item is not counted either.
@property (nonatomic, copy, nullable) BOOL (^hiddenProvider)(void);

/// This option needs a restart.
@property (nonatomic, assign) BOOL requiresRestart;

/// A choice instead of a switch: saves this value and closes the menu.
@property (nonatomic, copy, nullable) NSString *pickValue;

/// Runs instead of saving, when the page saves by itself.
@property (nonatomic, copy, nullable) void (^pickHandler)(void);

/// Replaces the icon named by `iconName`.
@property (nonatomic, strong, nullable) UIImage *icon;

/// nil means that the saved value decides. For a page that saves later.
@property (nonatomic, copy, nullable) BOOL (^selectedProvider)(void);

/// Runs after the value is saved.
@property (nonatomic, copy, nullable) void (^changeHandler)(BOOL isOn);

@end

@interface SPKToggleMenu : NSObject

+ (void)presentWithItems:(NSArray<SPKToggleMenuItem *> *)items
                fromView:(UIView *)anchorView
        inViewController:(UIViewController *)viewController
               onDismiss:(void (^_Nullable)(void))onDismiss;

/// The same menu with one choice: picking closes it.
+ (void)presentWithChoices:(NSArray<SPKToggleMenuItem *> *)items
                  fromView:(UIView *)anchorView
          inViewController:(UIViewController *)viewController
                 onDismiss:(void (^_Nullable)(void))onDismiss;

/// The options of a picture's element: wider, centered on it, with a title when needed.
+ (void)presentWithItems:(NSArray<SPKToggleMenuItem *> *)items
                   title:(nullable NSString *)title
             fromElement:(UIView *)element
        inViewController:(UIViewController *)viewController;

@end

/// The items that are visible now.
NSArray<SPKToggleMenuItem *> *SPKToggleMenuVisibleItems(NSArray<SPKToggleMenuItem *> *items);

/// The settings row that opens the menu. The search shows its options under `title`.
SPKSetting *SPKToggleMenuRowSetting(NSString *title,
                                    NSString *iconName,
                                    NSArray<SPKToggleMenuItem *> *items);

NS_ASSUME_NONNULL_END
