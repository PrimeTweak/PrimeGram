#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@class SPKGalleryManager;

typedef NS_ENUM(NSInteger, SPKGalleryLockMode) {
    SPKGalleryLockModeUnlock = 0,     // asks for the code
    SPKGalleryLockModeSetPasscode,    // creates a code, typed twice
    SPKGalleryLockModeChangePasscode, // asks for the code, then a new one
};

/// The keypad of the lock, with 4 to 6 digits.
@interface SPKGalleryLockViewController : UIViewController

@property (nonatomic, assign) SPKGalleryLockMode mode;

/// YES at the end, NO when cancelled.
@property (nonatomic, copy, nullable) void (^completion)(BOOL success);

/// Asks for Face ID first, then for the code.
+ (void)presentUnlockFromViewController:(UIViewController *)presenter
                             completion:(void (^)(BOOL success))completion;

/// Opens the keypad.
+ (void)presentMode:(SPKGalleryLockMode)mode
    fromViewController:(UIViewController *)presenter
            completion:(void (^)(BOOL success))completion;

/// The same keypad for another lock, such as the one of the settings.
+ (void)presentUnlockForManager:(SPKGalleryManager *)manager
             fromViewController:(UIViewController *)presenter
                     completion:(void (^)(BOOL success))completion;

+ (void)presentMode:(SPKGalleryLockMode)mode
            forManager:(SPKGalleryManager *)manager
    fromViewController:(UIViewController *)presenter
            completion:(void (^)(BOOL success))completion;

@end

NS_ASSUME_NONNULL_END
