#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#import "../ActionButton/ActionButtonCore.h"
#import "../Downloads/SPKDownloadTypes.h"

@class SPKGallerySaveMetadata;

NS_ASSUME_NONNULL_BEGIN

/// What the auto-save of stories, messages and Instants share: where, in what quality, and the
/// messages shown.

// The settings of auto-save.
FOUNDATION_EXPORT NSString *const kSPKAutoSaveDestinationKey;
FOUNDATION_EXPORT NSString *const kSPKAutoSaveVideoQualityKey;
FOUNDATION_EXPORT NSString *const kSPKAutoSavePhotoQualityKey;
FOUNDATION_EXPORT NSString *const kSPKAutoSaveKeepHistoryKey;

#ifdef __cplusplus
extern "C" {
#endif

/// The Gallery by default, or Photos.
SPKDownloadDestination SPKAutoSaveDestination(void);

/// Saves a photo or a video without asking anything. One message shows at the first save and
/// one at the end, not one for each. NO when nothing can be downloaded.
BOOL SPKAutoSaveSubmitMedia(id _Nullable media,
                            SPKActionButtonSource source,
                            NSString *_Nullable username,
                            NSString *notificationIdentifier);

/// Declares the message of a feature, so its saves are counted.
void SPKAutoSaveRegisterNotificationIdentifier(NSString *identifier);

/// Starts counting the saves. Can be called several times.
void SPKAutoSaveStartWatching(void);

/// The viewer has closed. The summary shows once every save is over, or after a time limit.
void SPKAutoSaveSessionDidEnd(void);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
