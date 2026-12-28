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
@property (nonatomic, strong) SPKSetting *lastActive;
@property (nonatomic, strong) SPKSetting *accurateStatus;
@property (nonatomic, strong) SPKSetting *holdMessage;
@property (nonatomic, strong) SPKSetting *sendHD;
@property (nonatomic, strong) SPKSetting *attachments;
/// The action button of a photo opened from a chat, then of a disappearing one.
@property (nonatomic, strong) SPKSetting *chatMediaButton;
@property (nonatomic, strong) SPKSetting *disappearingButton;
@end

/// The inbox, an open chat, or the photos opened from it, one at a time.
@interface SPKMessagesPicture : SPKSettingsPictureView
- (instancetype)initWithRows:(SPKMessagesPictureRows *)rows;
@end

NS_ASSUME_NONNULL_END
