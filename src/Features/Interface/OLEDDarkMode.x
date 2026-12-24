#import <objc/runtime.h>
#import <substrate.h>

#import "../../App/SPKStabilityGuard.h"
#import "../../InstagramHeaders.h"
#import "../../Utils.h"

// Replaces the dark grays of Instagram with black, and its raised surfaces with neutral grays.
// Each color is recognized by its exact value, so system colors and chat themes stay the same.

// What iOS returns while a color is being created.
@interface UIPlaceholderColor : UIColor
@end

// Missing from older SDKs.
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 260000
@interface UIGlassEffect : UIVisualEffect
@property (nonatomic, copy) UIColor *tintColor;
@end
#endif

typedef UIColor * (^SPKOLEDColorProvider)(UITraitCollection *);

typedef struct {
    uint32_t from;
    uint32_t to;
} SPKOLEDMapping;

// Red, green and blue. A new color must not also be in the first column.
static const SPKOLEDMapping kSPKOLEDMappings[] = {
    // The background of the app.
    {0x0B1014, 0x000000},
    {0x101010, 0x000000},
    // Sheets, such as comments.
    {0x181C1F, 0x000000},
    // Other sheets, and the buttons over a map.
    {0x212328, 0x000000},
    // Message bubbles, search bar, pictures being loaded.
    {0x24292F, 0x1A1A1A},
    // Other raised surfaces.
    {0x25292E, 0x1A1A1A},
    {0x262626, 0x1A1A1A},
    // Chips and secondary buttons.
    {0x2A3037, 0x242424},
    {0x2B3036, 0x242424},
    // Separators, pressed rows and tertiary fills.
    {0x343B43, 0x333333},
    {0x333C45, 0x333333},
    {0x3A4048, 0x383838},
    // Inactive carousel page dots.
    {0x46505C, 0x4E4E4E},
    // Pills on a profile, too bright for the rule below.
    {0x55606C, 0x5E5E5E},
};

static inline uint32_t SPKOLEDChannel(CGFloat value) {
    return (uint32_t)lround(MIN(MAX(value, 0.0), 1.0) * 255.0);
}

static BOOL SPKOLEDMapRGB(uint32_t rgb, uint32_t *outRGB) {
    for (size_t i = 0; i < sizeof(kSPKOLEDMappings) / sizeof(kSPKOLEDMappings[0]); i++) {
        if (kSPKOLEDMappings[i].from == rgb) {
            *outRGB = kSPKOLEDMappings[i].to;
            return YES;
        }
    }
    // Any other dark gray of Instagram takes the nearest neutral gray. The light gray of iOS
    // texts is left alone.
    uint32_t r8 = rgb >> 16, g8 = (rgb >> 8) & 0xFF, b8 = rgb & 0xFF;
    if (rgb == 0x3C3C43 || r8 > g8 || g8 > b8 || b8 > 0x48 || b8 - r8 < 3 || b8 - r8 > 0x14)
        return NO;
    uint32_t luma = (299 * r8 + 587 * g8 + 114 * b8) / 1000;
    *outRGB = luma < 0x15 ? 0x000000 : luma < 0x27 ? 0x1A1A1A : luma < 0x30 ? 0x242424 : 0x333333;
    return YES;
}

// YES while the color of a glass is read.
static __thread int sSPKOLEDBypass;

static BOOL SPKOLEDLookup(CGFloat r, CGFloat g, CGFloat b, uint32_t *outRGB) {
    if (sSPKOLEDBypass)
        return NO;
    uint32_t rgb = SPKOLEDChannel(r) << 16 | SPKOLEDChannel(g) << 8 | SPKOLEDChannel(b);
    return SPKOLEDMapRGB(rgb, outRGB);
}

static inline CGFloat SPKOLEDComponent(uint32_t rgb, int shift) {
    return ((rgb >> shift) & 0xFF) / 255.0;
}

// Some colors use another color space, so they are compared through a temporary one.
static BOOL SPKOLEDLookupDisplayP3(CGFloat r, CGFloat g, CGFloat b, uint32_t *outRGB);

// Counts nested calls, so a color is replaced once.
static __thread int sSPKOLEDDepth;

static UIColor *SPKOLEDMapResolvedColor(UIColor *color) {
    CGFloat r, g, b, a;
    uint32_t mapped;
    if (!color || ![color getRed:&r green:&g blue:&b alpha:&a] || !SPKOLEDLookup(r, g, b, &mapped))
        return color;
    sSPKOLEDDepth++;
    UIColor *result = [UIColor colorWithRed:SPKOLEDComponent(mapped, 16) green:SPKOLEDComponent(mapped, 8) blue:SPKOLEDComponent(mapped, 0) alpha:a];
    sSPKOLEDDepth--;
    return result;
}

