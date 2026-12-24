#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Which files the editor and the result use, for the chosen quality.
@interface SPKTrimSourcePlan : NSObject

/// The small file of the editor.
@property (nonatomic, copy) NSURL *editURL;

/// The file of the result.
@property (nonatomic, copy) NSURL *finalVideoURL;

/// Its separate sound, or nil.
@property (nonatomic, copy, nullable) NSURL *finalAudioURL;

/// YES when the result uses another file than the editor.
@property (nonatomic, assign) BOOL needsHighQualityFetch;

/// YES without a sound: "Audio only" is not offered.
@property (nonatomic, assign) BOOL sourceIsSilent;

@property (nonatomic, assign) NSInteger width;
@property (nonatomic, assign) NSInteger height;
@property (nonatomic, assign) double duration;

@end

NS_ASSUME_NONNULL_END
