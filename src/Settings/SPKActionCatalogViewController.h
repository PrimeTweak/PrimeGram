#pragma once

#import "../Shared/ActionButton/SPKActionButtonConfiguration.h"
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// The "+" of Configure Menu: the actions that are nowhere in the menu yet. Several can be
// picked at once.
@interface SPKActionCatalogViewController : UIViewController

- (instancetype)initWithConfiguration:(SPKActionButtonConfiguration *)configuration
                             onChange:(dispatch_block_t)onChange;

@end

NS_ASSUME_NONNULL_END
