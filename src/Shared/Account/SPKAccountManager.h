#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Sent when the Instagram account changes: login, logout or switch. "pk" and "username" are
/// the new account.
FOUNDATION_EXPORT NSNotificationName const SPKAccountDidChangeNotification;

/// Knows which Instagram account is active, for the settings and the Gallery of each account.
/// Finding it takes time, so it is remembered. Every account seen is saved too, to show its
/// name in lists.
@interface SPKAccountManager : NSObject

+ (instancetype)shared;

/// The number of the active account; nil when logged out or not known yet.
@property (class, nonatomic, readonly, nullable) NSString *currentAccountPK;

/// The account whose settings are read. At launch, Instagram does not say which one is active
/// yet, so the last one used is taken.
@property (class, nonatomic, readonly, nullable) NSString *preferenceNamespacePK;

/// The name of the active account, when known.
@property (class, nonatomic, readonly, nullable) NSString *currentAccountUsername;

/// Checks which account is active. Can be called often.
- (void)refreshCurrentAccount;

/// The account Instagram is switching to, known before the switch is over.
- (void)noteSwitchedToAccountPK:(nullable NSString *)pk;

/// Every account seen, the latest first, with its "pk", "username" and "lastSeen".
+ (NSArray<NSDictionary *> *)knownAccounts;

/// The name of an account, nil if unknown.
+ (nullable NSString *)usernameForPK:(nullable NSString *)pk;

@end

NS_ASSUME_NONNULL_END
