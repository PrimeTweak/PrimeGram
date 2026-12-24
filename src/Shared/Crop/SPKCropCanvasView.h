#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// How the frame behaves.
typedef NS_ENUM(NSInteger, SPKCropAspectMode) {
    /// One fixed shape, for Instants.
    SPKCropAspectModeLocked = 0,
    /// Free, with a choice of shapes.
    SPKCropAspectModeFreeform = 1,
};

/// The shapes. `Original` is the one of the photo; `Freeform` moves each corner alone.
typedef NS_ENUM(NSInteger, SPKCropAspect) {
    SPKCropAspectOriginal = 0,
    SPKCropAspectFreeform,
    SPKCropAspectSquare,
    SPKCropAspectPortrait23,   // 2:3
    SPKCropAspectLandscape32,  // 3:2
    SPKCropAspectPortrait34,   // 3:4
    SPKCropAspectLandscape43,  // 4:3
    SPKCropAspectPortrait45,   // 4:5
    SPKCropAspectLandscape54,  // 5:4
    SPKCropAspectPortrait916,  // 9:16
    SPKCropAspectLandscape169, // 16:9
};

/// The shapes in order, shared by every editor.
FOUNDATION_EXPORT NSInteger SPKCropAspectPresetCount(void);
FOUNDATION_EXPORT SPKCropAspect SPKCropAspectPresetAtIndex(NSInteger index);
FOUNDATION_EXPORT NSString *SPKCropAspectTitle(SPKCropAspect aspect);
/// Width divided by height, or 0 for the first two.
FOUNDATION_EXPORT CGFloat SPKCropAspectRatio(SPKCropAspect aspect);

/// The row of buttons: turn left, flip, turn right. Shared by the photo and video editors.
FOUNDATION_EXPORT UIView *SPKCropMakeToolRow(id target, SEL rotateLeft, SEL flip, SEL rotateRight);

/// The area where a photo or a video is moved and zoomed under a frame. The editor turns or
/// flips the content, then gives its new size.
@interface SPKCropCanvasView : UIView

/// What is cropped, with its size.
- (void)setContentView:(UIView *)contentView contentSize:(CGSize)contentSize;

/// The new size, after a turn.
- (void)setContentSize:(CGSize)contentSize;

@property (nonatomic, readonly) CGSize contentSize;

/// Set before the area shows.
@property (nonatomic, assign) SPKCropAspectMode aspectMode;

/// The fixed shape, 1.0 for a square.
@property (nonatomic, assign) CGFloat lockedAspectRatio;

/// The chosen shape.
@property (nonatomic, assign) SPKCropAspect aspect;

/// What is inside the frame, from 0 to 1. Empty before the area shows.
@property (nonatomic, readonly) CGRect normalizedCropRect;

/// Puts the frame back to its largest size.
- (void)resetCrop;

/// Puts back a previous choice.
- (void)restoreNormalizedCropRect:(CGRect)normalizedRect;

@end

NS_ASSUME_NONNULL_END
