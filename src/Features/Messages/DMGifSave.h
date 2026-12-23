#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// The Save row of a GIF or an animated sticker, in Instagram's own message menu.

FOUNDATION_EXPORT BOOL SPKDMGifSaveEnabled(void);

/// Records the message Instagram is about to build a menu for.
FOUNDATION_EXPORT void SPKDMGifSaveNoteMenuViewModel(id _Nullable viewModel);

/// The row for the recorded message, or an empty array. Instagram builds a menu
/// several times from its own output: a menu that already has PrimeGram rows gets none.
FOUNDATION_EXPORT NSArray *SPKDMGifSaveElementsForMenu(NSArray *_Nullable elements);

NS_ASSUME_NONNULL_END
