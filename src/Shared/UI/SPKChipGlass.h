#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// YES on iOS 26+ with Liquid Glass and the system glass button configuration: glass capsules,
/// otherwise the solid fill fallback.
BOOL SPKChipGlassAvailable(void);

/// Turns a chip into a system Liquid Glass button (tinted when selected). Set title, glyph, font
/// and insets first and call again when selection or glyph changes. YES: the glass owns the
/// background and label colors; NO (pre-iOS 26): the caller applies its own fill and colors.
BOOL SPKChipApplyGlass(UIButton *chip, BOOL selected, CGFloat cornerRadius, UIColor *_Nullable selectedTint);

/// A static glass capsule behind a button that is not a selection chip: no touch response, the
/// button's content flips light/dark with the material. NO on pre-iOS 26 (caller keeps its fill).
BOOL SPKChipApplyStaticGlass(UIButton *button, CGFloat cornerRadius);

NS_ASSUME_NONNULL_END
