#import "SPKChipGlass.h"
#import "../../Utils.h"
#import <objc/runtime.h>

// Chips use the system glass button configuration: only it carries the touch response (swell,
// highlight, stretch) and keeps the label legible as the glass adapts light/dark. It ships in
// the iOS 26 SDK, so it is looked up by selector at runtime.

static SEL SPKGlassConfigSelector(void) {
    return NSSelectorFromString(@"glassButtonConfiguration");
}

static UIButtonConfiguration *SPKMakeGlassConfiguration(void) {
    Class configClass = [UIButtonConfiguration class];
    SEL sel = SPKGlassConfigSelector();
    if (![configClass respondsToSelector:sel])
        return nil;
    id config = ((id (*)(id, SEL))[configClass methodForSelector:sel])(configClass, sel);
    return [config isKindOfClass:configClass] ? config : nil;
}

// Regular glass, tinted when selected (prominent glass with an achromatic tint renders as a
// near-solid pill). `interactive` and `tintColor` are set via KVC: UIGlassEffect is not in the SDK.
static UIVisualEffect *SPKMakeGlassEffect(BOOL selected, UIColor *selectedTint) {
    Class glassClass = NSClassFromString(@"UIGlassEffect");
    if (!glassClass)
        return nil;
    id effect = [[glassClass alloc] init];
    if (![effect isKindOfClass:[UIVisualEffect class]])
        return nil;
    @try {
        [effect setValue:@YES forKey:@"interactive"];
    } @catch (__unused NSException *e) {
    }
    if (selected && selectedTint) {
        @try {
            [effect setValue:selectedTint forKey:@"tintColor"];
        } @catch (__unused NSException *e) {
        }
    }
    return effect;
}

BOOL SPKChipGlassAvailable(void) {
    if (@available(iOS 26.0, *)) {
        return NSClassFromString(@"UIGlassEffect") != nil &&
               [[UIButtonConfiguration class] respondsToSelector:SPKGlassConfigSelector()];
    }
    return NO;
}

static NSDirectionalEdgeInsets SPKDirectionalInsets(UIEdgeInsets insets) {
    return NSDirectionalEdgeInsetsMake(insets.top, insets.left, insets.bottom, insets.right);
}

// The legacy content and title insets, captured on the first call and then zeroed: UIButton
// would add them on top of the configuration's own and double the padding.
static const char kSPKChipLegacyContentInsetsKey = 0;
static const char kSPKChipLegacyTitleInsetsKey = 0;

