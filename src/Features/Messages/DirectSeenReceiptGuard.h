#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

#ifdef __cplusplus
extern "C" {
#endif

/// A second check for "Manually mark seen": no read receipt leaves for these chats unless
/// PrimeGram sends it.
void SPKInstallDirectSeenReceiptGuardIfNeeded(void);

/// Lets read receipts pass for a moment, just before PrimeGram sends one.
void SPKDirectSeenReceiptGuardAllow(void);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
