#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Icon size in PrimeGram's own menus.
FOUNDATION_EXPORT const CGFloat kSPKMenuIconPointSize;
// Size of the icons in Instagram's menus, for rows added to them.
FOUNDATION_EXPORT const CGFloat kSPKInstagramMenuIconPointSize;

typedef NS_ENUM(NSInteger, SPKResolvedImageSource) {
    SPKResolvedImageSourceAutomatic = 0,
    SPKResolvedImageSourceInstagramIcon = 1,
    SPKResolvedImageSourceSystemSymbol = 2,
};

@interface SPKAssetUtils : NSObject

+ (nullable UIImage *)instagramIconNamed:(NSString *)name;
+ (nullable UIImage *)instagramIconNamed:(NSString *)name pointSize:(CGFloat)pointSize;
+ (nullable UIImage *)instagramIconNamed:(NSString *)name pointSize:(CGFloat)pointSize renderingMode:(UIImageRenderingMode)renderingMode;

// An icon for a menu row. It is never redrawn, because iOS 16 menus show a redrawn vector
// icon as blank. It takes the color of the menu.
+ (nullable UIImage *)menuIconNamed:(NSString *)name;

// Same, at a given size. Rows added to Instagram's menus use kSPKInstagramMenuIconPointSize.
+ (nullable UIImage *)menuIconNamed:(NSString *)name pointSize:(CGFloat)pointSize;

// Gives an icon that is already loaded the size of a menu icon, without redrawing it.
+ (nullable UIImage *)menuSizedIcon:(nullable UIImage *)image;

// Same, at a given size. An icon that is already that small is returned as is.
+ (nullable UIImage *)menuSizedIcon:(nullable UIImage *)image pointSize:(CGFloat)pointSize;

+ (nullable UIImage *)resolvedImageNamed:(NSString *)name
                               pointSize:(CGFloat)pointSize
                                  weight:(UIImageSymbolWeight)weight
                                  source:(SPKResolvedImageSource)source
                           renderingMode:(UIImageRenderingMode)renderingMode;

+ (nullable UIImage *)resolvedImageNamed:(nullable NSString *)name
                      fallbackSystemName:(nullable NSString *)fallbackSystemName
                               pointSize:(CGFloat)pointSize
                                  weight:(UIImageSymbolWeight)weight
                                  source:(SPKResolvedImageSource)source
                           renderingMode:(UIImageRenderingMode)renderingMode;

// The full Instagram icon name behind a short name such as "carousel", or nil when no icon
// has that name.
+ (nullable NSString *)resolvedInstagramIconNameForName:(NSString *)name;

@end

NS_ASSUME_NONNULL_END
