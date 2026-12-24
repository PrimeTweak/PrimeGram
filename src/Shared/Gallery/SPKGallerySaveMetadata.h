#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Where a saved file comes from.
@interface SPKGallerySaveMetadata : NSObject <NSCopying>

@property (nonatomic, copy, nullable) NSString *sourceUsername;
@property (nonatomic, copy, nullable) NSString *sourceUserPK;
@property (nonatomic, copy, nullable) NSString *sourceProfileURLString;
@property (nonatomic, copy, nullable) NSString *sourceMediaPK;
@property (nonatomic, copy, nullable) NSString *sourceMediaCode;
@property (nonatomic, copy, nullable) NSString *sourceMediaURLString;
@property (nonatomic, assign) int16_t source;

/// YES when saved automatically.
@property (nonatomic, assign) BOOL isAutoSave;

/// Above 0, replaces the size read from the file.
@property (nonatomic, assign) int32_t pixelWidth;
@property (nonatomic, assign) int32_t pixelHeight;

/// Above 0, replaces the duration read from the file.
@property (nonatomic, assign) double durationSeconds;

/// Used in the name of the file, instead of the username.
@property (nonatomic, copy, nullable) NSString *importFileNameStem;

/// The name shown in the Gallery.
@property (nonatomic, copy, nullable) NSString *customName;

/// The date it was saved, when its name says it.
@property (nonatomic, strong, nullable) NSDate *importCapturedDate;

/// The date it was posted, when its name says it.
@property (nonatomic, strong, nullable) NSDate *importPostedDate;

/// The full name of the person, for the preview only. Never saved.
@property (nonatomic, copy, nullable) NSString *sourceFullName;

/// To save the list of waiting files.
- (NSDictionary *)spk_dictionaryRepresentation;
+ (instancetype)spk_metadataFromDictionary:(NSDictionary *)dict;

@end

NS_ASSUME_NONNULL_END
