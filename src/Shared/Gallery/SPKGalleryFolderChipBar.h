#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// The row of folders above the files. A tap opens a folder; a long press shows its menu.
@interface SPKGalleryFolderChipBar : UICollectionReusableView

/// Its height.
+ (CGFloat)preferredHeight;

/// The names, with how many files each one has. `menuProvider` gives the menu of a folder.
- (void)configureWithFolderNames:(NSArray<NSString *> *)names
                          counts:(NSArray<NSNumber *> *)counts
                        onSelect:(void (^)(NSInteger index))onSelect
                    menuProvider:(nullable UIMenu *_Nullable (^)(NSInteger index))menuProvider;

@end

NS_ASSUME_NONNULL_END
