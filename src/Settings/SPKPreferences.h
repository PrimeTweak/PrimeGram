#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString *const kSPKPrefInterfaceDisableLiquidGlass;
FOUNDATION_EXPORT NSString *const kSPKPrefSparkleAppearance;
FOUNDATION_EXPORT NSString *const kSPKPrefInterfaceLiquidGlassTabBarMode;
FOUNDATION_EXPORT NSString *const kSPKPrefInterfaceScrollEdgeStyle;
// Sent when the scroll edge style changes, so open screens follow.
FOUNDATION_EXPORT NSNotificationName const SPKScrollEdgeStyleDidChangeNotification;
FOUNDATION_EXPORT NSString *const kSPKPrefInstantsDisableCameraControl;

#ifdef __cplusplus
extern "C" {
#endif

NSString *SPKPrefActionButtonConfigKey(NSString *topicKey);
NSString *SPKPrefActionButtonDefaultActionKey(NSString *topicKey);
NSString *SPKPrefActionButtonBulkDownloadKey(NSString *topicKey);
NSString *SPKPrefActionButtonBulkCopyKey(NSString *topicKey);
NSString *SPKPrefNotificationSectionKey(NSString *sectionIdentifier);

/// YES on an iPhone with a Camera Control button.
BOOL SPKDeviceHasCameraControl(void);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
