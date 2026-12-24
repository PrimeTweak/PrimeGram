#import <UIKit/UIKit.h>

#import "SPKPlaybackSpeedStore.h"

NS_ASSUME_NONNULL_BEGIN

/// The video controlled by the panel. Everything is asked again at each update, so it follows
/// the reel or the story.
@interface SPKPlaybackTarget : NSObject
/// NO when there is no video any more.
@property (nonatomic, copy) BOOL (^isAvailable)(void);
@property (nonatomic, copy) double (^currentTime)(void);
@property (nonatomic, copy) double (^duration)(void);
@property (nonatomic, copy) BOOL (^isPlaying)(void);
/// Moves to a time, then calls `completion`. One at a time.
@property (nonatomic, copy) void (^seek)(double time, void (^completion)(void));
@property (nonatomic, copy) void (^togglePlayback)(void);
/// Plays again after a move, if it had stopped.
@property (nonatomic, copy, nullable) void (^resumeAfterSeek)(void);
/// The video, to remember its speed.
@property (nonatomic, copy) id _Nullable (^speedItem)(void);
@property (nonatomic, copy) void (^applySpeed)(double speed);
@end

#ifdef __cplusplus
extern "C" {
#endif

/// Shows the panel next to `anchor`.
void SPKPlaybackPanelPresent(UIView *anchor, SPKPlaybackSurface surface, SPKPlaybackTarget *target);
/// Same, over `source`. It still closes with `anchor`.
void SPKPlaybackPanelPresentFromSource(UIView *anchor, UIView *_Nullable source, SPKPlaybackSurface surface, SPKPlaybackTarget *target);
/// The view under the panel was replaced by another one.
void SPKPlaybackPanelAdoptSource(UIView *anchor, UIView *source);
void SPKPlaybackPanelDismiss(BOOL animated);
BOOL SPKPlaybackPanelIsPresentedForAnchor(UIView *_Nullable anchor);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
