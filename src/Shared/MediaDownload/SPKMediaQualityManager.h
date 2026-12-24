#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#import "../Downloads/SPKDownloadTypes.h"

@class SPKGallerySaveMetadata;
@class SPKTrimSourcePlan;

NS_ASSUME_NONNULL_BEGIN

@interface SPKMediaQualityManager : NSObject

/// How to get the video for the editor. `qualityOverride` forces a quality; nil uses the
/// setting. nil when it is not a video.
+ (nullable SPKTrimSourcePlan *)trimSourcePlanForMediaObject:(nullable id)mediaObject
                                                    photoURL:(nullable NSURL *)photoURL
                                                    videoURL:(nullable NSURL *)videoURL
                                             qualityOverride:(nullable NSString *)qualityOverride;

/// Asks for the quality. nil when closed.
+ (void)presentTrimQualityPickerForMediaObject:(nullable id)mediaObject
                                      photoURL:(nullable NSURL *)photoURL
                                      videoURL:(nullable NSURL *)videoURL
                                          from:(UIViewController *)presenter
                                    completion:(void (^)(SPKTrimSourcePlan *_Nullable plan))completion;

+ (BOOL)handleDownloadDestination:(SPKDownloadDestination)destination
                       identifier:(NSString *)identifier
                        presenter:(nullable UIViewController *)presenter
                       sourceView:(nullable UIView *)sourceView
                      mediaObject:(nullable id)mediaObject
                         photoURL:(nullable NSURL *)photoURL
                         videoURL:(nullable NSURL *)videoURL
                  galleryMetadata:
                      (nullable SPKGallerySaveMetadata *)galleryMetadata
                     showProgress:(BOOL)showProgress
                    sourceSurface:(NSInteger)sourceSurface;

/// Same, with a forced quality, so no question is asked. Used by auto-save. NO when nothing can
/// be downloaded.
+ (BOOL)handleDownloadDestination:(SPKDownloadDestination)destination
                       identifier:(NSString *)identifier
                        presenter:(nullable UIViewController *)presenter
                       sourceView:(nullable UIView *)sourceView
                      mediaObject:(nullable id)mediaObject
                         photoURL:(nullable NSURL *)photoURL
                         videoURL:(nullable NSURL *)videoURL
                  galleryMetadata:
                      (nullable SPKGallerySaveMetadata *)galleryMetadata
                     showProgress:(BOOL)showProgress
                    sourceSurface:(NSInteger)sourceSurface
                  qualityOverride:(nullable NSString *)qualityOverride;

+ (BOOL)handleCopyActionWithIdentifier:(NSString *)identifier
                             presenter:(nullable UIViewController *)presenter
                            sourceView:(nullable UIView *)sourceView
                           mediaObject:(nullable id)mediaObject
                              photoURL:(nullable NSURL *)photoURL
                              videoURL:(nullable NSURL *)videoURL
                       galleryMetadata:
                           (nullable SPKGallerySaveMetadata *)galleryMetadata
                          showProgress:(BOOL)showProgress
                         sourceSurface:(NSInteger)sourceSurface;

/// Whether it is a video, without downloading anything.
+ (BOOL)mediaObjectIsVideo:(nullable id)mediaObject;

+ (nullable NSURL *)resolvedURLForMediaObject:(nullable id)mediaObject
                                     photoURL:(nullable NSURL *)photoURL
                                     videoURL:(nullable NSURL *)videoURL
                              qualityOverride:(nullable NSString *)qualityOverride
                                  destination:(SPKDownloadDestination)destination;

/// The link of the best file for these settings. A video only gives ready-made files.
+ (nullable NSURL *)downloadLinkURLForMediaObject:(nullable id)mediaObject
                                         photoURL:(nullable NSURL *)photoURL
                                         videoURL:(nullable NSURL *)videoURL
                             photoQualityOverride:(nullable NSString *)photoQualityOverride;

/// Same, but asks when the setting says so. Nothing is called when closed.
+ (void)resolveDownloadLinkForMediaObject:(nullable id)mediaObject
                                 photoURL:(nullable NSURL *)photoURL
                                 videoURL:(nullable NSURL *)videoURL
                                presenter:(nullable UIViewController *)presenter
                               sourceView:(nullable UIView *)sourceView
                               completion:(void (^)(NSURL *_Nullable url))completion;

/// The photo opened by the editor. nil when closed.
+ (void)resolveEditPhotoURLForMediaObject:(nullable id)mediaObject
                                 photoURL:(nullable NSURL *)photoURL
                                presenter:(nullable UIViewController *)presenter
                               completion:(void (^)(NSURL *_Nullable url))completion;

+ (UIViewController *)encodingSettingsViewController;
+ (NSArray *)encodingSettingsSearchSections;

/// Downloads a picture and a sound, then joins them.
+ (void)
    runDashDownloadWithPrimaryURL:(NSURL *)primaryURL
                     secondaryURL:(nullable NSURL *)secondaryURL
                       optionKind:(NSInteger)optionKind
                         basename:(NSString *)basename
                         duration:(double)duration
                            width:(NSInteger)width
                           height:(NSInteger)height
                    sourceBitrate:(NSInteger)bandwidth
                         progress:(void (^)(float progress,
                                            NSString *_Nullable stageTitle,
                                            int64_t bytesWritten,
                                            int64_t totalBytesExpected))progress
                          failure:(void (^)(NSString *title,
                                            NSString *message))failure
                          success:(void (^)(NSURL *outputURL))success
                        cancelOut:
                            (void (^)(dispatch_block_t _Nullable cancelBlock))
                                cancelOut;

+ (BOOL)hasWebPhotoCandidatesFetchedForPK:(NSString *)pk;
+ (void)markWebPhotoCandidatesFetchedForPK:(NSString *)pk;
+ (nullable NSArray<NSDictionary *> *)webPhotoCandidatesForPK:(NSString *)pk;
+ (void)cacheWebCandidatesFromResponse:(NSDictionary *)response;

@end

NS_ASSUME_NONNULL_END
