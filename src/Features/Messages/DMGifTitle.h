#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Shows the name of a GIF in the menu of a message. The name comes from the message, or from
/// giphy.com when it is missing.

/// YES when the option is on.
FOUNDATION_EXPORT BOOL SPKDMGifTitleEnabled(void);

/// Remembers the message whose menu is about to open.
FOUNDATION_EXPORT void SPKDMGifTitleNoteMenuViewModel(id _Nullable viewModel);

/// The rows for that message, or nothing. Instagram builds a menu several times, so the rows
/// are added once.
FOUNDATION_EXPORT NSArray *SPKDMGifTitleElementsForMenu(NSArray *_Nullable elements);

/// Remembers the menu on screen, to write the name when it arrives.
FOUNDATION_EXPORT void SPKDMGifTitleRegisterMenuView(id _Nullable menuView);

NS_ASSUME_NONNULL_END
