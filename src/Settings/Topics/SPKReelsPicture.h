#import "../SPKSettingsPicture.h"

NS_ASSUME_NONNULL_BEGIN

/// The settings the Reels picture shows.
@interface SPKReelsPictureRows : NSObject
@property (nonatomic, strong) SPKSetting *header;
@property (nonatomic, strong) SPKSetting *likeCount;
@property (nonatomic, strong) SPKSetting *commentCount;
@property (nonatomic, strong) SPKSetting *repostButton;
@property (nonatomic, strong) SPKSetting *repostCount;
@property (nonatomic, strong) SPKSetting *repostDate;
@property (nonatomic, strong) SPKSetting *shareCount;
@property (nonatomic, strong) SPKSetting *holdSend;
@property (nonatomic, strong) SPKSetting *saveCount;
@property (nonatomic, strong) SPKSetting *visualSearch;
@property (nonatomic, strong) SPKSetting *shoppingButton;
@property (nonatomic, strong) SPKSetting *commentBar;
@property (nonatomic, strong) SPKSetting *actionButton;
@end

/// A reel with its header, its column of buttons and its comment bar.
@interface SPKReelsPicture : SPKSettingsPictureView
- (instancetype)initWithRows:(SPKReelsPictureRows *)rows;
@end

NS_ASSUME_NONNULL_END
