#import <UIKit/UIKit.h>

#import "SPKSetting.h"

NS_ASSUME_NONNULL_BEGIN

// The live picture of an Instagram screen at the top of its settings page. What is drawn can
// be changed, the rest is a plain gray shape. Tap an element for its settings, hold it to hide it.

/// What a hold acts on: a view that fades while the switch of `row` is off.
@interface SPKPicturePart : UIView

@property (nonatomic, strong, readonly) SPKSetting *row;

/// `marked` adds a crossed-out eye while hidden, for blocks a fade alone leaves unclear.
- (instancetype)initWithContent:(UIView *)content row:(SPKSetting *)row marked:(BOOL)marked;

@end

/// A touchable element: its settings, and the parts of it that can be hidden.
@interface SPKPictureElement : UIView

/// Listed in this order by the element's menu.
@property (nonatomic, copy, readonly) NSArray<SPKSetting *> *rows;

/// `content` fills the element. The parts are found inside it.
- (instancetype)initWithName:(NSString *)name content:(UIView *)content rows:(NSArray<SPKSetting *> *)rows;

@end

@class SPKSettingsPictureView;

@protocol SPKSettingsPictureDelegate <NSObject>
- (void)picture:(SPKSettingsPictureView *)picture didTapElement:(SPKPictureElement *)element;
/// `part` is nil when the element has nothing to hide.
- (void)picture:(SPKSettingsPictureView *)picture didHoldElement:(SPKPictureElement *)element part:(nullable SPKPicturePart *)part;
- (void)pictureDidTapInfo:(SPKSettingsPictureView *)picture;
@end

/// The picture, the line under it and its ⓘ button. A page subclasses it, fills
/// `canvas`, then calls `finishBuilding`.
@interface SPKSettingsPictureView : UIView

@property (nonatomic, weak, nullable) id<SPKSettingsPictureDelegate> delegate;
@property (nonatomic, strong, readonly) UIView *canvas;
@property (nonatomic, copy, readonly) NSArray<SPKPictureElement *> *elements;

- (instancetype)initWithCanvasHeight:(CGFloat)canvasHeight;
- (void)finishBuilding;

/// Height of the whole view, for the table header it becomes.
@property (nonatomic, readonly) CGFloat preferredHeight;

/// Reads every setting again. Subclasses add what is specific to their screen.
- (void)refreshAnimated:(BOOL)animated NS_REQUIRES_SUPER;

/// Shows "**name** outcome" under the picture for a moment.
- (void)showChangeOf:(NSString *)name outcome:(NSString *)outcome;

@end

#pragma mark - Drawing helpers

/// The gray shape standing for what cannot be changed.
UIView *SPKPictureShape(CGFloat width, CGFloat height, CGFloat radius);
UIImageView *SPKPictureIcon(NSString *iconName, CGFloat side);
UILabel *SPKPictureLabel(NSString *text, UIFont *font, UIColor *color);
UIStackView *SPKPictureRow(NSArray<UIView *> *views, CGFloat spacing);
/// Takes the room left in a row.
UIView *SPKPictureSpacer(void);

NS_ASSUME_NONNULL_END
