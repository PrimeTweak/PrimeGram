#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, SPKDeletedMessageKind) {
    SPKDeletedMessageKindUnknown = 0,
    SPKDeletedMessageKindText,
    SPKDeletedMessageKindPhoto,
    SPKDeletedMessageKindVideo,
    SPKDeletedMessageKindVoice,
    SPKDeletedMessageKindGif,
    SPKDeletedMessageKindSticker,
    SPKDeletedMessageKindShare,
    SPKDeletedMessageKindLink,
    SPKDeletedMessageKindAudioShare,
    SPKDeletedMessageKindReaction,
    SPKDeletedMessageKindOther,
};

FOUNDATION_EXPORT NSString *SPKDeletedMessageKindToString(SPKDeletedMessageKind kind);
FOUNDATION_EXPORT SPKDeletedMessageKind SPKDeletedMessageKindFromString(NSString *_Nullable s);
FOUNDATION_EXPORT NSString *SPKDeletedMessageKindLocalizedName(SPKDeletedMessageKind kind);
FOUNDATION_EXPORT NSString *SPKDeletedMessageKindSymbol(SPKDeletedMessageKind kind);
// Same, filled when asked. Some types have no filled icon.
FOUNDATION_EXPORT NSString *SPKDeletedMessageKindSymbolFilled(SPKDeletedMessageKind kind, BOOL filled);

// "Reel", "Post", "Story"… or "Shared post" when unknown.
FOUNDATION_EXPORT NSString *SPKDeletedMessageShareSubtypeName(NSString *_Nullable subtype);
// The icon of what was shared.
FOUNDATION_EXPORT NSString *SPKDeletedMessageShareSubtypeSymbol(NSString *_Nullable subtype);

@interface SPKDeletedMessage : NSObject

@property (nonatomic, copy) NSString *messageId;
@property (nonatomic, copy) NSString *threadId;
@property (nonatomic, copy, nullable) NSString *threadTitle;
// YES for a group.
@property (nonatomic, assign) BOOL isGroup;
// The picture of the group, nil when it has none.
@property (nonatomic, copy, nullable) NSString *threadPhotoURL;

@property (nonatomic, copy) NSString *senderPk;
@property (nonatomic, copy, nullable) NSString *senderUsername;
@property (nonatomic, copy, nullable) NSString *senderFullName;
@property (nonatomic, copy, nullable) NSString *senderProfilePicURL;

@property (nonatomic, strong) NSDate *sentAt;
@property (nonatomic, strong) NSDate *capturedAt;
@property (nonatomic, strong) NSDate *deletedAt;

@property (nonatomic, assign) SPKDeletedMessageKind kind;
@property (nonatomic, copy, nullable) NSString *text;
@property (nonatomic, copy, nullable) NSString *previewText;

@property (nonatomic, copy, nullable) NSString *mediaURL;
@property (nonatomic, copy, nullable) NSString *mediaPath; // inside the media folder
@property (nonatomic, copy, nullable) NSString *thumbnailURL;
@property (nonatomic, copy, nullable) NSString *thumbnailPath;
@property (nonatomic, copy, nullable) NSString *mediaMimeType;
@property (nonatomic, assign) NSInteger viewMode; // -1 when unknown
@property (nonatomic, copy, nullable) NSString *stagedMediaPath;
@property (nonatomic, copy, nullable) NSString *stagedThumbnailPath;
@property (nonatomic, strong, nullable) NSDate *mediaURLStaleAt;

@property (nonatomic, assign) double durationSeconds; // voice and video
@property (nonatomic, strong, nullable) NSArray<NSNumber *> *waveform;
@property (nonatomic, assign) CGFloat width;
@property (nonatomic, assign) CGFloat height;

// The message it answers, when known.
@property (nonatomic, copy, nullable) NSString *replyToMessageId;

// The removed emoji, and a line of the message it was on.
@property (nonatomic, copy, nullable) NSString *reactionEmoji;
@property (nonatomic, copy, nullable) NSString *reactionTargetPreview;

// What was shared, and who made it.
@property (nonatomic, copy, nullable) NSString *shareSubtype;
@property (nonatomic, copy, nullable) NSString *shareAuthor;

+ (instancetype)messageFromJSONDict:(NSDictionary *)dict;
- (NSDictionary *)toJSONDict;

@end

// A line of the first page: a person, or a whole group.
@interface SPKDeletedMessageGroup : NSObject
@property (nonatomic, copy) NSString *senderPk;
@property (nonatomic, copy, nullable) NSString *senderUsername;
@property (nonatomic, copy, nullable) NSString *senderFullName;
@property (nonatomic, copy, nullable) NSString *senderProfilePicURL;
@property (nonatomic, assign) BOOL isPinned;
@property (nonatomic, assign) BOOL isBlocked;
// A group has a name.
@property (nonatomic, assign) BOOL isGroup;
@property (nonatomic, copy, nullable) NSString *threadId;
@property (nonatomic, copy, nullable) NSString *threadTitle;
@property (nonatomic, copy, nullable) NSString *threadPhotoURL;
@property (nonatomic, strong) NSArray<SPKDeletedMessage *> *messages; // latest first
@property (nonatomic, readonly) NSUInteger count;
@property (nonatomic, readonly, nullable) NSDate *lastDeletedAt;
@property (nonatomic, readonly, nullable) SPKDeletedMessage *latest;
// The name of the group, or of the person.
@property (nonatomic, readonly, copy) NSString *displayName;
// Identifies this line. A group and a person can never have the same one.
@property (nonatomic, readonly, copy) NSString *flagKey;
@end

NS_ASSUME_NONNULL_END
