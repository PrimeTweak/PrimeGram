#import "../SPKSettingsPicture.h"

NS_ASSUME_NONNULL_BEGIN

/// The settings the Explore picture shows.
@interface SPKExplorePictureRows : NSObject
@property (nonatomic, strong) SPKSetting *metaAI;
@property (nonatomic, strong) SPKSetting *recentSearches;
@property (nonatomic, strong) SPKSetting *trendingSearches;
@property (nonatomic, strong) SPKSetting *postsGrid;
@property (nonatomic, strong) SPKSetting *squareGrid;
@end

/// Search with its suggestions, over the grid of posts.
@interface SPKExplorePicture : SPKSettingsPictureView
- (instancetype)initWithRows:(SPKExplorePictureRows *)rows;
@end

NS_ASSUME_NONNULL_END
