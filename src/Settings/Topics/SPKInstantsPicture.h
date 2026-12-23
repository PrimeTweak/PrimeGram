#import "../SPKSettingsPicture.h"

NS_ASSUME_NONNULL_BEGIN

/// The settings the Instants picture shows.
@interface SPKInstantsPictureRows : NSObject
@property (nonatomic, strong) SPKSetting *inInbox;
@property (nonatomic, strong) SPKSetting *cameraButton;
@property (nonatomic, strong) SPKSetting *actionButton;
@end

/// The Instants card of the inbox, the viewer and the camera.
@interface SPKInstantsPicture : SPKSettingsPictureView
- (instancetype)initWithRows:(SPKInstantsPictureRows *)rows;
@end

NS_ASSUME_NONNULL_END
