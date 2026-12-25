#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, SPKGallerySortMode) {
    SPKGallerySortModeDateAddedDesc = 0, // newest first
    SPKGallerySortModeDateAddedAsc,      // oldest first
    SPKGallerySortModeNameAsc,           // A→Z
    SPKGallerySortModeNameDesc,          // Z→A
    SPKGallerySortModeSizeDesc,          // largest first
    SPKGallerySortModeSizeAsc,           // smallest first
    SPKGallerySortModeTypeAsc,           // from older versions, now "Group by type"
    SPKGallerySortModeTypeDesc,          // the same
};

NSArray<NSSortDescriptor *> *SPKGallerySortDescriptors(SPKGallerySortMode mode, BOOL groupsByType);

/// The sheet with the orders. `change` gets each new choice.
void SPKGalleryPresentSort(UIViewController *controller, SPKGallerySortMode mode, BOOL groupsByType, void (^change)(SPKGallerySortMode mode, BOOL groupsByType));

NS_ASSUME_NONNULL_END
