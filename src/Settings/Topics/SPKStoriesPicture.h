#import "../SPKSettingsPicture.h"

NS_ASSUME_NONNULL_BEGIN

/// The settings the Stories picture shows.
@interface SPKStoriesPictureRows : NSObject
@property (nonatomic, strong) SPKSetting *exactTime;
@property (nonatomic, strong) SPKSetting *muteButton;
@property (nonatomic, strong) SPKSetting *playbackControls;
@property (nonatomic, strong) SPKSetting *keepSpeed;
@property (nonatomic, strong) SPKSetting *mentionsButton;
@property (nonatomic, strong) SPKSetting *mentionCount;
@property (nonatomic, strong) SPKSetting *pollVotes;
@property (nonatomic, strong) SPKSetting *actionButton;
@end

/// A story on screen: its age, its poll, the buttons PrimeGram adds and the bar Instagram ends it with.
@interface SPKStoriesPicture : SPKSettingsPictureView
- (instancetype)initWithRows:(SPKStoriesPictureRows *)rows;
@end

NS_ASSUME_NONNULL_END
