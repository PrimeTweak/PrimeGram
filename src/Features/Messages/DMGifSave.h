#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// The Save row of a GIF or an animated sticker, in Instagram's own message menu.

FOUNDATION_EXPORT BOOL SPKDMGifSaveEnabled(void);

/// Remembers the message whose menu is about to open.
FOUNDATION_EXPORT void SPKDMGifSaveNoteMenuViewModel(id _Nullable viewModel);

/// The row for that message, or nothing. Instagram builds a menu several times, so a menu that
/// already has the row gets none.
FOUNDATION_EXPORT NSArray *SPKDMGifSaveElementsForMenu(NSArray *_Nullable elements);

NS_ASSUME_NONNULL_END
