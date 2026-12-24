#import "SPKChipGlass.h"
#import "../../Utils.h"
#import <objc/runtime.h>

// The glass of iOS 26 comes from the button itself, with its movement.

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

// The glass, colored when chosen.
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

// The first margins, or they would count twice.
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

// The first icon, given to the new look.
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
        // With its real size.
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

    // The title, the icon and the margins go to the new look.
    UIFont *font = chip.titleLabel.font;
    config.title = chip.currentTitle;
    config.image = SPKChipTakeLegacyImage(chip);
    UIEdgeInsets content, title;
    SPKChipTakeLegacyInsets(chip, &content, &title);
    BOOL hasImageAndTitle = config.image && chip.currentTitle.length;
    config.imagePadding = hasImageAndTitle ? MAX(title.left, 0.0) : 0.0;
    if (hasImageAndTitle) {
        // The same space on both sides.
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
        // Follows the glass, light or dark.
        config.baseForegroundColor = [SPKUtils SPKColor_InstagramPrimaryText];
    }
    // Drawn in its final color, or it would disappear when chosen.
    if (config.image && selected) {
        config.image = SPKChipFlattenedGlyph(config.image, config.baseForegroundColor);
    }
    // On one line.
    @try {
        [config setValue:@(NSLineBreakByTruncatingTail) forKey:@"titleLineBreakMode"];
    } @catch (__unused NSException *e) {
    }
    config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;

    BOOL shrinks = chip.titleLabel.adjustsFontSizeToFitWidth;
    CGFloat minimumScale = chip.titleLabel.minimumScaleFactor;
    chip.configuration = config;
    // Never the accent color.
    chip.tintColor = config.baseForegroundColor;
    chip.backgroundColor = [UIColor clearColor];
    chip.layer.cornerRadius = cornerRadius;
    // A long title becomes smaller.
    chip.titleLabel.adjustsFontSizeToFitWidth = shrinks;
    chip.titleLabel.minimumScaleFactor = minimumScale;
    return YES;
}

// MARK: - Still glass

// Glass behind a button, which still receives the touches.
static const char kSPKChipStaticGlassViewKey = 0;

// The glass becomes light or dark with what is behind it: the text follows.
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
    // Always at the back.
    [button sendSubviewToBack:glass];
    glass.layer.cornerRadius = cornerRadius;
    button.backgroundColor = [UIColor clearColor];
    return YES;
}
