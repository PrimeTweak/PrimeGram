#import <UIKit/UIKit.h>

#import "SPKTrimCrop.h"

NS_ASSUME_NONNULL_BEGIN

/// The page that crops, turns and flips a video. It only returns the choice; the video is
/// converted once, at the end.
@interface SPKVideoCropViewController : UIViewController

/// `lockedAspectRatio` is a fixed shape, 0 for a free one. `initialCrop` is the previous
/// choice. nil when cancelled.
+ (void)presentForVideoURL:(NSURL *)videoURL
         lockedAspectRatio:(CGFloat)lockedAspectRatio
               initialCrop:(nullable SPKTrimCrop *)initialCrop
                     title:(nullable NSString *)title
                      from:(UIViewController *)presenter
                completion:(void (^)(SPKTrimCrop *_Nullable crop))completion;

@end

NS_ASSUME_NONNULL_END
