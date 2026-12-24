#pragma once

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// The chosen font, or an empty text for Instagram's. The same for all accounts, since text is
/// drawn before the account is known.
FOUNDATION_EXPORT NSString *const kSPKPrefInterfaceCustomFont;

/// An imported font file.
@interface SPKFontFile : NSObject
/// Its name on disk.
@property (nonatomic, copy) NSString *fileName;
/// The name of the family, nil when it cannot be used.
@property (nonatomic, copy, nullable) NSString *familyName;
/// The exact name of its first style.
@property (nonatomic, copy, nullable) NSString *postScriptName;
@property (nonatomic, assign) unsigned long long byteSize;
@end

/// One style of a family.
@interface SPKFontFace : NSObject
/// Its exact name.
@property (nonatomic, copy) NSString *postScriptName;
/// "Bold Italic", as the file says it.
@property (nonatomic, copy) NSString *styleName;
/// From -0.8, very light, to 0.8, very bold.
@property (nonatomic, assign) CGFloat weight;
@property (nonatomic, assign) BOOL italic;
@end

/// Adds and removes font files. They only work inside Instagram.
@interface SPKFontManager : NSObject

/// Makes every imported font available. Can be called several times.
+ (void)registerImportedFonts;

/// The files, by family then by name.
+ (NSArray<SPKFontFile *> *)importedFonts;

/// The families, in alphabetical order.
+ (NSArray<NSString *> *)importedFamilyNames;

/// The styles the family really has, the lightest first.
+ (NSArray<SPKFontFace *> *)facesInFamily:(NSString *)familyName;

/// Copies a font. nil, with an error, when it is not a font or is already there.
+ (nullable SPKFontFile *)importFontAtURL:(NSURL *)url error:(NSError **)error;

/// Deletes a font. If it was in use, Instagram's own comes back.
+ (BOOL)removeFontFile:(SPKFontFile *)file error:(NSError **)error;

/// The chosen family, nil for Instagram's or if its file is gone.
+ (nullable NSString *)selectedFamilyName;
+ (void)setSelectedFamilyName:(nullable NSString *)familyName;

/// YES when a font is chosen. Fast, since it is asked for each text.
+ (BOOL)isActive;

/// The closest style of the chosen family, or nil. Upright when there is no italic.
+ (nullable UIFont *)fontOfSize:(CGFloat)size weight:(UIFontWeight)weight italic:(BOOL)italic;

/// A style of any family, for the preview.
+ (nullable UIFont *)fontInFamily:(NSString *)familyName
                             size:(CGFloat)size
                           weight:(UIFontWeight)weight
                           italic:(BOOL)italic;

/// The folder of the files.
+ (NSString *)fontsDirectory;

@end

NS_ASSUME_NONNULL_END
