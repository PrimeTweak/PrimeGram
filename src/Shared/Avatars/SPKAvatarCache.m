#import "SPKAvatarCache.h"
#import "../../Networking/SPKInstagramAPI.h"
#import "../SPKStoragePaths.h"

static NSTimeInterval const kSPKAvatarTTL = 24 * 60 * 60; // once a day
static CGFloat const kSPKAvatarPixelSize = 120.0;         // size of a saved picture
static NSString *const kSPKAvatarMigrationKey = @"spk_avatar_cache_migrated_v1";

// Asking Instagram for a new address is limited, so only a few at once. Downloads are not.
static NSUInteger const kSPKMaxConcurrentResolves = 3;
static NSTimeInterval const kSPKResolveSpacing = 0.35;

static UIImage *SPKAvatarSquareImage(UIImage *image);

@interface SPKAvatarCache ()
@property (nonatomic, strong) NSCache<NSString *, UIImage *> *memoryCache;
@property (nonatomic, strong) dispatch_queue_t ioQueue;
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, strong) NSMutableSet<NSString *> *inflight;
// The accounts whose picture could not be found, so they are not asked again.
@property (nonatomic, strong) NSMutableSet<NSString *> *resolveFailed;
// For the limit above.
@property (nonatomic, strong) NSMutableArray *pendingResolves;
@property (nonatomic, assign) NSUInteger activeResolveCount;
@property (nonatomic, assign) NSTimeInterval lastResolveFire;
@end

@implementation SPKAvatarCache

+ (instancetype)shared {
    static SPKAvatarCache *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [SPKAvatarCache new];
    });
    return instance;
}

- (instancetype)init {
    if ((self = [super init])) {
        _memoryCache = [NSCache new];
        // Large enough for a long list.
        _memoryCache.countLimit = 512;
        _ioQueue = dispatch_queue_create("com.sparkle.avatars", DISPATCH_QUEUE_SERIAL);
        _inflight = [NSMutableSet set];
        _resolveFailed = [NSMutableSet set];
        _pendingResolves = [NSMutableArray array];
        NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration defaultSessionConfiguration];
        cfg.timeoutIntervalForRequest = 20;
        cfg.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
        _session = [NSURLSession sessionWithConfiguration:cfg];
        [self migrateLegacyDirectoriesIfNeeded];
    }
    return self;
}

#pragma mark - Older folders

// Pictures saved in two older folders are moved here once.
- (void)migrateLegacyDirectoriesIfNeeded {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if ([defaults boolForKey:kSPKAvatarMigrationKey])
        return;
    dispatch_async(self.ioQueue, ^{
        NSFileManager *fm = [NSFileManager defaultManager];
        NSString *dest = SPKAvatarDir();
        NSArray<NSString *> *legacyDirs = @[
            [[SPKStoragePaths profileAnalyzerDirectory] stringByAppendingPathComponent:@"avatars"],
            [[SPKStoragePaths deletedMessagesDirectory] stringByAppendingPathComponent:@"avatars"],
        ];
        for (NSString *legacy in legacyDirs) {
            for (NSString *name in [fm contentsOfDirectoryAtPath:legacy error:nil] ?: @[]) {
                NSString *src = [legacy stringByAppendingPathComponent:name];
                NSString *dst = [dest stringByAppendingPathComponent:name];
                if (![fm fileExistsAtPath:dst])
                    [fm moveItemAtPath:src toPath:dst error:nil];
            }
            [fm removeItemAtPath:legacy error:nil];
        }
        [defaults setBool:YES forKey:kSPKAvatarMigrationKey];
    });
}

#pragma mark - Paths

static NSString *SPKAvatarDir(void) {
    return [SPKStoragePaths avatarCacheDirectory];
}

