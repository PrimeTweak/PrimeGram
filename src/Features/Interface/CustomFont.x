#import "../../App/SPKStabilityGuard.h"
#import "../../InstagramHeaders.h"
#import "../../Shared/Fonts/SPKFontManager.h"
#import "../../Utils.h"

// Shows the imported font everywhere, in Instagram's texts and in iOS's own. Only the letters
// change, never the size. The logo, the story fonts and fixed-width numbers keep theirs.

static inline UIFont *SPKCustomFontReplace(UIFont *original, UIFontWeight weight, BOOL italic) {
    if (!original)
        return original;
    UIFont *replacement = [SPKFontManager fontOfSize:original.pointSize weight:weight italic:italic];
    return replacement ?: original;
}

// The weight of a font, so the replacement has the same one.
static UIFontWeight SPKCustomFontWeightOf(UIFont *font) {
    NSDictionary *traits = [font.fontDescriptor objectForKey:UIFontDescriptorTraitsAttribute];
    NSNumber *weight = traits[UIFontWeightTrait];
    return weight ? weight.doubleValue : UIFontWeightRegular;
}

static BOOL SPKCustomFontIsItalic(UIFont *font) {
    return (font.fontDescriptor.symbolicTraits & UIFontDescriptorTraitItalic) != 0;
}

%group SPKCustomFontHooks

%hook UIFont

#pragma mark - UIKit chrome

+ (UIFont *)systemFontOfSize:(CGFloat)size {
    return SPKCustomFontReplace(%orig, UIFontWeightRegular, NO);
}

+ (UIFont *)systemFontOfSize:(CGFloat)size weight:(UIFontWeight)weight {
    return SPKCustomFontReplace(%orig, weight, NO);
}

+ (UIFont *)boldSystemFontOfSize:(CGFloat)size {
    return SPKCustomFontReplace(%orig, UIFontWeightBold, NO);
}

+ (UIFont *)italicSystemFontOfSize:(CGFloat)size {
    return SPKCustomFontReplace(%orig, UIFontWeightRegular, YES);
}

// Follows the text size of iOS.
+ (UIFont *)preferredFontForTextStyle:(UIFontTextStyle)style {
    UIFont *original = %orig;
    return SPKCustomFontReplace(original, SPKCustomFontWeightOf(original), SPKCustomFontIsItalic(original));
}

+ (UIFont *)preferredFontForTextStyle:(UIFontTextStyle)style compatibleWithTraitCollection:(UITraitCollection *)traitCollection {
    UIFont *original = %orig;
    return SPKCustomFontReplace(original, SPKCustomFontWeightOf(original), SPKCustomFontIsItalic(original));
}

#pragma mark - Instagram's design system

+ (UIFont *)ig_systemFontOfSize:(CGFloat)size weight:(CGFloat)weight {
    return SPKCustomFontReplace(%orig, weight, NO);
}

+ (UIFont *)ig_systemFontOfSize:(CGFloat)size {
    return SPKCustomFontReplace(%orig, UIFontWeightRegular, NO);
}

+ (UIFont *)ig_lightSystemFontOfSize:(CGFloat)size {
    return SPKCustomFontReplace(%orig, UIFontWeightLight, NO);
}

+ (UIFont *)ig_mediumSystemFontOfSize:(CGFloat)size {
    return SPKCustomFontReplace(%orig, UIFontWeightMedium, NO);
}

+ (UIFont *)ig_semiboldSystemFontOfSize:(CGFloat)size {
    return SPKCustomFontReplace(%orig, UIFontWeightSemibold, NO);
}

+ (UIFont *)ig_boldSystemFontOfSize:(CGFloat)size {
    return SPKCustomFontReplace(%orig, UIFontWeightBold, NO);
}

+ (UIFont *)ig_heavySystemFontOfSize:(CGFloat)size {
    return SPKCustomFontReplace(%orig, UIFontWeightHeavy, NO);
}

+ (UIFont *)ig_italicSystemFontOfSize:(CGFloat)size {
    return SPKCustomFontReplace(%orig, UIFontWeightRegular, YES);
}

+ (UIFont *)ig_systemDynamicFontOfSize:(CGFloat)size {
    return SPKCustomFontReplace(%orig, UIFontWeightRegular, NO);
}

+ (UIFont *)ig_systemDynamicFontOfSize:(CGFloat)size weight:(CGFloat)weight {
    return SPKCustomFontReplace(%orig, weight, NO);
}

+ (UIFont *)ig_lightSystemDynamicFontOfSize:(CGFloat)size {
    return SPKCustomFontReplace(%orig, UIFontWeightLight, NO);
}

+ (UIFont *)ig_semiboldSystemDynamicFontOfSize:(CGFloat)size {
    return SPKCustomFontReplace(%orig, UIFontWeightSemibold, NO);
}

+ (UIFont *)ig_boldSystemDynamicFontOfSize:(CGFloat)size {
    return SPKCustomFontReplace(%orig, UIFontWeightBold, NO);
}

+ (UIFont *)ig_heavySystemDynamicFontOfSize:(CGFloat)size {
    return SPKCustomFontReplace(%orig, UIFontWeightHeavy, NO);
}

%end

%end

// Installed at launch, since a label keeps the font it was created with. The option is read
// each time. "Disable All Settings" keeps it out.
%ctor {
    if ([NSUserDefaults.standardUserDefaults boolForKey:@"tools_disable_all"] || SPKStabilityGuardIsSafeStartupMode())
        return;
    %init(SPKCustomFontHooks);
}
