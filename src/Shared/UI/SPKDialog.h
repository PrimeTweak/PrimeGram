#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, SPKDialogActionStyle) {
    SPKDialogActionStyleDefault,
    SPKDialogActionStyleCancel,
    SPKDialogActionStyleDestructive,
};

@interface SPKDialogAction : NSObject
@property (nonatomic, copy, readonly) NSString *title;
@property (nonatomic, readonly) SPKDialogActionStyle style;
@property (nonatomic, copy, readonly, nullable) dispatch_block_t handler;

+ (instancetype)actionWithTitle:(NSString *)title
                          style:(SPKDialogActionStyle)style
                        handler:(nullable dispatch_block_t)handler;
@end

// The tweak's own window for a question. Only its buttons close it.
@interface SPKDialog : NSObject

// NO when it could not be shown.
+ (BOOL)presentFromController:(nullable UIViewController *)controller
                        title:(NSString *)title
                      message:(nullable NSString *)message
                      actions:(NSArray<SPKDialogAction *> *)actions;

typedef void (^SPKDialogTextHandler)(NSString *text);

// The same, with a text to type.
+ (BOOL)presentTextInputFromController:(nullable UIViewController *)controller
                                 title:(NSString *)title
                               message:(nullable NSString *)message
                           placeholder:(nullable NSString *)placeholder
                           initialText:(nullable NSString *)initialText
                       autocapitalized:(BOOL)autocapitalized
                          confirmTitle:(NSString *)confirmTitle
                           cancelTitle:(NSString *)cancelTitle
                          confirmStyle:(SPKDialogActionStyle)confirmStyle
                          confirmBlock:(SPKDialogTextHandler)confirmBlock
                           cancelBlock:(nullable dispatch_block_t)cancelBlock;

+ (BOOL)presentInWindow:(UIWindow *)window
                  title:(NSString *)title
                message:(nullable NSString *)message
                actions:(NSArray<SPKDialogAction *> *)actions;

@end

NS_ASSUME_NONNULL_END
