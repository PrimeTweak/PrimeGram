#import "../SPKSettingsPicture.h"

NS_ASSUME_NONNULL_BEGIN

/// The settings the Feed picture shows, one property per row it draws.
@interface SPKFeedPictureRows : NSObject
@property (nonatomic, strong) SPKSetting *defaultFeed;
@property (nonatomic, strong) SPKSetting *storiesTray;
@property (nonatomic, strong) SPKSetting *grayWatched;
@property (nonatomic, strong) SPKSetting *posts;
@property (nonatomic, strong) SPKSetting *tapToPlay;
@property (nonatomic, strong) SPKSetting *holdFullScreen;
@property (nonatomic, strong) SPKSetting *likeCount;
@property (nonatomic, strong) SPKSetting *commentCount;
@property (nonatomic, strong) SPKSetting *repostButton;
@property (nonatomic, strong) SPKSetting *repostCount;
@property (nonatomic, strong) SPKSetting *shareCount;
@property (nonatomic, strong) SPKSetting *holdSend;
@property (nonatomic, strong) SPKSetting *actionButton;
@property (nonatomic, strong) SPKSetting *actionButtonSettings;
@property (nonatomic, strong) SPKSetting *ads;
@property (nonatomic, strong) SPKSetting *suggestedAccounts;
@end

/// The home feed: header, stories, a post with its buttons, an ad and a suggestion.
@interface SPKFeedPicture : SPKSettingsPictureView
- (instancetype)initWithRows:(SPKFeedPictureRows *)rows;
@end

NS_ASSUME_NONNULL_END
