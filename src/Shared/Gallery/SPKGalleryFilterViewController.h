#import "SPKGalleryFile.h"
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@class SPKGalleryFilterViewController;

@protocol SPKGalleryFilterViewControllerDelegate <NSObject>
- (void)filterController:(SPKGalleryFilterViewController *)controller
           didApplyTypes:(NSSet<NSNumber *> *)types
                 sources:(NSSet<NSNumber *> *)sources
           favoritesOnly:(BOOL)favoritesOnly
               usernames:(NSSet<NSString *> *)usernames;

- (void)filterControllerDidClear:(SPKGalleryFilterViewController *)controller;
@end

/// The filters of the Gallery: type, source, favorites. Nothing chosen means everything.
@interface SPKGalleryFilterViewController : UIViewController

@property (nonatomic, weak) id<SPKGalleryFilterViewControllerDelegate> delegate;

@property (nonatomic, strong) NSMutableSet<NSNumber *> *filterTypes;
@property (nonatomic, strong) NSMutableSet<NSNumber *> *filterSources;
@property (nonatomic, assign) BOOL filterFavoritesOnly;
@property (nonatomic, strong) NSMutableSet<NSString *> *filterUsernames;
@property (nonatomic, copy) NSArray<NSString *> *availableUsernames;

/// The height it needs, so its sheet has the right size from the start.
- (CGFloat)spkContentHeightForWidth:(CGFloat)width;

/// The filters as a search, nil without any.
+ (nullable NSPredicate *)predicateForTypes:(NSSet<NSNumber *> *)types
                                    sources:(NSSet<NSNumber *> *)sources
                              favoritesOnly:(BOOL)favoritesOnly
                                  usernames:(NSSet<NSString *> *)usernames
                                 folderPath:(nullable NSString *)folderPath;

/// With `scopeToFolder` off, searches every folder.
+ (nullable NSPredicate *)predicateForTypes:(NSSet<NSNumber *> *)types
                                    sources:(NSSet<NSNumber *> *)sources
                              favoritesOnly:(BOOL)favoritesOnly
                                  usernames:(NSSet<NSString *> *)usernames
                                 folderPath:(nullable NSString *)folderPath
                              scopeToFolder:(BOOL)scopeToFolder;

@end

NS_ASSUME_NONNULL_END
