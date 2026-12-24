#import "../../AssetUtils.h"
#import "../../InstagramHeaders.h"
#import "../../Utils.h"
#import <objc/runtime.h>
#import <substrate.h>

// Makes the tiles of profile and Explore grids square, each with its own option. In Explore,
// photos and reels change together, and a tall tile becomes two squares.

static NSString *const kSPKSquareProfileGridPrefKey = @"profile_square_grid";
static NSString *const kSPKSquareExploreGridPrefKey = @"interface_explore_square_grid";

static BOOL SPKSquareProfileGridEnabled(void) {
    return [SPKUtils getBoolPref:kSPKSquareProfileGridPrefKey];
}

static BOOL SPKSquareExploreGridEnabled(void) {
    return [SPKUtils getBoolPref:kSPKSquareExploreGridPrefKey];
}

static BOOL SPKIsTallGridSize(CGSize size) {
    if (size.width <= 0.0 || size.height <= 0.0)
        return NO;
    CGFloat ratio = size.height / size.width;
    return ratio > 1.2 && ratio < 1.4;
}

// Instagram stores 0.75 for a 3:4 tile, or the reverse in some places.
static BOOL SPKIsPortraitGridAspectRatio(CGFloat ratio) {
    return (ratio > 1.2 && ratio < 1.4) || (ratio > 1.0 / 1.4 && ratio < 1.0 / 1.2);
}

// A tall tile is two tiles and the space between them.
static CGSize SPKSquaredExploreTileSize(CGSize size) {
    if (SPKIsTallGridSize(size)) {
        size.height = size.width;
        return size;
    }
    if (size.width <= 0.0)
        return size;
    CGFloat spacing = size.height - 2.0 * size.width * 4.0 / 3.0;
    if (spacing >= 0.0 && spacing < 12.0)
        size.height = 2.0 * size.width + spacing;
    return size;
}

static char kSPKShimmerHostKey;

typedef NS_ENUM(NSInteger, SPKShimmerHost) {
    SPKShimmerHostProfile = 1,
    SPKShimmerHostExplore,
    // The page that adjusts a preview needs the real shape.
    SPKShimmerHostCropEditor,
};

static BOOL SPKViewIsInsideCropEditor(UIView *view) {
    Class cropEditor = NSClassFromString(@"IGProfileCropEditorView");
    if (!cropEditor)
        return NO;
    for (UIView *ancestor = view.superview; ancestor; ancestor = ancestor.superview) {
        if ([ancestor isKindOfClass:cropEditor])
            return YES;
    }
    return NO;
}

