#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SPKSettingsTransferManager : NSObject

+ (instancetype)sharedManager;
- (void)exportFromController:(UIViewController *)controller includeSettings:(BOOL)includeSettings includeGallery:(BOOL)includeGallery includeDeletedMessages:(BOOL)includeDeletedMessages includeProfileAnalyzer:(BOOL)includeProfileAnalyzer;
- (void)importFromController:(UIViewController *)controller includeSettings:(BOOL)includeSettings includeGallery:(BOOL)includeGallery includeDeletedMessages:(BOOL)includeDeletedMessages includeProfileAnalyzer:(BOOL)includeProfileAnalyzer;
- (void)resetAllSettingsFromController:(UIViewController *)controller;

/// Opens a zip file into a temporary folder and returns its path, nil on failure. Slow: call it
/// off the main thread.
+ (nullable NSString *)expandZipArchiveAtURL:(NSURL *)archiveURL error:(NSError **)error;

// Puts a group of settings back to its defaults for the current account, after a confirmation.
// `onReset` then runs on the main thread.
- (void)resetConfigurationGroupFromController:(UIViewController *)controller
                                        title:(NSString *)title
                                      message:(NSString *)message
                                 confirmTitle:(NSString *)confirmTitle
                                         keys:(NSArray<NSString *> *)keys
                                      onReset:(void (^ _Nullable)(void))onReset;

@end

NS_ASSUME_NONNULL_END
