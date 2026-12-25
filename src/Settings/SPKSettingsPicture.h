#import <UIKit/UIKit.h>

#import "SPKPictureDrawing.h"
#import "SPKSetting.h"

NS_ASSUME_NONNULL_BEGIN

// The picture of an Instagram screen at the top of its settings page. A tap hides an element or
// brings it back. − means shown, + hidden, ••• more options when held.

/// The small round mark of what can be touched. It only informs: the whole element is the button.
@interface SPKPictureSign : UIView
- (void)showHidden:(BOOL)hidden options:(BOOL)options;
@end

/// The line under a picture. Each gesture is a symbol, a word such as "Tap", and what it does.
NSAttributedString *SPKPictureGestures(NSArray<NSArray<NSString *> *> *gestures, UITraitCollection *traits);

/// "**name** outcome", for a moment in place of that line.
NSAttributedString *SPKPictureChange(NSString *name, NSString *outcome);
FOUNDATION_EXPORT NSTimeInterval const SPKPictureMessageDuration;

/// A view that turns pale and gray while a switch of `rows` is off.
@interface SPKPicturePart : UIView
/// How much of it is left then. Something over a photo needs more to stay readable.
@property (nonatomic) CGFloat hiddenAlpha;
- (instancetype)initWithContent:(UIView *)content rows:(NSArray<SPKSetting *> *)rows;
@end

/// A part that can be touched. When its first row is a switch, a tap flips it and the other
/// rows are its options. Otherwise a tap opens them all.
@interface SPKPictureElement : UIView

@property (nonatomic, copy, readonly) NSArray<SPKSetting *> *rows;
/// nil when the element has nothing to hide.
@property (nonatomic, strong, readonly, nullable) SPKSetting *hidingRow;
/// The options that apply right now.
@property (nonatomic, copy, readonly) NSArray<SPKSetting *> *options;

/// `content` fills the element. The parts are found inside it.
- (instancetype)initWithName:(NSString *)name content:(UIView *)content rows:(NSArray<SPKSetting *> *)rows;

- (void)addSignAtLeading:(CGFloat)leading top:(CGFloat)top;
- (void)addSignAtTrailing:(CGFloat)trailing top:(CGFloat)top;

@end

@class SPKSettingsPictureView;

@protocol SPKSettingsPictureDelegate <NSObject>
- (void)picture:(SPKSettingsPictureView *)picture toggleElement:(SPKPictureElement *)element;
- (void)picture:(SPKSettingsPictureView *)picture openOptionsOfElement:(SPKPictureElement *)element;
- (void)pictureDidTapInfo:(SPKSettingsPictureView *)picture;
@end

/// The picture, its instructions and its ⓘ button. A page draws in `canvas`, then calls
/// `finishBuilding`.
@interface SPKSettingsPictureView : UIView

@property (nonatomic, weak, nullable) id<SPKSettingsPictureDelegate> delegate;
@property (nonatomic, strong, readonly) UIView *canvas;
@property (nonatomic, copy, readonly) NSArray<SPKPictureElement *> *elements;

- (instancetype)initWithCanvasHeight:(CGFloat)canvasHeight;
/// Several screens share the canvas, with a control above it to pick one.
- (instancetype)initWithCanvasHeight:(CGFloat)canvasHeight sceneTitles:(nullable NSArray<NSString *> *)titles;
/// One view per title, each filling the canvas.
@property (nonatomic, copy, readonly) NSArray<UIView *> *scenes;
- (void)finishBuilding;

/// Height of the whole view, for the table header it becomes.
@property (nonatomic, readonly) CGFloat preferredHeight;

/// Reads every setting again. Subclasses add what is specific to their screen.
- (void)refreshAnimated:(BOOL)animated NS_REQUIRES_SUPER;

/// Shows "**name** outcome" under the picture for a moment.
- (void)showChangeOf:(NSString *)name outcome:(NSString *)outcome;

@end

NS_ASSUME_NONNULL_END
