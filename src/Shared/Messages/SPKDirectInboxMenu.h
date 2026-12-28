#import <UIKit/UIKit.h>

#import "SPKDirectSeenContext.h"

NS_ASSUME_NONNULL_BEGIN

/// Gives the rows of a feature for the menu of a chat, or nil. Asked at each opening.
typedef NSArray<UIMenuElement *> *_Nullable (^SPKDirectInboxMenuProvider)(SPKDirectThreadContext *context, id viewModel);
typedef UIMenu *_Nullable (^SPKDirectInboxMenuTransformer)(SPKDirectThreadContext *context, id viewModel, UIMenu *menu);
/// Gives what shows the chat above its menu, or nil to keep Instagram's. `coordinator` is
/// Instagram's object that builds the menu.
typedef UIContextMenuContentPreviewProvider _Nullable (^SPKDirectInboxMenuPreviewSource)(SPKDirectThreadContext *context, id viewModel, id coordinator);

#ifdef __cplusplus
extern "C" {
#endif

/// Adds the rows of a feature. A lower `order` comes first.
void SPKDirectInboxMenuRegisterProvider(NSString *identifier, NSInteger order, SPKDirectInboxMenuProvider provider);

/// Changes Instagram's own menu, before the rows are added.
void SPKDirectInboxMenuRegisterTransformer(NSString *identifier, NSInteger order, SPKDirectInboxMenuTransformer transformer);

/// Changes the preview above the menu.
void SPKDirectInboxMenuSetPreviewSource(SPKDirectInboxMenuPreviewSource source);

/// Starts everything. Can be called several times.
void SPKDirectInboxMenuInstallHooksIfNeeded(void);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
