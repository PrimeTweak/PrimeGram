#import <UIKit/UIKit.h>

typedef NS_ENUM(NSUInteger, SPKNotificationTone) {
    SPKNotificationToneSuccess = 0,
    SPKNotificationToneError = 1,
    SPKNotificationToneInfo = 2
};

/// One banner, drawn by Instagram's own view.
@interface SPKNotificationPillView : UIView

/// A banner that follows some work.
+ (instancetype)progressPill;
/// A banner that says something.
+ (instancetype)messagePillWithTitle:(NSString *)title
                            subtitle:(nullable NSString *)subtitle
                                icon:(nullable UIImage *)icon;

/// Shows another message in the same banner.
- (void)showMessageWithTitle:(NSString *)title
                    subtitle:(nullable NSString *)subtitle
                        icon:(nullable UIImage *)icon;

/// The button on the right, such as "View". A tap elsewhere does the same, unless `onTap` is
/// set. Call it after the message.
- (void)setActionTitle:(nullable NSString *)title handler:(nullable void (^)(void))handler;

/// A tap outside the button, once the work is over.
@property (nonatomic, copy, nullable) void (^onTap)(void);

/// A picture in place of the icon, round for a person.
- (void)setPicture:(nullable UIImage *)picture round:(BOOL)round;

/// From 0.0 to 1.0.
- (void)setProgress:(float)progress animated:(BOOL)animated;
- (void)updateProgressTitle:(nullable NSString *)title subtitle:(nullable NSString *)subtitle;

/// Turns without a percentage. Call it last.
- (void)setProgressIndeterminate:(BOOL)indeterminate;

/// How the work ended.
- (void)showSuccessWithTitle:(nullable NSString *)title
                    subtitle:(nullable NSString *)subtitle
                        icon:(nullable UIImage *)icon;
- (void)showErrorWithTitle:(nullable NSString *)title subtitle:(nullable NSString *)subtitle;
- (void)showInfoWithTitle:(nullable NSString *)title
                 subtitle:(nullable NSString *)subtitle
                     icon:(nullable UIImage *)icon;

/// Closes now.
- (void)dismiss;

/// "Cancel" was tapped.
@property (nonatomic, copy, nullable) void (^onCancel)(void);

/// NO when the work cannot be stopped: no "Cancel".
@property (nonatomic) BOOL cancellable;

/// A tap during the work. The banner stays open.
@property (nonatomic, copy, nullable) void (^onTapWhenProgress)(void);

/// The work has ended.
@property (nonatomic, copy, nullable) void (^onTonePresented)(SPKNotificationTone tone);

/// It shows progress again.
@property (nonatomic, copy, nullable) void (^onReturnedToProgress)(void);

/// It is gone.
@property (nonatomic, copy, nullable) void (^onDidDismiss)(void);

/// YES during the work.
@property (nonatomic, readonly) BOOL running;

/// YES with a button to tap.
@property (nonatomic, readonly) BOOL hasButton;

/// YES while it is closing.
@property (nonatomic, readonly) BOOL isDismissing;

/// Moves the banner.
@property (nonatomic, strong, nullable) NSLayoutConstraint *positionConstraint;
@property (nonatomic, readonly) CGFloat contentHeight;
/// Between the safe area and the edge it comes from. Negative above the keyboard or a sheet.
@property (nonatomic, assign) CGFloat edgeInset;
/// Its position before it comes and after it leaves.
@property (nonatomic, readonly) CGFloat hiddenOffset;
@property (nonatomic, readonly) CGFloat hiddenAlpha;

/// A small movement, for a message shown again.
- (void)animatePulse;

@end
