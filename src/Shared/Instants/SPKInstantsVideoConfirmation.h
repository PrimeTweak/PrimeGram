#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Sent when the video was accepted, so the camera shows its live image again.
FOUNDATION_EXPORT NSNotificationName const SPKInstantsVideoSendConfirmedNotification;

/// Tells that the shutter is held, to ask the question at the end of the video.
FOUNDATION_EXPORT void SPKInstantsVideoConfirmationHandleLongPress(UIView *captureButton,
                                                                   UIGestureRecognizer *gesture);

NS_ASSUME_NONNULL_END
