#import "../../AssetUtils.h"
#import "../../Utils.h"

// Replaces the Meta AI search icon with the plain one of the same size, when Meta AI is hidden
// in search. Icons are recognized by name while they load.

static inline BOOL SPKSearchIconRemapActive(void) {
    return [SPKUtils getBoolPref:@"general_hide_meta_ai_explore"];
}

static BOOL SPKNameIsGenAISearchIcon(NSString *name) {
    return [name isKindOfClass:[NSString class]] &&
           [name containsString:@"gen_ai"] &&
           [name containsString:@"search"];
}

static NSString *SPKPlainSearchIconName(NSString *genAIName) {
    // For example "ig_icon_search_gen_ai_pano_outline_20" becomes
    // "ig_icon_search_pano_outline_20".
    return [genAIName stringByReplacingOccurrencesOfString:@"_gen_ai" withString:@""];
}

%group SPKSearchBarIconRemapHooks

%hook UIImage

+ (UIImage *)imageNamed:(NSString *)name inBundle:(NSBundle *)bundle compatibleWithTraitCollection:(UITraitCollection *)traitCollection {
    // The name first, since it rarely matches.
    if (SPKNameIsGenAISearchIcon(name) && SPKSearchIconRemapActive()) {
        NSString *plain = SPKPlainSearchIconName(name);
        UIImage *replacement = %orig(plain, bundle, traitCollection)
                                   ?: %orig(plain, nil, traitCollection)
                                      ?
                                      : [SPKAssetUtils instagramIconNamed:@"search"];
        if (replacement)
            return replacement;
    }
    return %orig;
}

+ (UIImage *)imageNamed:(NSString *)name inBundle:(NSBundle *)bundle withConfiguration:(UIImageConfiguration *)configuration {
    if (SPKNameIsGenAISearchIcon(name) && SPKSearchIconRemapActive()) {
        NSString *plain = SPKPlainSearchIconName(name);
        UIImage *replacement = %orig(plain, bundle, configuration)
                                   ?: %orig(plain, nil, configuration)
                                      ?
                                      : [SPKAssetUtils instagramIconNamed:@"search"];
        if (replacement)
            return replacement;
    }
    return %orig;
}

+ (UIImage *)imageNamed:(NSString *)name {
    if (SPKNameIsGenAISearchIcon(name) && SPKSearchIconRemapActive()) {
        NSString *plain = SPKPlainSearchIconName(name);
        UIImage *replacement = %orig(plain) ?: [SPKAssetUtils instagramIconNamed:@"search"];
        if (replacement)
            return replacement;
    }
    return %orig;
}

%end

%end

void SPKInstallSearchBarIconRemapHooksIfNeeded(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKSearchBarIconRemapHooks);
    });
}
