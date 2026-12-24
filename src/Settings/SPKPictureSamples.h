#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// The photos of the settings pictures when Instagram has none to show.
typedef NS_ENUM(NSInteger, SPKPictureSample) {
    SPKPictureSampleCoffee,  // Rachel Michetti, CC0
    SPKPictureSampleCat,     // Stefan van der Walt, CC0
    SPKPictureSampleRocket,  // SpaceX, public domain
    SPKPictureSampleStars,   // NASA and ESA, public domain
};

UIImage *_Nullable SPKPictureSampleImage(SPKPictureSample sample);

NS_ASSUME_NONNULL_END
