#import "../SPKSettingsPicture.h"

NS_ASSUME_NONNULL_BEGIN

/// The settings the Comments picture shows.
@interface SPKCommentsPictureRows : NSObject
@property (nonatomic, strong) SPKSetting *sortButton;
@property (nonatomic, strong) SPKSetting *commentOrder;
@property (nonatomic, strong) SPKSetting *shopping;
@property (nonatomic, strong) SPKSetting *emojiBar;
@property (nonatomic, strong) SPKSetting *giftsButton;
@end

/// The comments sheet, from its sort button to the composer.
@interface SPKCommentsPicture : SPKSettingsPictureView
- (instancetype)initWithRows:(SPKCommentsPictureRows *)rows;
@end

NS_ASSUME_NONNULL_END
