#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Photos a settings picture shows while Instagram has none of its own to give.
typedef NS_ENUM(NSInteger, SPKPictureSample) {
    SPKPictureSampleCoffee,  // Rachel Michetti, CC0
    SPKPictureSampleCat,     // Stefan van der Walt, CC0
    SPKPictureSampleRocket,  // SpaceX, public domain
    SPKPictureSampleStars,   // NASA and ESA, public domain
};

UIImage *_Nullable SPKPictureSampleImage(SPKPictureSample sample);

NS_ASSUME_NONNULL_END
