#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Shows a video turned and flipped, without converting it. Used by the crop page and by the
/// editor. The video can only be in one place at a time.
@interface SPKVideoCropContentView : UIView

- (instancetype)initWithPlayer:(nullable AVPlayer *)player orientedSize:(CGSize)orientedSize;

/// Its size, the right way up.
@property (nonatomic, assign, readonly) CGSize orientedSize;

/// Quarter turns to the right, from 0 to 3.
@property (nonatomic, assign) NSInteger rotationQuarters;

/// Flipped, after the turn.
@property (nonatomic, assign) BOOL mirrored;

@property (nonatomic, strong, readonly) AVPlayerLayer *playerLayer;

/// Its size after the turn.
- (CGSize)rotatedSize;

@end

NS_ASSUME_NONNULL_END
