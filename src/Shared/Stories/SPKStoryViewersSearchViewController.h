#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// The list of people who saw a story, with a search and filters. Nothing is saved.
@interface SPKStoryViewersSearchViewController : UIViewController

- (instancetype)initWithMediaID:(NSString *)mediaID
                          title:(nullable NSString *)title;

// Opens the list.
+ (void)presentForMediaID:(NSString *)mediaID title:(nullable NSString *)title;

@end

NS_ASSUME_NONNULL_END
