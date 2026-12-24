#import <Foundation/Foundation.h>

#import "SPKTrimCrop.h"
#import "SPKTrimTypes.h"

NS_ASSUME_NONNULL_BEGIN

/// What was chosen in the editor. The file is made later.
@interface SPKTrimResult : NSObject

@property (nonatomic, assign) SPKTrimResultMode mode;

/// The original.
@property (nonatomic, copy) NSURL *sourceURL;

/// The part, in seconds. For an image, its time and 0.
@property (nonatomic, assign) NSTimeInterval startSeconds;
@property (nonatomic, assign) NSTimeInterval durationSeconds;

/// The files of the chosen quality, used instead of the original. A separate sound is joined.
@property (nonatomic, copy, nullable) NSURL *renderVideoURL;
@property (nonatomic, copy, nullable) NSURL *renderAudioURL;
@property (nonatomic, assign) NSInteger width;
@property (nonatomic, assign) NSInteger height;

/// The crop, or nil.
@property (nonatomic, copy, nullable) SPKTrimCrop *crop;

/// The final file, once made.
@property (nonatomic, copy, nullable) NSURL *outputURL;

/// The name of the file, or a random one.
@property (nonatomic, copy, nullable) NSString *preferredBasename;

/// Where to save, nil when it was not asked.
@property (nonatomic, copy, nullable) NSString *destinationTag;

+ (instancetype)requestWithMode:(SPKTrimResultMode)mode
                      sourceURL:(NSURL *)sourceURL
                   startSeconds:(NSTimeInterval)startSeconds
                durationSeconds:(NSTimeInterval)durationSeconds;

@end

NS_ASSUME_NONNULL_END
