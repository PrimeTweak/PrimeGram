#import <UIKit/UIKit.h>

typedef NS_ENUM(NSUInteger, SPKNotificationTone) {
    SPKNotificationToneSuccess = 0,
    SPKNotificationToneError = 1,
    SPKNotificationToneInfo = 2
};

@interface SPKNotificationPillView : UIView

+ (instancetype)progressPill;
+ (instancetype)toastPillWithTitle:(NSString *)title
                          subtitle:(nullable NSString *)subtitle
                              icon:(nullable UIImage *)icon
                              tone:(SPKNotificationTone)tone;

/// Shows another message in the same banner.
- (void)configureForToastModeWithTitle:(NSString *)title
                              subtitle:(nullable NSString *)subtitle
                                  icon:(nullable UIImage *)icon
                                  tone:(SPKNotificationTone)tone;

- (void)setPresentationTopConstraint:(NSLayoutConstraint *)constraint;
/// How much it moved up for the keyboard.
@property (nonatomic, assign) CGFloat presentationBottomLift;

/// YES in Instagram's style.
@property (nonatomic, readonly) BOOL instagramSkin;

/// From 0.0 to 1.0.
- (void)setProgress:(float)progress animated:(BOOL)animated;
- (void)setProgress:(float)progress
          bytesWritten:(int64_t)bytesWritten
    totalBytesExpected:(int64_t)totalBytesExpected
              animated:(BOOL)animated;
- (void)updateProgressTitle:(nullable NSString *)title subtitle:(nullable NSString *)subtitle;

/// Turns without a percentage. Call it last.
- (void)setProgressIndeterminate:(BOOL)indeterminate;

- (void)showSuccessWithTitle:(nullable NSString *)title
                    subtitle:(nullable NSString *)subtitle
                        icon:(nullable UIImage *)icon;

/// Shows an error.
- (void)showError:(NSString *)message;
- (void)showErrorWithTitle:(nullable NSString *)title
                  subtitle:(nullable NSString *)subtitle
                      icon:(nullable UIImage *)icon;

/// Shows an information.
- (void)showInfoWithTitle:(nullable NSString *)title
                 subtitle:(nullable NSString *)subtitle
                     icon:(nullable UIImage *)icon;

/// Closes now.
- (void)dismiss;

/// The close button was tapped.
@property (nonatomic, copy) void (^onCancel)(void);

/// NO when the work cannot be stopped: no close button.
@property (nonatomic) BOOL cancellable;

/// A tap after an error, to try again.
@property (nonatomic, copy) void (^onRetry)(void);

/// A tap at the end.
@property (nonatomic, copy) void (^onTapWhenCompleted)(void);

/// A tap during the work. It stays open.
@property (nonatomic, copy) void (^onTapWhenProgress)(void);

/// The work has ended.
@property (nonatomic, copy) void (^onTonePresented)(SPKNotificationTone tone);

/// It shows progress again.
@property (nonatomic, copy) void (^onReturnedToProgress)(void);

/// It is gone.
@property (nonatomic, copy) void (^onDidDismiss)(void);

/// YES while it is closing.
@property (nonatomic, readonly) BOOL isDismissing;

/// A small movement of the icon, for a message shown again.
- (void)animateIconPulse;

@end
