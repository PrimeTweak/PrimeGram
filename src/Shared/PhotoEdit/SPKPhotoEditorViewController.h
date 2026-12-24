#import <UIKit/UIKit.h>

#import "../Crop/SPKCropCanvasView.h"

NS_ASSUME_NONNULL_BEGIN

/// A choice of the "Done" menu.
@interface SPKPhotoEditorDoneOption : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *identifier; // "photos", "gallery", "share" or "clipboard"
@property (nonatomic, copy, nullable) NSString *iconName;
+ (instancetype)optionWithTitle:(NSString *)title
                     identifier:(NSString *)identifier
                       iconName:(nullable NSString *)iconName;
@end

/// How the editor works. Instants use a fixed square, the Gallery a free shape.
@interface SPKPhotoEditorConfiguration : NSObject
@property (nonatomic, assign) SPKCropAspectMode aspectMode;
/// The title of the last button.
@property (nonatomic, copy) NSString *confirmButtonTitle;
/// The choices of "Done". Without any, it only returns the photo.
@property (nonatomic, copy, nullable) NSArray<SPKPhotoEditorDoneOption *> *doneOptions;
/// YES when another editor continues, so the button stays simple.
@property (nonatomic, assign) BOOL intermediateConfirm;

+ (instancetype)lockedSquareConfiguration; // "Use"
+ (instancetype)freeformConfiguration;     // "Done"
@end

/// The photo editor: crop, turn and flip.
@interface SPKPhotoEditorViewController : UIViewController
@property (nonatomic, strong) UIImage *sourceImage;
@property (nonatomic, strong) SPKPhotoEditorConfiguration *configuration;
/// Called with the photo. Not when cancelled.
@property (nonatomic, copy, nullable) void (^completion)(UIImage *image);
/// Called with the photo and the chosen place. Not when cancelled.
@property (nonatomic, copy, nullable) void (^destinationCompletion)(UIImage *image, NSString *destinationTag);

/// Opens the editor.
+ (void)presentWithSourceImage:(UIImage *)image
                 configuration:(nullable SPKPhotoEditorConfiguration *)configuration
                          from:(UIViewController *)presenter
                    completion:(void (^)(UIImage *image))completion;

/// Same, with a "Done" menu.
+ (void)presentWithSourceImage:(UIImage *)image
                 configuration:(SPKPhotoEditorConfiguration *)configuration
                          from:(UIViewController *)presenter
         destinationCompletion:(void (^)(UIImage *image, NSString *destinationTag))destinationCompletion;
@end

NS_ASSUME_NONNULL_END