static NSString *SPKAvatarPathForPK(NSString *pk) {
    NSString *safe = [pk stringByReplacingOccurrencesOfString:@"/" withString:@"_"];
    if (!safe.length)
        safe = @"anon";
    return [SPKAvatarDir() stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.jpg", safe]];
}

#pragma mark - Public

- (UIImage *)cachedImageForPK:(NSString *)pk {
    if (!pk.length)
        return nil;
    return [self.memoryCache objectForKey:pk];
}

- (void)avatarForPK:(NSString *)pk
          urlString:(NSString *)urlString
         completion:(void (^)(UIImage *_Nullable))completion {
    [self avatarForPK:pk urlString:urlString forceRefresh:NO completion:completion];
}

- (void)avatarForPK:(NSString *)pk
          urlString:(NSString *)urlString
       forceRefresh:(BOOL)forceRefresh
         completion:(void (^)(UIImage *_Nullable))completion {
    if (!pk.length) {
        if (completion)
            completion(nil);
        return;
    }

    if (!forceRefresh) {
        UIImage *warm = [self.memoryCache objectForKey:pk];
        if (warm) {
            if (completion)
                completion(warm);
            return;
        }
    }

    dispatch_async(self.ioQueue, ^{
        NSString *path = SPKAvatarPathForPK(pk);
        NSFileManager *fm = [NSFileManager defaultManager];
        UIImage *diskImage = nil;
        BOOL stale = YES;

        if (!forceRefresh && [fm fileExistsAtPath:path]) {
            diskImage = [UIImage imageWithContentsOfFile:path];
            NSDictionary *attrs = [fm attributesOfItemAtPath:path error:nil];
            NSDate *modified = attrs[NSFileModificationDate];
            if (modified)
                stale = (-[modified timeIntervalSinceNow] > kSPKAvatarTTL);
        }

        if (diskImage) {
            [self.memoryCache setObject:diskImage forKey:pk];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion)
                    completion(diskImage);
            });
        }

        // A new address can be asked for.
        BOOL canResolve = [self canResolvePK:pk];
        BOOL needsFetch = (forceRefresh || !diskImage || stale) && (urlString.length > 0 || canResolve);
        if (!needsFetch) {
            if (!diskImage) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (completion)
                        completion(nil);
                });
            }
            return;
        }

        @synchronized(self.inflight) {
            if ([self.inflight containsObject:pk])
                return; // already downloading
            [self.inflight addObject:pk];
        }

        // The saved picture is enough, unless a new one was asked for.
        BOOL deliver = forceRefresh || (diskImage == nil);
        __weak typeof(self) weakSelf = self;
        [self networkFetchForPK:pk
                      urlString:urlString
                   allowResolve:canResolve
                     completion:^(UIImage *image) {
                         __strong typeof(weakSelf) strongSelf = weakSelf;
                         if (!strongSelf)
                             return;
                         @synchronized(strongSelf.inflight) {
                             [strongSelf.inflight removeObject:pk];
                         }
                         if (deliver && image) {
                             dispatch_async(dispatch_get_main_queue(), ^{
                                 if (completion)
                                     completion(image);
                             });
                         }
                     }];
    });
}

// Only for a person, not for a group.
- (BOOL)canResolvePK:(NSString *)pk {
    if (pk.length == 0)
        return NO;
    for (NSUInteger i = 0; i < pk.length; i++) {
        unichar c = [pk characterAtIndex:i];
        if (c < '0' || c > '9')
            return NO;
    }
    return YES;
}

// Downloads the picture. If its address has expired, asks for a new one and tries again once.
- (void)networkFetchForPK:(NSString *)pk
                urlString:(NSString *)urlString
             allowResolve:(BOOL)allowResolve
               completion:(void (^)(UIImage *_Nullable))done {
    NSURL *url = urlString.length > 0 ? [NSURL URLWithString:urlString] : nil;
    if (!url) {
        if (allowResolve)
            [self resolveThenFetchForPK:pk completion:done];
        else if (done)
            done(nil);
        return;
    }

    __weak typeof(self) weakSelf = self;
    [[self.session dataTaskWithURL:url
                 completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
                     __strong typeof(weakSelf) strongSelf = weakSelf;
                     if (!strongSelf) {
                         if (done)
                             done(nil);
                         return;
                     }

                     UIImage *square = nil;
                     NSInteger status = [resp isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)resp).statusCode : 200;
                     if (!err && data.length && status < 400) {
                         UIImage *raw = [UIImage imageWithData:data];
                         square = SPKAvatarSquareImage(raw);
                     }

                     if (square) {
                         [strongSelf.memoryCache setObject:square forKey:pk];
                         dispatch_async(strongSelf.ioQueue, ^{
                             NSData *jpeg = UIImageJPEGRepresentation(square, 0.9);
                             if (jpeg.length)
                                 [jpeg writeToFile:SPKAvatarPathForPK(pk) atomically:YES];
                         });
                         if (done)
                             done(square);
                     } else if (allowResolve) {
                         // The address has expired: a new one, once.
                         [strongSelf resolveThenFetchForPK:pk completion:done];
                     } else if (done) {
                         done(nil);
                     }
                 }] resume];
}

