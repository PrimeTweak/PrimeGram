#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// The name and the channel of a GIF.
@interface SPKGiphyMetadata : NSObject

/// Without the words that Giphy adds. Never empty.
@property (nonatomic, copy, readonly) NSString *title;
/// The channel, when Giphy gives it.
@property (nonatomic, copy, readonly, nullable) NSString *author;

/// When the name is already known. nil for an empty one.
+ (nullable instancetype)metadataWithTitle:(NSString *)title author:(nullable NSString *)author;

@end

/// Asks giphy.com for the name of a GIF. Only when the person asks for it, since Giphy then
/// knows which GIF it is.
@interface SPKGiphyMetadataResolver : NSObject

/// The answer if it is already known, else nil.
+ (nullable SPKGiphyMetadata *)cachedMetadataForGifMediaId:(NSString *)gifMediaId;

/// Asks once, even if several places want the same one. Answers on the main thread, nil on
/// failure.
+ (void)resolveMetadataForGifMediaId:(NSString *)gifMediaId
                          completion:(void (^)(SPKGiphyMetadata *_Nullable metadata))completion;

@end

NS_ASSUME_NONNULL_END