static BOOL SPKOLEDLookupDisplayP3(CGFloat r, CGFloat g, CGFloat b, uint32_t *outRGB) {
    sSPKOLEDDepth++;
    UIColor *probe = [UIColor colorWithDisplayP3Red:r green:g blue:b alpha:1.0];
    sSPKOLEDDepth--;
    CGFloat sr, sg, sb, sa;
    return [probe getRed:&sr green:&sg blue:&sb alpha:&sa] && SPKOLEDLookup(sr, sg, sb, outRGB);
}

static SPKOLEDColorProvider SPKOLEDWrapProvider(SPKOLEDColorProvider provider) {
    if (!provider)
        return provider;
    return ^UIColor *(UITraitCollection *traits) {
        UIColor *color = provider(traits);
        if (traits.userInterfaceStyle != UIUserInterfaceStyleDark)
            return color;
        return SPKOLEDMapResolvedColor(color);
    };
}

%group SPKOLEDDarkModeHooks

%hook UIColor

+ (UIColor *)colorWithDynamicProvider:(SPKOLEDColorProvider)provider {
    if (sSPKOLEDDepth)
        return %orig;
    sSPKOLEDDepth++;
    UIColor *color = %orig(SPKOLEDWrapProvider(provider));
    sSPKOLEDDepth--;
    return color;
}

- (UIColor *)initWithDynamicProvider:(SPKOLEDColorProvider)provider {
    if (sSPKOLEDDepth)
        return %orig;
    sSPKOLEDDepth++;
    UIColor *color = %orig(SPKOLEDWrapProvider(provider));
    sSPKOLEDDepth--;
    return color;
}

// These fixed colors are only used in dark mode.
+ (UIColor *)colorWithRed:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue alpha:(CGFloat)alpha {
    uint32_t mapped;
    if (sSPKOLEDDepth || !SPKOLEDLookup(red, green, blue, &mapped))
        return %orig;
    sSPKOLEDDepth++;
    UIColor *color = %orig(SPKOLEDComponent(mapped, 16), SPKOLEDComponent(mapped, 8), SPKOLEDComponent(mapped, 0), alpha);
    sSPKOLEDDepth--;
    return color;
}

- (UIColor *)initWithRed:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue alpha:(CGFloat)alpha {
    uint32_t mapped;
    if (sSPKOLEDDepth || !SPKOLEDLookup(red, green, blue, &mapped))
        return %orig;
    sSPKOLEDDepth++;
    UIColor *color = %orig(SPKOLEDComponent(mapped, 16), SPKOLEDComponent(mapped, 8), SPKOLEDComponent(mapped, 0), alpha);
    sSPKOLEDDepth--;
    return color;
}

+ (UIColor *)colorWithDisplayP3Red:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue alpha:(CGFloat)alpha {
    uint32_t mapped;
    if (sSPKOLEDDepth || !SPKOLEDLookupDisplayP3(red, green, blue, &mapped))
        return %orig;
    sSPKOLEDDepth++;
    UIColor *color = %orig(SPKOLEDComponent(mapped, 16), SPKOLEDComponent(mapped, 8), SPKOLEDComponent(mapped, 0), alpha);
    sSPKOLEDDepth--;
    return color;
}

- (UIColor *)initWithDisplayP3Red:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue alpha:(CGFloat)alpha {
    uint32_t mapped;
    if (sSPKOLEDDepth || !SPKOLEDLookupDisplayP3(red, green, blue, &mapped))
        return %orig;
    sSPKOLEDDepth++;
    UIColor *color = %orig(SPKOLEDComponent(mapped, 16), SPKOLEDComponent(mapped, 8), SPKOLEDComponent(mapped, 0), alpha);
    sSPKOLEDDepth--;
    return color;
}

%end

%end

// Colors created from Swift come through here.
%group SPKOLEDPlaceholderHooks

%hook UIPlaceholderColor

- (UIColor *)initWithDynamicProvider:(SPKOLEDColorProvider)provider {
    if (sSPKOLEDDepth)
        return %orig;
    sSPKOLEDDepth++;
    UIColor *color = %orig(SPKOLEDWrapProvider(provider));
    sSPKOLEDDepth--;
    return color;
}

- (UIColor *)initWithRed:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue alpha:(CGFloat)alpha {
    uint32_t mapped;
    if (sSPKOLEDDepth || !SPKOLEDLookup(red, green, blue, &mapped))
        return %orig;
    sSPKOLEDDepth++;
    UIColor *color = %orig(SPKOLEDComponent(mapped, 16), SPKOLEDComponent(mapped, 8), SPKOLEDComponent(mapped, 0), alpha);
    sSPKOLEDDepth--;
    return color;
}

