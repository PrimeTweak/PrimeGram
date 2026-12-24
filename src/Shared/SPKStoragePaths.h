#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface SPKStoragePaths : NSObject

+ (NSString *)galleryDirectory;
+ (NSString *)deletedMessagesDirectory;
+ (NSString *)deletedMessagesPendingDirectory;
+ (NSString *)profileAnalyzerDirectory;
+ (NSString *)downloadsDirectory;
// The pictures of accounts, shared by every page. They can be deleted: they are downloaded
// again.
+ (NSString *)avatarCacheDirectory;

// The size of a folder, everything inside included. 0 when it does not exist.
+ (unsigned long long)sizeOfDirectory:(NSString *)path;
// The space used by each part of the tweak, with the "total".
+ (NSDictionary<NSString *, NSNumber *> *)storageBreakdown;

+ (NSString *)fontsDirectory;
@end

NS_ASSUME_NONNULL_END
