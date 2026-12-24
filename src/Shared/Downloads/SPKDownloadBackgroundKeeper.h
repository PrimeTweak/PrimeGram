#import <Foundation/Foundation.h>

#import "SPKDownloadTypes.h"

NS_ASSUME_NONNULL_BEGIN

/// Keeps the downloads running when the app is left: first with the time iOS gives, then by
/// playing silence, which other sounds do not notice. Stops at the end or on return.
@interface SPKDownloadBackgroundKeeper : NSObject

@property (class, nonatomic, readonly) SPKDownloadBackgroundKeeper *shared;

/// Called when a download starts or ends.
- (void)setHasActiveWork:(BOOL)hasActiveWork;

/// Counts the downloads that end while the app is away, for the notification.
- (void)noteItemFinishedWithSuccess:(BOOL)success destination:(SPKDownloadDestination)destination;

/// Asks for permission to send notifications, from the setting only.
+ (void)requestNotificationAuthorization;

@end

NS_ASSUME_NONNULL_END
