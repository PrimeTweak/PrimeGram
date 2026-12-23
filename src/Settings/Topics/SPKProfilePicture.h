#import "../SPKSettingsPicture.h"

NS_ASSUME_NONNULL_BEGIN

/// The settings the Profile picture shows.
/// `exactFollowers` and `squareGrid` stay in the list below: the picture only shows what they do.
@interface SPKProfilePictureRows : NSObject
@property (nonatomic, strong) SPKSetting *notesBubble;
@property (nonatomic, strong) SPKSetting *followsBadge;
@property (nonatomic, strong) SPKSetting *badgeIcon;
@property (nonatomic, strong) SPKSetting *badgeText;
@property (nonatomic, strong) SPKSetting *coloredBadge;
@property (nonatomic, strong) SPKSetting *threadsBadge;
@property (nonatomic, strong) SPKSetting *suggestedAccounts;
@property (nonatomic, strong) SPKSetting *actionButton;
@property (nonatomic, strong) SPKSetting *exactFollowers;
@property (nonatomic, strong) SPKSetting *squareGrid;
@end

/// A profile, from its name to its grid.
@interface SPKProfilePicture : SPKSettingsPictureView
- (instancetype)initWithRows:(SPKProfilePictureRows *)rows;
@end

NS_ASSUME_NONNULL_END
