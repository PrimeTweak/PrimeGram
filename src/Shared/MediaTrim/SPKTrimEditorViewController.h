#import <UIKit/UIKit.h>

#import "SPKTrimConfiguration.h"
#import "SPKTrimResult.h"

NS_ASSUME_NONNULL_BEGIN

@class SPKTrimEditorViewController;

/// The editor that cuts a video or a sound. It returns a file and never saves it.
@interface SPKTrimEditorViewController : UIViewController

@property (nonatomic, copy, nullable) void (^completion)(SPKTrimResult *_Nullable result);

- (instancetype)initWithConfiguration:(SPKTrimConfiguration *)configuration;

/// Opens the editor. nil when cancelled.
+ (void)presentWithConfiguration:(SPKTrimConfiguration *)configuration
                            from:(UIViewController *)presenter
                      completion:(nullable void (^)(SPKTrimResult *_Nullable result))completion;

@end

NS_ASSUME_NONNULL_END
