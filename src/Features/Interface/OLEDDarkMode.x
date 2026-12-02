#import <objc/runtime.h>
#import <substrate.h>

#import "../../App/SPKStabilityGuard.h"
#import "../../InstagramHeaders.h"
#import "../../Utils.h"

// OLED dark mode: Instagram's dark slate grays become pure black and its raised surfaces neutral
// grays. Colors are matched on their exact dark value (dynamic providers and component
// constructors), which leaves system colors, DM chat themes and Sparkle's own colors alone.

// UIKit's private placeholder returned by [UIColor alloc].
@interface UIPlaceholderColor : UIColor
@end

// iOS 26 Liquid Glass, absent from older SDKs; the hook only needs the class and its tint setter.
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

// 0xRRGGBB. Targets must never appear as sources, or a color would be mapped twice.
static const SPKOLEDMapping kSPKOLEDMappings[] = {
    // Primary background, and the root container under it.
    {0x0B1014, 0x000000},
    {0x101010, 0x000000},
    // Elevated sheets: comments, the DM composer.
    {0x181C1F, 0x000000},
    // IG 410's sheets (comments, map search) and the map buttons over them.
    {0x212328, 0x000000},
    // Raised surfaces: DM bubbles, the search bar, media placeholders.
    {0x24292F, 0x1A1A1A},
    // IG 410's search bar and raised surfaces.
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
    // Pills (profile Threads, channel and music links): too bright for the slate fallback.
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
    // Instagram's dark grays lean slightly blue; an unlisted one (a pressed state) takes the
    // neutral step closest to its brightness. UIKit's light secondary label (#3C3C43) is left alone.
    uint32_t r8 = rgb >> 16, g8 = (rgb >> 8) & 0xFF, b8 = rgb & 0xFF;
    if (rgb == 0x3C3C43 || r8 > g8 || g8 > b8 || b8 > 0x48 || b8 - r8 < 3 || b8 - r8 > 0x14)
        return NO;
    uint32_t luma = (299 * r8 + 587 * g8 + 114 * b8) / 1000;
    *outRGB = luma < 0x15 ? 0x000000 : luma < 0x27 ? 0x1A1A1A : luma < 0x30 ? 0x242424 : 0x333333;
    return YES;
}

// Set while a Liquid Glass tint resolves, so the glass rule below sees Instagram's own value.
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

// Display P3 is matched on the sRGB equivalent of a throwaway color; neutral targets have the same
// components in both spaces. An initializer must return the object its original built.
static BOOL SPKOLEDLookupDisplayP3(CGFloat r, CGFloat g, CGFloat b, uint32_t *outRGB);

// Set while a hooked constructor calls through, so the constructor it is built on is not
// handled twice.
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

// A fixed color has no trait collection: these values only show up where IG already resolved
// for dark (or as a near-black text tint, which reads the same once remapped).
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

// [UIColor alloc] returns a placeholder whose initializers build the color, so Swift's UIColor
// initializers never reach UIColor's own. No target is a source, so remapping stays idempotent.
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

// UIDeviceRGBColor backs every color built from components: fixed IG backgrounds (window, story
// viewer) only pass through its own initializer.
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
    // Hooking an inherited method would add an override on top of UIColor's.
    if (!cls || !SPKOLEDClassOwnsMethod(cls, selector)) {
        SPKLog(@"OLED", @"UIDeviceRGBColor initializer not found");
        return;
    }
    MSHookMessageEx(cls, selector, (IMP)spk_OLEDDeviceRGBInit, (IMP *)&orig_spkOLEDDeviceRGBInit);
}

// A black alert over a black screen has no visible edge, so alert views get the raised gray
// wherever their color would resolve to opaque black.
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

// Inside an alert or a sheet, black becomes the surface gray and pressed or raised grays the step
// above it. The original color rides on the result, so repainting never wraps twice.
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

// Liquid Glass is tinted with Instagram's background at partial alpha: remapped, black glass on a
// black page loses its edge. The tint becomes the gray that lands on this level over pure black;
// near-black counts as the background, and brighter palette tints take their normal mapping.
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

// Repaints a view with its own color through UIView's setter: IGTapButton's override records the
// color as its normal state, which would keep a pressed color after the finger leaves.
static void SPKOLEDRepaintBackground(UIView *view) {
    static void (*viewSetter)(id, SEL, UIColor *);
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        viewSetter = (void (*)(id, SEL, UIColor *))class_getMethodImplementation(UIView.class, @selector(setBackgroundColor:));
    });
    viewSetter(view, @selector(setBackgroundColor:), view.backgroundColor);
}

// The bottom action sheet floats like an alert: its plain views and buttons are flagged once laid
// out, so they keep the alert gray (and its pressed step) when IG repaints them.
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

// Last line of defense: a fixed palette color that reached a view without passing any
// constructor above (created before this dylib loaded) is remapped as it is set.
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
    // A fixed color resolves to itself; dynamic ones are already wrapped.
    if (!color || dark != color ||
        ![color getRed:&r green:&g blue:&b alpha:&a] || !SPKOLEDLookup(r, g, b, &mapped)) {
        %orig;
        return;
    }
    %orig(SPKOLEDMapResolvedColor(color));
}

%end

%end

// Installed from %ctor: Instagram builds its palette with the first screen and views keep the
// colors they were handed. Only when enabled (restart); the key is device-global, read directly.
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

// The action sheet lives in FBSharedFramework, which may not be loaded at %ctor time.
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
