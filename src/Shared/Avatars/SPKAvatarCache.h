#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Keeps the pictures of accounts, in memory and on disk. Each one is downloaded once a day at
// most; an older one shows meanwhile. Every answer comes on the main thread.
@interface SPKAvatarCache : NSObject

+ (instancetype)shared;

// The picture if it is in memory, else nil.
- (nullable UIImage *)cachedImageForPK:(NSString *)pk;

// Finds a picture: memory, disk, then internet. `urlString` is its last known address.
- (void)avatarForPK:(NSString *)pk
          urlString:(nullable NSString *)urlString
         completion:(nullable void (^)(UIImage *_Nullable image))completion;

// Same, but `forceRefresh` always downloads it again.
- (void)avatarForPK:(NSString *)pk
          urlString:(nullable NSString *)urlString
       forceRefresh:(BOOL)forceRefresh
         completion:(nullable void (^)(UIImage *_Nullable image))completion;

// Forgets one picture, so it is downloaded again.
- (void)invalidatePK:(NSString *)pk;

// Forgets all of them.
- (void)purge;

@end

NS_ASSUME_NONNULL_END
