#import "../../Utils.h"

// Hides the Instagram Plus button in the list of viewers. It is recognized by its identifier,
// the same in every language.

static NSString *const kSPKAuraUpsellButtonIdentifier = @"aura_upsell_button";

static inline BOOL SPKHideViewerPlusButtonEnabled(void) {
    return [SPKUtils getBoolPref:@"stories_hide_ig_plus_button"];
}

%group SPKHideViewerPlusButtonHooks

%hook IGTapButton

- (void)setAccessibilityIdentifier:(NSString *)identifier {
    %orig(identifier);

    if ([identifier isEqualToString:kSPKAuraUpsellButtonIdentifier] && SPKHideViewerPlusButtonEnabled()) {
        self.hidden = YES;
    }
}

- (void)setHidden:(BOOL)hidden {
    // Instagram shows it again by itself.
    if (!hidden && SPKHideViewerPlusButtonEnabled() &&
        [self.accessibilityIdentifier isEqualToString:kSPKAuraUpsellButtonIdentifier]) {
        %orig(YES);
        return;
    }
    %orig(hidden);
}

%end

%end

void SPKInstallHideViewerPlusButtonHooksIfEnabled(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKHideViewerPlusButtonHooks);
    });
}
