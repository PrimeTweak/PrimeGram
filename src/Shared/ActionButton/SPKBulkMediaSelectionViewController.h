/// A page to choose photos of a carousel, then what to do with them. It returns the choice.

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// A photo to choose, given as an image or as an address.
@interface SPKBulkSelectionItem : NSObject
@property (nonatomic, strong, nullable) NSURL *thumbnailURL;
@property (nonatomic, strong, nullable) UIImage *thumbnailImage;
@property (nonatomic, assign) BOOL isVideo;
+ (instancetype)itemWithThumbnailURL:(nullable NSURL *)thumbnailURL isVideo:(BOOL)isVideo;
+ (instancetype)itemWithThumbnailImage:(nullable UIImage *)thumbnailImage isVideo:(BOOL)isVideo;
@end

/// What can be done with the photos. `identifier` is returned with the choice.
@interface SPKBulkSelectionDestination : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy, nullable) NSString *iconName;
+ (instancetype)destinationWithIdentifier:(NSString *)identifier
                                    title:(NSString *)title
                                 iconName:(nullable NSString *)iconName;
@end

typedef void (^SPKBulkSelectionCompletion)(NSIndexSet *selectedIndexes,
                                           NSString *destinationIdentifier);

@interface SPKBulkMediaSelectionViewController : UIViewController

- (instancetype)initWithItems:(NSArray<SPKBulkSelectionItem *> *)items
                 destinations:(NSArray<SPKBulkSelectionDestination *> *)destinations
                   completion:(SPKBulkSelectionCompletion)completion;

/// Opens the page.
+ (void)presentFromViewController:(nullable UIViewController *)presenter
                            items:(NSArray<SPKBulkSelectionItem *> *)items
                     destinations:(NSArray<SPKBulkSelectionDestination *> *)destinations
                       completion:(SPKBulkSelectionCompletion)completion;

@end

NS_ASSUME_NONNULL_END