- (UIColor *)initWithDisplayP3Red:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue alpha:(CGFloat)alpha {
    uint32_t mapped;
    if (sSPKOLEDDepth || !SPKOLEDLookupDisplayP3(red, green, blue, &mapped))
        return %orig;
    sSPKOLEDDepth++;
    UIColor *color = %orig(SPKOLEDComponent(mapped, 16), SPKOLEDComponent(mapped, 8), SPKOLEDComponent(mapped, 0), alpha);
    sSPKOLEDDepth--;
    return color;
}

%end

%end

// Every color made of numbers comes through here.
static id (*orig_spkOLEDDeviceRGBInit)(id, SEL, CGFloat, CGFloat, CGFloat, CGFloat);
static id spk_OLEDDeviceRGBInit(id self, SEL _cmd, CGFloat red, CGFloat green, CGFloat blue, CGFloat alpha) {
    uint32_t mapped;
    if (sSPKOLEDDepth || !SPKOLEDLookup(red, green, blue, &mapped))
        return orig_spkOLEDDeviceRGBInit(self, _cmd, red, green, blue, alpha);
    sSPKOLEDDepth++;
    id color = orig_spkOLEDDeviceRGBInit(self, _cmd, SPKOLEDComponent(mapped, 16), SPKOLEDComponent(mapped, 8), SPKOLEDComponent(mapped, 0), alpha);
    sSPKOLEDDepth--;
    return color;
}

static BOOL SPKOLEDClassOwnsMethod(Class cls, SEL selector) {
    unsigned int count = 0;
    Method *methods = class_copyMethodList(cls, &count);
    BOOL owns = NO;
    for (unsigned int i = 0; i < count && !owns; i++)
        owns = method_getName(methods[i]) == selector;
    free(methods);
    return owns;
}

static void SPKOLEDInstallDeviceRGBHook(void) {
    Class cls = NSClassFromString(@"UIDeviceRGBColor");
    SEL selector = @selector(initWithRed:green:blue:alpha:);
    // Adding a method that the parent already has would change the wrong class.
    if (!cls || !SPKOLEDClassOwnsMethod(cls, selector)) {
        return;
    }
    MSHookMessageEx(cls, selector, (IMP)spk_OLEDDeviceRGBInit, (IMP *)&orig_spkOLEDDeviceRGBInit);
}

// A black dialog on a black screen would have no edge, so it stays gray.
static BOOL SPKOLEDIsAlertView(UIView *view) {
    static Class dialogClass, buttonClass;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dialogClass = NSClassFromString(@"IGDSAlertDialogView");
        buttonClass = NSClassFromString(@"IGDSAlertDialogActionButton");
    });
    return (dialogClass && [view isKindOfClass:dialogClass]) || (buttonClass && [view isKindOfClass:buttonClass]) ||
           objc_getAssociatedObject(view, @selector(spk_oledAlertSurface));
}

// In a dialog or a sheet, black becomes dark gray, and the other grays one step lighter. The
// original color is remembered, so this happens once.
static UIColor *SPKOLEDAlertColor(UIColor *color, BOOL pressed) {
    UIColor *original = color ? objc_getAssociatedObject(color, @selector(spk_oledAlertOriginal)) : nil;
    if (original)
        color = original;
    if (!color)
        return color;
    sSPKOLEDDepth++;
    UIColor *result = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        UIColor *resolved = [color resolvedColorWithTraitCollection:traits];
        CGFloat r, g, b, a;
        if (traits.userInterfaceStyle != UIUserInterfaceStyleDark || ![resolved getRed:&r green:&g blue:&b alpha:&a] || a < 1.0)
            return resolved;
        uint32_t brightest = MAX(SPKOLEDChannel(r), MAX(SPKOLEDChannel(g), SPKOLEDChannel(b)));
        CGFloat level = (!brightest && !pressed) ? 0x1A : brightest <= 0x2B ? 0x33 : 0;
        if (!level)
            return resolved;
        return [UIColor colorWithRed:level / 255.0 green:level / 255.0 blue:level / 255.0 alpha:1.0];
    }];
    sSPKOLEDDepth--;
    objc_setAssociatedObject(result, @selector(spk_oledAlertOriginal), color, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return result;
}

// The glass keeps a gray that stays visible over black.
static const CGFloat kSPKOLEDGlassTintLevel = 0x22 / 255.0;

