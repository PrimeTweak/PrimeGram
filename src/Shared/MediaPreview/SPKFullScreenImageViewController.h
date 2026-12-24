#import <UIKit/UIKit.h>

@class SPKMediaItem;

@protocol SPKFullScreenContentDelegate <NSObject>
@optional
- (void)mediaContentDidTap:(UIViewController *)controller;
- (void)mediaContent:(UIViewController *)controller didFailWithError:(NSError *)error;
/// Tells when the photo is zoomed.
- (void)mediaContent:(UIViewController *)controller didChangeZoomState:(BOOL)isZoomed;
/// Tells when text is selected, since iOS then shows its own button at the bottom.
- (void)mediaContent:(UIViewController *)controller
    didChangeLiveTextHighlight:(BOOL)highlighted;
/// The video now plays in a small window: the viewer hides, but stays ready to come back.
- (void)mediaContentWillStartPictureInPicture:(UIViewController *)controller;
/// The small window goes back to the viewer.
- (void)mediaContent:(UIViewController *)controller
    restorePictureInPictureWithCompletion:(void (^)(BOOL restored))completion;
/// The small window has closed.
- (void)mediaContentDidStopPictureInPicture:(UIViewController *)controller;
@end

NS_ASSUME_NONNULL_BEGIN

/// On an iPhone with a Home button, the photo stays between the bars.
static inline BOOL SPKFullScreenPreviewShouldInsetMediaBetweenBars(void) {
    UIWindow *window = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]])
            continue;
        for (UIWindow *candidate in ((UIWindowScene *)scene).windows) {
            if (candidate.isKeyWindow) {
                window = candidate;
                break;
            }
            if (!window)
                window = candidate;
        }
        if (window.isKeyWindow)
            break;
    }
    // A phone without a Home button uses the whole screen.
    return window.safeAreaInsets.bottom <= 0.0;
}

/// YES when this phone can find text in a photo.
FOUNDATION_EXPORT BOOL SPKLiveTextIsSupported(void);

@interface SPKFullScreenImageViewController : UIViewController

@property (nonatomic, strong, readonly) SPKMediaItem *mediaItem;
@property (nonatomic, weak) id<SPKFullScreenContentDelegate> delegate;
@property (nonatomic, readonly) BOOL isZoomed;

- (instancetype)initWithMediaItem:(SPKMediaItem *)item;
- (void)preloadContent;
- (void)cleanup;
- (void)resetZoomIfNeeded;
- (void)applyMediaContentInsets:(UIEdgeInsets)insets;
/// Where the bottom bar starts, so the buttons over the photo stay in place.
- (void)applyChromeBottomLimit:(CGFloat)bottomLimit;

@end

NS_ASSUME_NONNULL_END
