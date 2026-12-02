#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SPKDownloadsHistoryViewController : UIViewController
/// Leaves out the settings button, for a history opened from the Downloads settings.
@property (nonatomic) BOOL hidesSettingsButton;
@end

NS_ASSUME_NONNULL_END