static UIColor *SPKOLEDGlassTint(UIColor *color) {
    if (!color || objc_getAssociatedObject(color, @selector(spk_oledGlassTint)))
        return color;
    sSPKOLEDDepth++;
    UIColor *result = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        sSPKOLEDBypass++;
        UIColor *resolved = [color resolvedColorWithTraitCollection:traits];
        sSPKOLEDBypass--;
        CGFloat r, g, b, a;
        uint32_t mapped = 0;
        if (traits.userInterfaceStyle != UIUserInterfaceStyleDark || ![resolved getRed:&r green:&g blue:&b alpha:&a] || a < 0.01)
            return resolved;
        BOOL nearBlack = MAX(SPKOLEDChannel(r), MAX(SPKOLEDChannel(g), SPKOLEDChannel(b))) <= 0x14;
        if (!SPKOLEDLookup(r, g, b, &mapped) && !nearBlack)
            return resolved;
        CGFloat level = MIN(kSPKOLEDGlassTintLevel / a, 0x60 / 255.0);
        sSPKOLEDDepth++;
        UIColor *tint = mapped > 0x1A1A1A
                            ? [UIColor colorWithRed:SPKOLEDComponent(mapped, 16) green:SPKOLEDComponent(mapped, 8) blue:SPKOLEDComponent(mapped, 0) alpha:a]
                            : [UIColor colorWithRed:level green:level blue:level alpha:a];
        sSPKOLEDDepth--;
        return tint;
    }];
    sSPKOLEDDepth--;
    objc_setAssociatedObject(result, @selector(spk_oledGlassTint), @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return result;
}

%group SPKOLEDGlassHooks

%hook UIGlassEffect

- (void)setTintColor:(UIColor *)color {
    %orig(SPKOLEDGlassTint(color));
}

%end

%end

// Set again on the view, except on buttons that would remember a pressed color.
static void SPKOLEDRepaintBackground(UIView *view) {
    static void (*viewSetter)(id, SEL, UIColor *);
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        viewSetter = (void (*)(id, SEL, UIColor *))class_getMethodImplementation(UIView.class, @selector(setBackgroundColor:));
    });
    viewSetter(view, @selector(setBackgroundColor:), view.backgroundColor);
}

// The bottom sheet is treated like a dialog. Its parts are marked, so they stay gray.
static void SPKOLEDFlagAlertSurfaces(UIView *view, UIView *skip, NSUInteger depth) {
    if (view == skip || depth > 8)
        return;
    if (!objc_getAssociatedObject(view, @selector(spk_oledAlertSurface))) {
        objc_setAssociatedObject(view, @selector(spk_oledAlertSurface), @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (view.backgroundColor)
            SPKOLEDRepaintBackground(view);
    }
    for (UIView *subview in view.subviews)
        SPKOLEDFlagAlertSurfaces(subview, skip, depth + 1);
}

%group SPKOLEDActionSheetHooks

%hook IGActionSheetController

- (void)viewDidLayoutSubviews {
    %orig;
    IGActionSheetController *sheet = (IGActionSheetController *)self;
    SPKOLEDFlagAlertSurfaces(sheet.contentContainerView, sheet.overlayView, 0);
}

%end

%end

// A last check, for colors created before the tweak was ready.
%group SPKOLEDBackgroundHooks

%hook UIView

- (void)setBackgroundColor:(UIColor *)color {
    if (SPKOLEDIsAlertView(self)) {
        %orig(SPKOLEDAlertColor(color, [self isKindOfClass:UIControl.class] && ((UIControl *)self).highlighted));
        return;
    }
    CGFloat r, g, b, a;
    uint32_t mapped;
    UIColor *dark = [color resolvedColorWithTraitCollection:[UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleDark]];
    // Colors that change with the mode are already handled.
    if (!color || dark != color ||
        ![color getRed:&r green:&g blue:&b alpha:&a] || !SPKOLEDLookup(r, g, b, &mapped)) {
        %orig;
        return;
    }
    %orig(SPKOLEDMapResolvedColor(color));
}

%end

%end

// Installed at launch, only when the option is on, since views keep their first color.
%ctor {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if ([defaults boolForKey:@"tools_disable_all"] || SPKStabilityGuardIsSafeStartupMode())
        return;
    if (![defaults boolForKey:@"interface_oled_dark_mode"])
        return;
    %init(SPKOLEDDarkModeHooks);
    if (NSClassFromString(@"UIPlaceholderColor"))
        %init(SPKOLEDPlaceholderHooks);
    SPKOLEDInstallDeviceRGBHook();
    %init(SPKOLEDBackgroundHooks);
    Class glassClass = NSClassFromString(@"UIGlassEffect");
    if (glassClass && ![defaults boolForKey:@"interface_oled_black_glass"])
        %init(SPKOLEDGlassHooks, UIGlassEffect = glassClass);
}

// This class can be ready later.
void SPKInstallOLEDDarkModeHooksIfEnabled(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        if (![NSUserDefaults.standardUserDefaults boolForKey:@"interface_oled_dark_mode"])
            return;
        Class sheetClass = NSClassFromString(@"IGActionSheetController");
        if (sheetClass)
            %init(SPKOLEDActionSheetHooks, IGActionSheetController = sheetClass);
    });
}
