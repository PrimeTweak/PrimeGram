#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// The size of the tiles, shared by the Gallery, its picker and its settings.

// The names of the settings.
FOUNDATION_EXPORT NSString *const kSPKGalleryGridColumnsKey;                    // how many columns
FOUNDATION_EXPORT NSString *const kSPKGalleryGridPinchDisabledKey;              // YES turns off the zoom with two fingers
FOUNDATION_EXPORT NSString *const kSPKGalleryGridShowSourceUsernameDisabledKey; // YES hides the source and the username
FOUNDATION_EXPORT NSString *const kSPKGalleryFolderBarPinDisabledKey;           // YES lets the folders scroll away
// YES also shows the files of the inner folders. It depends on the account.
FOUNDATION_EXPORT NSString *const kSPKGalleryFlatBrowsingKey;
FOUNDATION_EXPORT NSString *const kSPKGalleryGridControlsChangedNotification;
// Sent when the files shown change, so an open Gallery follows.
FOUNDATION_EXPORT NSString *const kSPKGalleryBrowsingScopeChangedNotification;

/// Whether the folders stay at the top.
FOUNDATION_EXPORT BOOL SPKGalleryFolderBarPinned(void);

// The sizes offered.
FOUNDATION_EXPORT NSInteger const kSPKGalleryGridColumnsDefault;
FOUNDATION_EXPORT NSInteger const kSPKGalleryGridColumnsMin;
FOUNDATION_EXPORT NSInteger const kSPKGalleryGridColumnsMax;

/// The chosen number of columns, or the usual one.
FOUNDATION_EXPORT NSInteger SPKGalleryGridColumns(void);
/// Saves it.
FOUNDATION_EXPORT void SPKGalleryGridSetColumns(NSInteger columns);
/// The next size, larger or smaller.
FOUNDATION_EXPORT NSInteger SPKGalleryGridColumnsAdjacent(NSInteger columns, BOOL largerCells);

NS_ASSUME_NONNULL_END
