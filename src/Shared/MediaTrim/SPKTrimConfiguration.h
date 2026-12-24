#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#import "SPKTrimCrop.h"
#import "SPKTrimTypes.h"

NS_ASSUME_NONNULL_BEGIN

/// A choice of the "Done" menu.
@interface SPKTrimDoneOption : NSObject
@property (nonatomic, copy) NSString *title;
/// Returned when it is chosen.
@property (nonatomic, copy) NSString *identifier;
/// Its icon.
@property (nonatomic, copy, nullable) NSString *iconName;
+ (instancetype)optionWithTitle:(NSString *)title
                     identifier:(NSString *)identifier
                       iconName:(nullable NSString *)iconName;
@end

/// What the editor opens and what it offers.
@interface SPKTrimConfiguration : NSObject

/// The file, which must be on the phone.
@property (nonatomic, copy) NSURL *sourceURL;

/// Video by default.
@property (nonatomic, assign) SPKTrimMediaKind mediaKind;

/// YES also offers to save one image. Video only.
@property (nonatomic, assign) BOOL allowsFrameOnly;

/// YES also offers to save only the sound. Video only.
@property (nonatomic, assign) BOOL allowsAudioOnly;

/// YES also offers to crop. Video only.
@property (nonatomic, assign) BOOL allowsCrop;

/// A fixed shape, 1.0 for an Instant; 0 leaves the choice. The crop is applied even if its page
/// is never opened.
@property (nonatomic, assign) CGFloat lockedCropAspectRatio;

/// The longest part, in seconds. 0 for no limit.
@property (nonatomic, assign) NSTimeInterval maximumDuration;

/// The shortest part, in seconds.
@property (nonatomic, assign) NSTimeInterval minimumDuration;

/// The title.
@property (nonatomic, copy, nullable) NSString *title;

/// The choices of "Done". Without any, it is a simple button.
@property (nonatomic, copy, nullable) NSArray<SPKTrimDoneOption *> *doneOptions;

+ (instancetype)configurationWithVideoURL:(NSURL *)videoURL;

/// For a sound: draws its waves instead of images.
+ (instancetype)configurationWithAudioURL:(NSURL *)audioURL;

@end

NS_ASSUME_NONNULL_END