// The loading effect follows the option of its screen.
static BOOL SPKShimmerViewSquareEnabled(UIView *view) {
    NSNumber *cached = objc_getAssociatedObject(view, &kSPKShimmerHostKey);
    SPKShimmerHost host = cached.integerValue;
    if (!cached) {
        if (SPKViewIsInsideCropEditor(view)) {
            host = SPKShimmerHostCropEditor;
        } else if (view.window) {
            UIViewController *controller = [SPKUtils viewControllerForAncestralView:view];
            NSString *name = controller ? NSStringFromClass(controller.class) : @"";
            host = ([name containsString:@"Explore"] || [name containsString:@"Discovery"]) ? SPKShimmerHostExplore : SPKShimmerHostProfile;
        }
        if (host)
            objc_setAssociatedObject(view, &kSPKShimmerHostKey, @(host), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    switch (host) {
    case SPKShimmerHostCropEditor:
        return NO;
    case SPKShimmerHostExplore:
        return SPKSquareExploreGridEnabled();
    case SPKShimmerHostProfile:
        return SPKSquareProfileGridEnabled();
    default:
        return SPKSquareProfileGridEnabled() || SPKSquareExploreGridEnabled();
    }
}

%group SPKSquareGridHooks

%hook IGMediaThumbnailSectionController

- (CGSize)sizeForItemAtIndex:(NSInteger)index {
    CGSize size = %orig;
    if (!SPKSquareProfileGridEnabled() || !SPKIsTallGridSize(size))
        return size;
    size.height = size.width;
    return size;
}

%end

%hook IGDiscoveryMediaSectionController

- (CGSize)sizeForItemAtIndex:(NSInteger)index {
    CGSize size = %orig;
    if (!SPKSquareExploreGridEnabled())
        return size;
    return SPKSquaredExploreTileSize(size);
}

%end

%hook IGDiscoveryTopReelsSectionController

- (CGSize)sizeForItemAtIndex:(NSInteger)index {
    CGSize size = %orig;
    if (!SPKSquareExploreGridEnabled())
        return size;
    return SPKSquaredExploreTileSize(size);
}

%end

%hook IGDSShimmeringGridModel

- (instancetype)initWithLayoutConfiguration:(SPKGridLayoutConfiguration)configuration pattern:(id)pattern contentInset:(UIEdgeInsets)inset shimmering:(BOOL)shimmering {
    // It is not on a screen yet, so either option makes it square. The code below corrects it
    // afterwards.
    if ((SPKSquareProfileGridEnabled() || SPKSquareExploreGridEnabled()) && SPKIsPortraitGridAspectRatio(configuration.aspectRatio))
        configuration.aspectRatio = 1.0;
    return %orig(configuration, pattern, inset, shimmering);
}

%end

%hook IGDSShimmeringGridView

- (CGSize)layoutDataSourceCollectionView:(id)view layout:(id)layout sizeForItemAtIndexPath:(NSIndexPath *)path {
    CGSize size = %orig;
    if (SPKIsTallGridSize(size) && SPKShimmerViewSquareEnabled(self))
        size.height = size.width;
    return size;
}

%end

%end

// The same choice is stored in two places.
static BOOL (*orig_thumbnailUsesVariableAspectRatio)(id, SEL);
static BOOL hooked_thumbnailUsesVariableAspectRatio(id self, SEL _cmd) {
    if (SPKSquareProfileGridEnabled())
        return NO;
    return orig_thumbnailUsesVariableAspectRatio(self, _cmd);
}

static void (*orig_thumbnailSetUsesVariableAspectRatio)(id, SEL, BOOL);
static void hooked_thumbnailSetUsesVariableAspectRatio(id self, SEL _cmd, BOOL uses) {
    orig_thumbnailSetUsesVariableAspectRatio(self, _cmd, SPKSquareProfileGridEnabled() ? NO : uses);
}

// The square icon for the grid tab, or nil for another tab. Recognized by the name of its
// picture.
static UIImage *SPKSquareGridTabIcon(UIImage *icon) {
    NSString *name = [SPKUtils igImageNameForImage:icon];
    if (![name containsString:@"photo_grid_tall"])
        return nil;
    NSString *squareName = [name stringByReplacingOccurrencesOfString:@"_tall" withString:@""];
    return [SPKAssetUtils instagramIconNamed:squareName pointSize:icon.size.width > 0.0 ? icon.size.width : 24.0 renderingMode:icon.renderingMode];
}

// A picture without a name is the grid icon.
static UIImage *SPKSquareGridSegmentIcon(UIImage *icon, BOOL filled) {
    UIImage *square = SPKSquareGridTabIcon(icon);
    if (square || [SPKUtils igImageNameForImage:icon])
        return square;
    return [SPKAssetUtils instagramIconNamed:(filled ? @"ig_icon_photo_grid_filled_24" : @"ig_icon_photo_grid_outline_24")
                                   pointSize:icon.size.width > 0.0 ? icon.size.width : 24.0
                               renderingMode:icon ? icon.renderingMode : UIImageRenderingModeAlwaysTemplate];
}

static id (*orig_segmentFallbackIcon)(id, SEL);
static id hooked_segmentFallbackIcon(id self, SEL _cmd) {
    id icon = orig_segmentFallbackIcon(self, _cmd);
    if (!SPKSquareProfileGridEnabled())
        return icon;
    return SPKSquareGridSegmentIcon(icon, NO) ?: icon;
}

static id (*orig_segmentFallbackPrismActiveIcon)(id, SEL);
static id hooked_segmentFallbackPrismActiveIcon(id self, SEL _cmd) {
    id icon = orig_segmentFallbackPrismActiveIcon(self, _cmd);
    if (!SPKSquareProfileGridEnabled())
        return icon;
    return SPKSquareGridSegmentIcon(icon, YES) ?: icon;
}

static void SPKHookInstanceMethod(const char *className, SEL selector, IMP replacement, IMP *original) {
    Class cls = objc_getClass(className);
    if (cls && class_getInstanceMethod(cls, selector))
        MSHookMessageEx(cls, selector, replacement, original);
}

extern void SPKInstallSquareGridHooksIfEnabled(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKSquareGridHooks);
        SPKHookInstanceMethod("IGMediaThumbnailSectionController",
                              @selector(usesVariableAspectRatio),
                              (IMP)hooked_thumbnailUsesVariableAspectRatio,
                              (IMP *)&orig_thumbnailUsesVariableAspectRatio);
        SPKHookInstanceMethod("IGMediaThumbnailSectionController",
                              @selector(setUsesVariableAspectRatio:),
                              (IMP)hooked_thumbnailSetUsesVariableAspectRatio,
                              (IMP *)&orig_thumbnailSetUsesVariableAspectRatio);
        SPKHookInstanceMethod("_TtC15IGProfilePluginP33_8E4C0B5300E00051E8F92B34A684A10523IGProfileGridTabSegment",
                              @selector(fallbackIcon), (IMP)hooked_segmentFallbackIcon, (IMP *)&orig_segmentFallbackIcon);
        SPKHookInstanceMethod("_TtC15IGProfilePluginP33_8E4C0B5300E00051E8F92B34A684A10523IGProfileGridTabSegment",
                              @selector(fallbackPrismActiveIcon), (IMP)hooked_segmentFallbackPrismActiveIcon, (IMP *)&orig_segmentFallbackPrismActiveIcon);
    });
}
