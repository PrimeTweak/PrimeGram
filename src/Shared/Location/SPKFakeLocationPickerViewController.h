#import <UIKit/UIKit.h>

#import "SPKFakeLocation.h"

NS_ASSUME_NONNULL_BEGIN

/// The map where a place is chosen, by moving it under the pin or with a search. Returns the
/// place.
@interface SPKFakeLocationPickerViewController : UIViewController

@property (nonatomic, copy, nullable) void (^completion)(SPKFakeLocationPlace *place);

- (instancetype)initWithInitialPlace:(nullable SPKFakeLocationPlace *)place title:(NSString *)title;

/// Opens the map.
+ (void)presentFromViewController:(nullable UIViewController *)presenter
                     initialPlace:(nullable SPKFakeLocationPlace *)place
                            title:(NSString *)title
                       completion:(void (^)(SPKFakeLocationPlace *place))completion;

@end

NS_ASSUME_NONNULL_END
