#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Makes a row for Instagram's own menus in chats. `templateElement` is a row of that menu,
/// copied for its look. nil when it cannot be made.
FOUNDATION_EXPORT id _Nullable SPKDirectPrismMenuElement(id templateElement,
                                                         NSString *title,
                                                         UIImage *_Nullable image,
                                                         void (^handler)(void));

/// Same, with a second line when possible.
FOUNDATION_EXPORT id _Nullable SPKDirectPrismMenuElementWithSubtitle(id templateElement,
                                                                     NSString *title,
                                                                     NSString *_Nullable subtitle,
                                                                     UIImage *_Nullable image,
                                                                     void (^handler)(void));

/// A row of a submenu.
@interface SPKDirectMenuAction : NSObject
+ (instancetype)actionWithTitle:(NSString *)title
                          image:(nullable UIImage *)image
                        handler:(void (^)(void))handler;
@property (nonatomic, copy, readonly) NSString *title;
@property (nonatomic, strong, readonly, nullable) UIImage *image;
@property (nonatomic, copy, readonly) void (^handler)(void);
@end

/// YES when submenus work with this version of Instagram. A wrong one would close the app, so
/// the first is a test: if it fails, plain rows are used.
FOUNDATION_EXPORT BOOL SPKDirectPrismSubmenuAvailable(void);

/// A row that opens others. nil when it cannot be made.
FOUNDATION_EXPORT id _Nullable SPKDirectPrismSubmenuElement(id templateElement,
                                                            NSString *title,
                                                            UIImage *_Nullable image,
                                                            NSArray<SPKDirectMenuAction *> *actions);

/// YES when there is a submenu of the tweak, which needs a wider menu.
FOUNDATION_EXPORT BOOL SPKDirectMenuContainsSparkleSubmenu(NSArray *_Nullable elements);

/// YES when the rows are already there. Instagram can build the same menu several times.
FOUNDATION_EXPORT BOOL SPKDirectMenuContainsSparkleRow(NSArray *_Nullable elements);

NS_ASSUME_NONNULL_END
