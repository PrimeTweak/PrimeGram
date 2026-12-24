// Buttons and texts that disappear from screenshots when that option is on.

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Sent when that option changes.
FOUNDATION_EXPORT NSNotificationName const SPKHideUIOnCapturePreferenceDidChangeNotification;

/// Lets a button be brighter over an HDR video, where iOS allows it.
FOUNDATION_EXPORT void SPKChromeEnableExtendedDynamicRangeContent(UIView *view);

// MARK: - Hidden content

@interface SPKChromeCanvas : UIView
@property (nonatomic, readonly) UIView *contentContainer;
@end

#ifdef __cplusplus
extern "C" {
#endif

/// YES for a view used to hide the tweak from screenshots.
BOOL SPKChromeCanvasOwnsSecureField(UITextField *field);

/// Marks such a view, so the option that allows screenshots of Instants leaves it alone.
void SPKChromeMarkSecureFieldOwned(UITextField *field);

#ifdef __cplusplus
}
#endif

// MARK: - Button

@interface SPKChromeButton : UIButton
- (instancetype)initWithDiameter:(CGFloat)diameter NS_DESIGNATED_INITIALIZER;

@property (nonatomic, assign, readonly) CGFloat diameter;
@property (nonatomic, assign) UIOffset iconOffset;
@property (nonatomic, copy) UIColor *iconTint;
@property (nonatomic, copy) UIColor *bubbleColor;
/// A blur behind the icon. nil removes it.
@property (nonatomic, strong, nullable) UIVisualEffect *bubbleEffect;
@property (nonatomic, strong, readonly) UIImageView *iconView;

/// Called when its menu opens.
@property (nonatomic, copy, nullable) void (^menuWillDisplayHandler)(void);

/// Shows an Instagram icon.
- (void)setIconResource:(NSString *)resourceName pointSize:(CGFloat)pointSize;

/// Adds a view that also disappears from screenshots, such as a number.
- (void)addChromeSubview:(UIView *)view;

/// What to attach that view to.
@property (nonatomic, strong, readonly) UIView *chromeAnchorView;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithFrame:(CGRect)frame NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
@end

// MARK: - Text

/// A text with an icon, hidden from screenshots too. It has its own size and never changes.
@interface SPKChromeLabel : UIView
- (instancetype)initWithText:(nullable NSString *)text
                        icon:(nullable UIImage *)icon
                        font:(UIFont *)font
                       color:(UIColor *)color NS_DESIGNATED_INITIALIZER;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithFrame:(CGRect)frame NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
@end

#ifdef __cplusplus
extern "C" {
#endif

// The same button, for a bar.
UIBarButtonItem *SPKChromeBarButtonItem(id target, SEL action, SPKChromeButton **outButton);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
