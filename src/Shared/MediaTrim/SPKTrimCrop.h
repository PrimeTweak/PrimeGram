#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// What is done to the picture of a video: turned, flipped, then cropped. The rectangle is the
/// one drawn on the screen.
@interface SPKTrimCrop : NSObject <NSCopying>

/// The rectangle, from 0 to 1.
@property (nonatomic, assign) CGRect normalizedRect;

/// Quarter turns to the right, from 0 to 3.
@property (nonatomic, assign) NSInteger rotationQuarters;

/// Flipped after the turn.
@property (nonatomic, assign) BOOL mirrored;

/// YES when nothing changes, so the video is not converted.
@property (nonatomic, readonly) BOOL isIdentity;

+ (instancetype)cropWithNormalizedRect:(CGRect)normalizedRect
                      rotationQuarters:(NSInteger)rotationQuarters
                              mirrored:(BOOL)mirrored;

/// The size after the turn.
- (CGSize)rotatedSizeForOrientedSize:(CGSize)orientedSize;

/// The rectangle in pixels. Always even numbers, which videos need.
- (CGRect)pixelRectForOrientedSize:(CGSize)orientedSize;

/// The same for FFmpeg, or nil when nothing changes.
- (nullable NSString *)ffmpegFilterForOrientedSize:(CGSize)orientedSize;

@end

NS_ASSUME_NONNULL_END
