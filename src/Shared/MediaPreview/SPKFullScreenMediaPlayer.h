#import <UIKit/UIKit.h>

#import "SPKMediaItem.h"  // for the types

@class SPKGalleryFile, SPKGallerySaveMetadata;

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, SPKFullScreenPlaybackSource) {
    SPKFullScreenPlaybackSourceUnknown = 0,
    SPKFullScreenPlaybackSourceFeed = 1,
    SPKFullScreenPlaybackSourceReels = 2,
    SPKFullScreenPlaybackSourceStories = 3,
    SPKFullScreenPlaybackSourceDirect = 4,
    SPKFullScreenPlaybackSourceProfile = 5,
    SPKFullScreenPlaybackSourceInstants = 6,
};

typedef void (^SPKMediaPreviewPlaybackBlock)(void);

@protocol SPKFullScreenMediaPlayerDelegate <NSObject>
@optional
- (void)fullScreenMediaPlayerDidDismiss;
- (void)fullScreenMediaPlayerDidDeleteFileAtIndex:(NSInteger)index;
@end

@interface SPKFullScreenMediaPlayer : UIViewController

@property (nonatomic, assign) BOOL isFromGallery;
@property (nonatomic, weak, nullable) id<SPKFullScreenMediaPlayerDelegate> delegate;

/// Pauses while a post or a profile is opened over it.
- (void)pauseForNavigationAway;
/// Plays again when it closes.
- (void)resumeAfterNavigationBack;

- (void)playItems:(NSArray<SPKMediaItem *> *)items
       startingAtIndex:(NSInteger)index
    fromViewController:(UIViewController *)presenter;

+ (void)showFileURL:(NSURL *)fileURL;
+ (void)showFileURL:(NSURL *)fileURL fromGallery:(BOOL)fromGallery;

/// Shows a file without any button. Its type is given, since the extension can be wrong for a
/// sound.
+ (void)showLocalFilePreview:(NSURL *)fileURL mediaType:(SPKMediaItemType)mediaType;

+ (void)showGalleryFiles:(NSArray<SPKGalleryFile *> *)files
         startingAtIndex:(NSInteger)index
      fromViewController:(UIViewController *)presenter;

+ (void)showMediaItems:(NSArray<SPKMediaItem *> *)items
       startingAtIndex:(NSInteger)index
              metadata:(nullable SPKGallerySaveMetadata *)metadata
        playbackSource:(SPKFullScreenPlaybackSource)playbackSource
            controller:(nullable UIViewController *)controller
         pausePlayback:(nullable SPKMediaPreviewPlaybackBlock)pausePlayback
        resumePlayback:(nullable SPKMediaPreviewPlaybackBlock)resumePlayback;

+ (void)showImage:(UIImage *)image
          metadata:(nullable SPKGallerySaveMetadata *)metadata
    playbackSource:(SPKFullScreenPlaybackSource)playbackSource
        controller:(nullable UIViewController *)controller
     pausePlayback:(nullable SPKMediaPreviewPlaybackBlock)pausePlayback
    resumePlayback:(nullable SPKMediaPreviewPlaybackBlock)resumePlayback;
+ (void)showRemoteImageURL:(NSURL *)url
                  metadata:(nullable SPKGallerySaveMetadata *)metadata
            playbackSource:(SPKFullScreenPlaybackSource)playbackSource
                controller:(nullable UIViewController *)controller
             pausePlayback:(nullable SPKMediaPreviewPlaybackBlock)pausePlayback
            resumePlayback:(nullable SPKMediaPreviewPlaybackBlock)resumePlayback;
/// Same, for the list of qualities.
+ (void)showRemoteImageURLPreview:(NSURL *)url;

@end

NS_ASSUME_NONNULL_END
