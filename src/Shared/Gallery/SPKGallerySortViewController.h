#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, SPKGallerySortMode) {
    SPKGallerySortModeDateAddedDesc = 0, // newest first
    SPKGallerySortModeDateAddedAsc,      // oldest first
    SPKGallerySortModeNameAsc,           // A→Z
    SPKGallerySortModeNameDesc,          // Z→A
    SPKGallerySortModeSizeDesc,          // largest first
    SPKGallerySortModeSizeAsc,           // smallest first
    SPKGallerySortModeTypeAsc,           // by type
    SPKGallerySortModeTypeDesc,          // by type
};

@class SPKGallerySortViewController;

@protocol SPKGallerySortViewControllerDelegate <NSObject>
- (void)sortController:(SPKGallerySortViewController *)controller didSelectSortMode:(SPKGallerySortMode)mode groupByMediaType:(BOOL)groupByMediaType;
@end

@interface SPKGallerySortViewController : UIViewController

@property (nonatomic, weak) id<SPKGallerySortViewControllerDelegate> delegate;
@property (nonatomic, assign) SPKGallerySortMode currentSortMode;
@property (nonatomic, assign) BOOL currentGroupByMediaType;

/// The height it needs, so its sheet has the right size from the start.
- (CGFloat)spkContentHeightForWidth:(CGFloat)width;

+ (NSArray<NSSortDescriptor *> *)sortDescriptorsForMode:(SPKGallerySortMode)mode groupByMediaType:(BOOL)groupByMediaType;
+ (NSString *)labelForMode:(SPKGallerySortMode)mode;

@end

NS_ASSUME_NONNULL_END
