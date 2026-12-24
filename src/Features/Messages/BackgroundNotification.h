#import <Foundation/Foundation.h>

#ifdef __cplusplus
extern "C" {
#endif

/// Asks iOS for the right to show notifications. iOS only asks the first time.
void SPKBackgroundNotificationRequestAuthorization(void);

/// Posts an iOS notification, for when Instagram is not on screen. Grouped by chat.
void SPKBackgroundNotificationPost(NSString *title, NSString *_Nullable subtitle, NSString *_Nullable body, NSString *_Nullable threadID);

#ifdef __cplusplus
}
#endif
