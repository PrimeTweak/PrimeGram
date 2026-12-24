#import "SPKFullScreenImageViewController.h"
#import <AVKit/AVKit.h>
#import <UIKit/UIKit.h>

@class SPKMediaItem;

NS_ASSUME_NONNULL_BEGIN

@interface SPKFullScreenVideoViewController : UIViewController

@property (nonatomic, strong, readonly) SPKMediaItem *mediaItem;
@property (nonatomic, weak) id<SPKFullScreenContentDelegate> delegate;
@property (nonatomic, strong, readonly, nullable) UIView *contentOverlayView;
@property (nonatomic, readonly) BOOL isZoomed;
/// YES while it plays, or is about to.
@property (nonatomic, readonly) BOOL isPlaybackActive;

- (instancetype)initWithMediaItem:(SPKMediaItem *)item;
- (void)preloadContent;
- (void)prepareForDisplay;
/// Loads another file, after a change made by the editor.
- (void)reloadWithFileURL:(NSURL *)url;
- (void)cleanup;
- (void)resetZoomIfNeeded;
- (void)setPlayerControlOverlayInsets:(UIEdgeInsets)insets animated:(BOOL)animated;
/// Keeps the controls of the video above the bottom bar.
- (void)synchronizePlayerControlsToBottomBoundaryInset:(CGFloat)bottomInset
                                              animated:(BOOL)animated;
- (void)applyMediaContentInsets:(UIEdgeInsets)insets;
- (void)play;
- (void)pause;
/// Pauses when the page leaves. It plays again only if it was playing.
- (void)suspendPlayback;

@end

NS_ASSUME_NONNULL_END
