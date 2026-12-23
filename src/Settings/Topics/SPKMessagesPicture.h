#import "../SPKSettingsPicture.h"

NS_ASSUME_NONNULL_BEGIN

/// The settings the Messages picture shows.
@interface SPKMessagesPictureRows : NSObject
@property (nonatomic, strong) SPKSetting *notesTray;
@property (nonatomic, strong) SPKSetting *noteText;
@property (nonatomic, strong) SPKSetting *downloadNotesAudio;
@property (nonatomic, strong) SPKSetting *friendsMap;
@property (nonatomic, strong) SPKSetting *mutedIcon;
@property (nonatomic, strong) SPKSetting *suggestedChats;
@property (nonatomic, strong) SPKSetting *flagButton;
@property (nonatomic, strong) SPKSetting *audioCall;
@property (nonatomic, strong) SPKSetting *videoCall;
@property (nonatomic, strong) SPKSetting *keepUnsent;
@property (nonatomic, strong) SPKSetting *logDeleted;
@property (nonatomic, strong) SPKSetting *logReactions;
@property (nonatomic, strong) SPKSetting *skipExcluded;
@property (nonatomic, strong) SPKSetting *backgroundNotification;
@property (nonatomic, strong) SPKSetting *reelsBlend;
@end

/// The inbox and an open chat, one at a time.
@interface SPKMessagesPicture : SPKSettingsPictureView
- (instancetype)initWithRows:(SPKMessagesPictureRows *)rows;
@end

NS_ASSUME_NONNULL_END
