#import <UIKit/UIKit.h>

#import "SPKSetting.h"

NS_ASSUME_NONNULL_BEGIN

// The live picture of an Instagram screen at the top of its settings page, drawn as Instagram
// shows it. A tap hides an element or brings it back. A sign marks each one: − while it shows,
// + while it is hidden, ••• when holding it opens more options.

/// A view that turns pale and gray while a switch of `rows` is off.
@interface SPKPicturePart : UIView
- (instancetype)initWithContent:(UIView *)content rows:(NSArray<SPKSetting *> *)rows;
@end

/// A touchable element. A first row that is a switch is what a tap flips; the others are its
/// options. With no switch first, every row is an option and the tap opens them.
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

/// A photo that fills its frame, over a gray ground until it is loaded. `sample` stands in
/// when there is nothing to load or it fails.
@interface SPKPicturePhotoView : UIImageView
- (void)showPhotoAtURL:(nullable NSURL *)url sample:(nullable UIImage *)sample;
- (void)showAvatarOfPK:(nullable NSString *)pk URL:(nullable NSString *)url sample:(nullable UIImage *)sample;
@end

UIImageView *SPKPictureIcon(NSString *iconName, CGFloat side);
UILabel *SPKPictureLabel(NSString *_Nullable text, UIFont *font, UIColor *color);
UIStackView *SPKPictureRow(NSArray<UIView *> *views, CGFloat spacing);
/// Takes the room left in a row.
UIView *SPKPictureSpacer(void);

NS_ASSUME_NONNULL_END
