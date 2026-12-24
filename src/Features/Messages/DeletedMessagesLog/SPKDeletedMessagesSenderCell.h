#import "SPKDeletedMessagesModels.h"
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

extern NSString *const SPKDeletedMessagesSenderCellReuseID;

// A row of the list: picture, name, last message and when it was deleted. Blocked people are
// pale.
@interface SPKDeletedMessagesSenderCell : UITableViewCell

- (void)configureWithGroup:(SPKDeletedMessageGroup *)group;

@end

NS_ASSUME_NONNULL_END
