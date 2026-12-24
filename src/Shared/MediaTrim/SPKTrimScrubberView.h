#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@class SPKTrimScrubberView;

@protocol SPKTrimScrubberViewDelegate <NSObject>
@optional
/// The finger touches the bar.
- (void)trimScrubberDidBeginInteraction:(SPKTrimScrubberView *)scrubber;
/// The start moved, in seconds.
- (void)trimScrubber:(SPKTrimScrubberView *)scrubber didChangeStartTime:(NSTimeInterval)startTime;
/// The end moved.
- (void)trimScrubber:(SPKTrimScrubberView *)scrubber didChangeEndTime:(NSTimeInterval)endTime;
/// The position moved.
- (void)trimScrubber:(SPKTrimScrubberView *)scrubber didScrubToTime:(NSTimeInterval)time;
/// The finger leaves the bar.
- (void)trimScrubberDidEndInteraction:(SPKTrimScrubberView *)scrubber;
@end

/// The bar where a part of a video is chosen: two handles, a position, and images behind.
/// Moving the finger away from the bar makes the movement slower. `frameOnlyMode` chooses one
/// image.
@interface SPKTrimScrubberView : UIView

@property (nonatomic, weak) id<SPKTrimScrubberViewDelegate> delegate;

/// The duration, in seconds.
@property (nonatomic, assign) NSTimeInterval duration;
/// The shortest part.
@property (nonatomic, assign) NSTimeInterval minimumDuration;
/// The longest part, 0 for no limit. Past it, the other handle follows.
@property (nonatomic, assign) NSTimeInterval maximumDuration;

@property (nonatomic, assign, readonly) NSTimeInterval startTime;
@property (nonatomic, assign, readonly) NSTimeInterval endTime;

/// The position. Setting it does not call the delegate.
@property (nonatomic, assign) NSTimeInterval playheadTime;

/// YES chooses one image.
@property (nonatomic, assign, getter=isFrameOnlyMode) BOOL frameOnlyMode;

/// YES draws the waves of a sound.
@property (nonatomic, assign, getter=isWaveformMode) BOOL waveformMode;

/// The time of the image.
@property (nonatomic, assign, readonly) NSTimeInterval frameTime;

/// Loads the images.
- (void)loadThumbnailsForAsset:(AVAsset *)asset;

/// Loads the waves of a sound.
- (void)loadWaveformForAsset:(AVAsset *)asset;

/// Sets both handles.
- (void)setStartTime:(NSTimeInterval)start endTime:(NSTimeInterval)end;

@end

NS_ASSUME_NONNULL_END
