#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

#ifdef __cplusplus
extern "C" {
#endif

/// Second lock behind Manually mark seen: stops any read receipt for a chat that
/// manual seen covers unless Sparkle itself is sending it.
void SPKInstallDirectSeenReceiptGuardIfNeeded(void);

/// Sparkle is about to send a read receipt on purpose (eye button, Mark seen on):
/// receipts go through for a moment. The chat id is only used for the log.
void SPKDirectSeenReceiptGuardAllow(NSString *_Nullable threadId);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
