#import <CoreData/CoreData.h>
#import <UIKit/UIKit.h>

#import "SPKGallerySaveMetadata.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(int16_t, SPKGalleryMediaType) {
    SPKGalleryMediaTypeImage = 0,
    SPKGalleryMediaTypeVideo = 1,
    SPKGalleryMediaTypeAudio = 2
};

FOUNDATION_EXPORT NSString *SPKFileNameForMedia(NSURL *originalURL, SPKGalleryMediaType mediaType, SPKGallerySaveMetadata *_Nullable metadata);

/// Reads the dates, the name and the source from the name of a file saved by the tweak, when
/// they are missing.
FOUNDATION_EXPORT void SPKGalleryApplyImportHeuristicsFromFilename(NSString *fileName, SPKGallerySaveMetadata *metadata);

typedef NS_ENUM(int16_t, SPKGallerySource) {
    SPKGallerySourceOther = 0,
    SPKGallerySourceFeed = 1,
    SPKGallerySourceStories = 2,
    SPKGallerySourceReels = 3,
    SPKGallerySourceProfile = 4,
    SPKGallerySourceDMs = 5,
    SPKGallerySourceThumbnail = 6,
    SPKGallerySourceInstants = 7,
    SPKGallerySourceAudioPage = 8,
    SPKGallerySourceComments = 9
};

@interface SPKGalleryFile : NSManagedObject

@property (nonatomic, strong) NSString *identifier;
@property (nonatomic, strong) NSString *relativePath;
@property (nonatomic) int16_t mediaType;
@property (nonatomic) int16_t source;
@property (nonatomic, strong) NSDate *dateAdded;
@property (nonatomic) int64_t fileSize;
@property (nonatomic) BOOL isFavorite;
/// YES when saved automatically.
@property (nonatomic) BOOL isAutoSave;
@property (nonatomic, copy, nullable) NSString *folderPath;
@property (nonatomic, copy, nullable) NSString *customName;
@property (nonatomic, copy, nullable) NSString *sourceUsername;
@property (nonatomic, copy, nullable) NSString *sourceUserPK;
@property (nonatomic, copy, nullable) NSString *sourceProfileURLString;
@property (nonatomic, copy, nullable) NSString *sourceMediaPK;
@property (nonatomic, copy, nullable) NSString *sourceMediaCode;
@property (nonatomic, copy, nullable) NSString *sourceMediaURLString;
@property (nonatomic) int32_t pixelWidth;
@property (nonatomic) int32_t pixelHeight;
@property (nonatomic) double durationSeconds;
/// The account of the file, empty when unknown.
@property (nonatomic, copy, nullable) NSString *ownerAccountPK;
@property (nonatomic, copy, nullable) NSString *ownerUsername;

/// From the extension; a photo when unknown.
+ (SPKGalleryMediaType)inferMediaTypeFromFileURL:(NSURL *)fileURL;

/// `metadata` comes first; the size and duration are read from the file if missing.
+ (nullable SPKGalleryFile *)saveFileToGallery:(NSURL *)fileURL
                                        source:(SPKGallerySource)source
                                     mediaType:(SPKGalleryMediaType)mediaType
                                    folderPath:(nullable NSString *)folderPath
                                      metadata:(nullable SPKGallerySaveMetadata *)metadata
                                         error:(NSError **)error;

- (BOOL)removeWithError:(NSError *_Nullable *_Nullable)error;

/// Replaces the photo or video and keeps the rest: name, folder, date, favorite. The old one is
/// deleted only after the copy.
- (BOOL)replaceMediaWithFileURL:(NSURL *)newURL
                      mediaType:(SPKGalleryMediaType)mediaType
                          error:(NSError *_Nullable *_Nullable)error;

/// Where it comes from, for a copy made with an editor. Without size or duration, since the
/// copy has its own.
- (SPKGallerySaveMetadata *)saveMetadata;

/// Dates it now, so a copy shows first.
- (void)markAddedNow;

/// How many files have no account.
+ (NSUInteger)unassignedFileCount;
/// Gives the files without account to this one. Returns how many.
+ (NSUInteger)claimUnassignedFilesForAccountPK:(NSString *)pk username:(nullable NSString *)username;

- (NSString *)filePath;
- (NSURL *)fileURL;
- (BOOL)fileExists;
- (NSString *)thumbnailPath;
- (BOOL)thumbnailExists;

/// The chosen name, else the one of the file.
- (NSString *)displayName;

/// "Reel" or "Feed".
- (NSString *)shortSourceLabel;

/// The username, else the name of the file.
- (NSString *)listPrimaryTitle;

/// "0:15 • 2 MB • 1080 × 1920"
- (NSString *)listTechnicalLine;

/// "Apr 17 at 2:04 AM"
- (NSString *)listDownloadDateString;
- (nullable NSURL *)preferredProfileURL;
- (nullable NSURL *)preferredOriginalMediaURL;
/// The link to share, always on instagram.com.
- (nullable NSURL *)originalWebURL;
- (BOOL)hasOpenableProfile;
- (BOOL)hasOpenableOriginalMedia;

/// The full number of the post, needed to open it. nil when a part is missing.
- (nullable NSString *)fullInstagramMediaID;

/// "Open Story", "Open Reel" or "Open Post".
- (NSString *)openOriginalActionTitle;

+ (NSString *)shortLabelForSource:(SPKGallerySource)source;

+ (void)generateThumbnailForFile:(SPKGalleryFile *)file
                      completion:(void (^_Nullable)(BOOL success))completion;

/// A preview of a file that is not in the Gallery yet. nil when it fails.
+ (void)generateThumbnailForURL:(NSURL *)url
                      mediaType:(SPKGalleryMediaType)mediaType
                           size:(CGSize)size
                     completion:(void (^)(UIImage *_Nullable thumbnail))completion;

/// The preview if it is in memory, else nil. Fast enough for a list.
+ (nullable UIImage *)cachedThumbnailForFile:(SPKGalleryFile *)file;

/// Loads the preview without slowing the list down, creating it if needed.
+ (void)loadThumbnailAsyncForFile:(SPKGalleryFile *)file
                       completion:(void (^)(UIImage *_Nullable thumbnail))completion;

/// The three bars of a sound, in one color.
+ (UIImage *)audioGlyphImageWithBarColor:(UIColor *)barColor;

/// The preview of a sound.
+ (UIImage *)audioPlaceholderThumbnail;

/// Every source, in the order they are listed.
+ (NSArray<NSNumber *> *)allSources;
/// The name of a source.
+ (NSString *)labelForSource:(SPKGallerySource)source;

/// The icon of a source.
+ (NSString *)symbolNameForSource:(SPKGallerySource)source;

@end

NS_ASSUME_NONNULL_END
