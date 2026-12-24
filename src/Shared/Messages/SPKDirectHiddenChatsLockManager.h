#import "../Gallery/SPKGalleryManager.h"

NS_ASSUME_NONNULL_BEGIN

/// The lock of the hidden chats, with its own code. The same for all accounts.
@interface SPKDirectHiddenChatsLockManager : SPKGalleryManager

+ (instancetype)sharedManager;

/// YES when it must be asked.
- (BOOL)requiresAuthentication;

@end

NS_ASSUME_NONNULL_END