- (void)resolveThenFetchForPK:(NSString *)pk completion:(void (^)(UIImage *_Nullable))done {
    @synchronized(self.resolveFailed) {
        if ([self.resolveFailed containsObject:pk]) {
            if (done)
                done(nil);
            return;
        }
    }
    // One after the other, since Instagram limits them.
    void (^storedDone)(UIImage *) = done ?: ^(UIImage *img) {
    };
    dispatch_async(self.ioQueue, ^{
        [self.pendingResolves addObject:@[ pk, [storedDone copy] ]];
        [self drainResolveQueue];
    });
}

// Only on this queue.
- (void)drainResolveQueue {
    while (self.activeResolveCount < kSPKMaxConcurrentResolves && self.pendingResolves.count > 0) {
        NSArray *pair = self.pendingResolves.firstObject;
        [self.pendingResolves removeObjectAtIndex:0];
        NSString *pk = pair[0];
        void (^done)(UIImage *) = pair[1];

        self.activeResolveCount += 1;
        NSTimeInterval now = [NSDate date].timeIntervalSinceReferenceDate;
        NSTimeInterval fireAt = MAX(now, self.lastResolveFire + kSPKResolveSpacing);
        self.lastResolveFire = fireAt;
        NSTimeInterval delay = fireAt - now;

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)),
                       dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
                           [self performResolveForPK:pk completion:done];
                       });
    }
}

- (void)performResolveForPK:(NSString *)pk completion:(void (^)(UIImage *_Nullable))done {
    __weak typeof(self) weakSelf = self;
    [SPKInstagramAPI resolveProfilePicURLForPK:pk
                                    completion:^(NSString *fresh, NSError *error) {
                                        __strong typeof(weakSelf) strongSelf = weakSelf;
                                        if (!strongSelf) {
                                            if (done)
                                                done(nil);
                                            return;
                                        }
                                        void (^finish)(UIImage *) = ^(UIImage *image) {
                                            dispatch_async(strongSelf.ioQueue, ^{
                                                if (strongSelf.activeResolveCount > 0)
                                                    strongSelf.activeResolveCount -= 1;
                                                [strongSelf drainResolveQueue];
                                            });
                                            if (done)
                                                done(image);
                                        };
                                        if (fresh.length == 0) {
                                            @synchronized(strongSelf.resolveFailed) {
                                                [strongSelf.resolveFailed addObject:pk];
                                            }
                                            finish(nil);
                                            return;
                                        }
                                        [strongSelf networkFetchForPK:pk urlString:fresh allowResolve:NO completion:finish];
                                    }];
}

- (void)invalidatePK:(NSString *)pk {
    if (!pk.length)
        return;
    [self.memoryCache removeObjectForKey:pk];
    @synchronized(self.resolveFailed) {
        [self.resolveFailed removeObject:pk];
    }
    dispatch_async(self.ioQueue, ^{
        [[NSFileManager defaultManager] removeItemAtPath:SPKAvatarPathForPK(pk) error:nil];
    });
}

- (void)purge {
    [self.memoryCache removeAllObjects];
    @synchronized(self.resolveFailed) {
        [self.resolveFailed removeAllObjects];
    }
    dispatch_async(self.ioQueue, ^{
        [[NSFileManager defaultManager] removeItemAtPath:SPKAvatarDir() error:nil];
    });
}

#pragma mark - Helpers

// A small square.
static UIImage *SPKAvatarSquareImage(UIImage *image) {
    if (!image)
        return nil;
    CGFloat side = MIN(image.size.width, image.size.height);
    if (side <= 0)
        return nil;
    CGRect crop = CGRectMake((image.size.width - side) / 2.0,
                             (image.size.height - side) / 2.0,
                             side, side);

    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat defaultFormat];
    format.scale = 1.0;
    format.opaque = YES;
    CGSize target = CGSizeMake(kSPKAvatarPixelSize, kSPKAvatarPixelSize);
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:target format:format];
    return [renderer imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) {
        CGImageRef cg = CGImageCreateWithImageInRect(image.CGImage, crop);
        if (cg) {
            UIImage *cropped = [UIImage imageWithCGImage:cg scale:image.scale orientation:image.imageOrientation];
            CGImageRelease(cg);
            [cropped drawInRect:CGRectMake(0, 0, target.width, target.height)];
        } else {
            [image drawInRect:CGRectMake(0, 0, target.width, target.height)];
        }
    }];
}

@end