static void SPKChipTakeLegacyInsets(UIButton *chip, UIEdgeInsets *content, UIEdgeInsets *title) {
    NSValue *storedContent = objc_getAssociatedObject(chip, &kSPKChipLegacyContentInsetsKey);
    NSValue *storedTitle = objc_getAssociatedObject(chip, &kSPKChipLegacyTitleInsetsKey);
    if (!storedContent || !storedTitle) {
        storedContent = [NSValue valueWithUIEdgeInsets:chip.contentEdgeInsets];
        storedTitle = [NSValue valueWithUIEdgeInsets:chip.titleEdgeInsets];
        objc_setAssociatedObject(chip, &kSPKChipLegacyContentInsetsKey, storedContent, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(chip, &kSPKChipLegacyTitleInsetsKey, storedTitle, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    chip.contentEdgeInsets = UIEdgeInsetsZero;
    chip.titleEdgeInsets = UIEdgeInsetsZero;
    *content = storedContent.UIEdgeInsetsValue;
    *title = storedTitle.UIEdgeInsetsValue;
}

// A legacy state image overrides the configuration's and ignores its foreground color, so the
// glyph moves into the configuration and is kept for calls where the bar set no new one.
static const char kSPKChipLegacyImageKey = 0;

static UIImage *SPKChipTakeLegacyImage(UIButton *chip) {
    UIImage *image = [chip imageForState:UIControlStateNormal];
    if (image) {
        objc_setAssociatedObject(chip, &kSPKChipLegacyImageKey, image, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [chip setImage:nil forState:UIControlStateNormal];
        return image;
    }
    return objc_getAssociatedObject(chip, &kSPKChipLegacyImageKey);
}

static UIImage *SPKChipFlattenedGlyph(UIImage *source, UIColor *color) {
    UIImageAsset *asset = [UIImageAsset new];
    UIImage *result = nil;
    for (NSNumber *style in @[ @(UIUserInterfaceStyleLight), @(UIUserInterfaceStyleDark) ]) {
        UITraitCollection *traits = [UITraitCollection traitCollectionWithUserInterfaceStyle:style.integerValue];
        UIImage *glyph = [source imageWithTintColor:[color resolvedColorWithTraitCollection:traits]
                                      renderingMode:UIImageRenderingModeAlwaysOriginal];
        UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
        format.scale = glyph.scale;
        format.opaque = NO;
        UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:glyph.size format:format];
        UIImage *flat = [renderer imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) {
            [glyph drawInRect:(CGRect){CGPointZero, glyph.size}];
        }];
        // The scale is part of the registration, or the asset treats the bitmap as 1x.
        UITraitCollection *registered = [UITraitCollection traitCollectionWithTraitsFromCollections:@[
            traits, [UITraitCollection traitCollectionWithDisplayScale:flat.scale]
        ]];
        [asset registerImage:flat withTraitCollection:registered];
        if (!result)
            result = flat;
    }
    return [asset imageWithTraitCollection:[UITraitCollection currentTraitCollection]] ?: result;
}

BOOL SPKChipApplyGlass(UIButton *chip, BOOL selected, CGFloat cornerRadius, UIColor *selectedTint) {
    if (!chip || !SPKChipGlassAvailable())
        return NO;
    UIButtonConfiguration *config = SPKMakeGlassConfiguration();
    UIVisualEffect *effect = SPKMakeGlassEffect(selected, selectedTint);
    if (!config || !effect)
        return NO;
    config.background.visualEffect = effect;

    // Title, glyph, font and insets move from the chip's legacy state into the configuration:
    // the title inset becomes the image padding and the content insets keep the chip's size.
    UIFont *font = chip.titleLabel.font;
    config.title = chip.currentTitle;
    config.image = SPKChipTakeLegacyImage(chip);
    UIEdgeInsets content, title;
    SPKChipTakeLegacyInsets(chip, &content, &title);
    BOOL hasImageAndTitle = config.image && chip.currentTitle.length;
    config.imagePadding = hasImageAndTitle ? MAX(title.left, 0.0) : 0.0;
    if (hasImageAndTitle) {
        // The legacy layout gave each side the mean of the two insets; matching it keeps the size.
        CGFloat side = (content.left + content.right) / 2.0;
        content.left = side;
        content.right = side;
    }
    config.contentInsets = SPKDirectionalInsets(content);
    if (font) {
        config.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id> *(NSDictionary<NSAttributedStringKey, id> *incoming) {
            NSMutableDictionary *attributes = [incoming mutableCopy] ?: [NSMutableDictionary dictionary];
            attributes[NSFontAttributeName] = font;
            return attributes;
        };
    }
    if (selected) {
        config.baseForegroundColor = [SPKUtils SPKColor_InstagramBackground];
    } else {
        // Dynamic, so it resolves against the glass's adapted light/dark style.
        config.baseForegroundColor = [SPKUtils SPKColor_InstagramPrimaryText];
    }
    // Glass recolors template glyphs to its own foreground, which vanished on the bright selected
    // capsule; a flattened bitmap per appearance in the label color is drawn as is.
    if (config.image && selected) {
        config.image = SPKChipFlattenedGlyph(config.image, config.baseForegroundColor);
    }
    // One line, truncating, like the legacy chips (KVC: missing from the build SDK's headers).
    @try {
        [config setValue:@(NSLineBreakByTruncatingTail) forKey:@"titleLineBreakMode"];
    } @catch (__unused NSException *e) {
    }
    config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;

    BOOL shrinks = chip.titleLabel.adjustsFontSizeToFitWidth;
    CGFloat minimumScale = chip.titleLabel.minimumScaleFactor;
    chip.configuration = config;
    // The button tint follows the label color, so nothing falls back to the window's accent.
    chip.tintColor = config.baseForegroundColor;
    chip.backgroundColor = [UIColor clearColor];
    chip.layer.cornerRadius = cornerRadius;
    // Fill-mode chip bars let a long label shrink; the configuration does not manage these.
    chip.titleLabel.adjustsFontSizeToFitWidth = shrinks;
    chip.titleLabel.minimumScaleFactor = minimumScale;
    return YES;
}

// MARK: - Static glass

// For glass surfaces that are not selection chips (Gallery folder chips, the comment sort
// button): a glass capsule behind the button, untouchable so taps reach the button.
static const char kSPKChipStaticGlassViewKey = 0;

// The glass adapts light/dark to the content behind it, and a zero-size probe in its contentView
// reports the live style. It is mirrored onto the title and image only: the glass is a
// descendant of the button and would otherwise be pinned to a fixed style.
@interface SPKGlassLegibilityProbe : UIView
@property (nonatomic, copy) void (^onStyleChange)(UIUserInterfaceStyle style);
@end

@implementation SPKGlassLegibilityProbe
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    if (previous.userInterfaceStyle != self.traitCollection.userInterfaceStyle && self.onStyleChange) {
        self.onStyleChange(self.traitCollection.userInterfaceStyle);
    }
}
@end

static void SPKApplyLegibilityStyle(UIButton *button, UIUserInterfaceStyle style) {
    button.titleLabel.overrideUserInterfaceStyle = style;
    button.imageView.overrideUserInterfaceStyle = style;
}

BOOL SPKChipApplyStaticGlass(UIButton *button, CGFloat cornerRadius) {
    if (!button || !SPKChipGlassAvailable())
        return NO;
    UIVisualEffect *effect = SPKMakeGlassEffect(NO, nil);
    if (!effect)
        return NO;

    UIVisualEffectView *glass = objc_getAssociatedObject(button, &kSPKChipStaticGlassViewKey);
    if (!glass) {
        glass = [[UIVisualEffectView alloc] initWithEffect:effect];
        glass.translatesAutoresizingMaskIntoConstraints = NO;
        glass.userInteractionEnabled = NO;
        glass.clipsToBounds = YES;
        glass.layer.cornerCurve = kCACornerCurveContinuous;
        [button insertSubview:glass atIndex:0];
        [NSLayoutConstraint activateConstraints:@[
            [glass.leadingAnchor constraintEqualToAnchor:button.leadingAnchor],
            [glass.trailingAnchor constraintEqualToAnchor:button.trailingAnchor],
            [glass.topAnchor constraintEqualToAnchor:button.topAnchor],
            [glass.bottomAnchor constraintEqualToAnchor:button.bottomAnchor],
        ]];
        objc_setAssociatedObject(button, &kSPKChipStaticGlassViewKey, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

        SPKGlassLegibilityProbe *probe = [SPKGlassLegibilityProbe new];
        probe.userInteractionEnabled = NO;
        probe.hidden = YES;
        probe.translatesAutoresizingMaskIntoConstraints = NO;
        [glass.contentView addSubview:probe];
        [NSLayoutConstraint activateConstraints:@[
            [probe.leadingAnchor constraintEqualToAnchor:glass.contentView.leadingAnchor],
            [probe.topAnchor constraintEqualToAnchor:glass.contentView.topAnchor],
            [probe.widthAnchor constraintEqualToConstant:0.0],
            [probe.heightAnchor constraintEqualToConstant:0.0],
        ]];
        __weak UIButton *weakButton = button;
        probe.onStyleChange = ^(UIUserInterfaceStyle style) {
            SPKApplyLegibilityStyle(weakButton, style);
        };
        SPKApplyLegibilityStyle(button, probe.traitCollection.userInterfaceStyle);
    } else {
        glass.effect = effect;
    }
    // Always re-sunk: a button's title and image views can be created after the glass, which
    // would leave the material over the content.
    [button sendSubviewToBack:glass];
    glass.layer.cornerRadius = cornerRadius;
    button.backgroundColor = [UIColor clearColor];
    return YES;
}
