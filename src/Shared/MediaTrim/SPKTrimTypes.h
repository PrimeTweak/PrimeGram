#import <CoreMedia/CoreMedia.h>
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// What is edited.
typedef NS_ENUM(NSInteger, SPKTrimMediaKind) {
    SPKTrimMediaKindVideo = 0,
    SPKTrimMediaKindAudio = 1,
};

/// What is made. An image is a real photo, much smaller than a video.
typedef NS_ENUM(NSInteger, SPKTrimResultMode) {
    SPKTrimResultModeTrimmedVideo = 0,
    SPKTrimResultModeFrameOnly = 1,
    SPKTrimResultModeTrimmedAudio = 2,
};

NS_ASSUME_NONNULL_END
