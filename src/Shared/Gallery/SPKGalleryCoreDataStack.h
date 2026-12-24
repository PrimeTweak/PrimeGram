#import <CoreData/CoreData.h>
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// What to do when an imported file already belongs to another account.
typedef NS_ENUM(NSInteger, SPKGalleryImportConflictStrategy) {
    SPKGalleryImportConflictStrategySkip = 0,      // keeps the existing file
    SPKGalleryImportConflictStrategyClaim = 1,     // gives it to this account
    SPKGalleryImportConflictStrategyDuplicate = 2, // adds a copy for this account
};

@interface SPKGalleryCoreDataStack : NSObject

+ (instancetype)shared;

@property (nonatomic, strong, readonly) NSPersistentContainer *persistentContainer;
@property (nonatomic, strong, readonly) NSManagedObjectContext *viewContext;

- (void)saveContext;

/// Adds the files of a backup that are not in the Gallery yet. Nothing is deleted.
/// `remapOwnerAccountPK` gives them all to one account. Returns how many were added, -1 on
/// failure.
- (NSInteger)mergeGalleryFilesFromBundleDirectory:(NSString *)bundleGalleryDirectory
                              remapOwnerAccountPK:(nullable NSString *)remapOwnerAccountPK
                                    ownerUsername:(nullable NSString *)ownerUsername
                                 conflictStrategy:(SPKGalleryImportConflictStrategy)conflictStrategy
                                  progressHandler:(nullable void (^)(NSInteger done, NSInteger total))progressHandler
                                            error:(NSError *_Nullable *_Nullable)error;

/// How many files of the backup belong to another account here.
- (NSInteger)galleryImportConflictCountForBundleDirectory:(NSString *)bundleGalleryDirectory
                                           ownerAccountPK:(nullable NSString *)ownerAccountPK;

/// Writes a backup with the files of one account, or all of them with nil. NO on failure.
- (BOOL)exportGalleryFilesToBundleDirectory:(NSString *)bundleGalleryDirectory
                             ownerAccountPK:(nullable NSString *)ownerAccountPK
                            progressHandler:(nullable void (^)(NSInteger done, NSInteger total))progressHandler
                                      error:(NSError *_Nullable *_Nullable)error;

@end

NS_ASSUME_NONNULL_END
