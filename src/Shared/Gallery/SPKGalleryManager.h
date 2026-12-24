#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, SPKGalleryBiometryType) {
    SPKGalleryBiometryTypeNone = 0,
    SPKGalleryBiometryTypeTouchID,
    SPKGalleryBiometryTypeFaceID,
    SPKGalleryBiometryTypeOther
};

/// The lock of the Gallery. The code is never stored: only a value calculated from it is, in
/// the keychain.
@interface SPKGalleryManager : NSObject

+ (instancetype)sharedManager;

/// Turning it off removes the code.
@property (nonatomic, assign) BOOL isLockEnabled;

/// YES until the app closes.
@property (nonatomic, assign) BOOL isUnlocked;

/// YES when there is a code.
- (BOOL)hasPasscode;

/// Locks again.
- (void)lockGallery;

/// What another lock changes.
- (NSString *)lockEnabledDefaultsKey;
- (NSString *)keychainService;
- (NSString *)protectedContentName;
- (void)lockContent;

// MARK: - Code

/// Saves a code of 4 to 6 digits, and turns the lock on.
- (BOOL)setPasscode:(NSString *)passcode;

/// YES when the code is right. Unlocks.
- (BOOL)verifyPasscode:(NSString *)passcode;

/// Removes the code and turns the lock off.
- (void)removePasscode;

// MARK: - Face ID

- (BOOL)isBiometricsAvailable;
- (SPKGalleryBiometryType)biometryType;

/// Asks for Face ID. Answers on the main thread.
- (void)authenticateWithBiometricsWithCompletion:(void (^)(BOOL success, NSError *_Nullable error))completion;

/// Closes the question.
- (void)cancelBiometricAuthentication;

@end

NS_ASSUME_NONNULL_END
