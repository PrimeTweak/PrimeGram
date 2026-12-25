#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// The filters of the Gallery: type, source, people and favorites. Nothing chosen means
/// everything.
@interface SPKGalleryFilter : NSObject

@property (nonatomic, strong, readonly) NSMutableSet<NSNumber *> *types;
@property (nonatomic, strong, readonly) NSMutableSet<NSNumber *> *sources;
@property (nonatomic, strong, readonly) NSMutableSet<NSString *> *usernames;
@property (nonatomic, assign) BOOL favoritesOnly;
@property (nonatomic, readonly) BOOL isActive;

/// The files kept by the filters in every folder, or nil without any filter.
- (nullable NSPredicate *)predicate;
/// The same, without the people.
- (nullable NSPredicate *)predicateForAnyone;

/// The sheet with the filters. `people` can be chosen, unless there is only one. `change` runs
/// after each choice.
- (void)presentFromController:(UIViewController *)controller people:(NSArray<NSString *> *)people change:(void (^)(void))change;

@end

/// The files of one folder. Without a path, the ones outside of any folder.
NSPredicate *SPKGalleryFolderPredicate(NSString *_Nullable folderPath);

NS_ASSUME_NONNULL_END
