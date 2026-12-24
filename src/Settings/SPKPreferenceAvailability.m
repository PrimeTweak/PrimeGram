#import "SPKPreferenceAvailability.h"

#import <UIKit/UIKit.h>

#import "../App/SPKFlexLoader.h"
#import "../Shared/MediaPreview/SPKFullScreenImageViewController.h"
#import "SPKPreferences.h"

static BOOL SPKIsIOSVersionAtLeast(NSString *version) {
    return [[[UIDevice currentDevice] systemVersion] compare:version options:NSNumericSearch] != NSOrderedAscending;
}

BOOL SPKPrefIsAvailable(NSString *key) {
    if (key.length == 0)
        return YES;

    // Available on every iOS: it also brings back the solid bars.
    if ([key isEqualToString:kSPKPrefInterfaceDisableLiquidGlass] ||
        [key isEqualToString:kSPKPrefInterfaceLiquidGlassTabBarMode]) {
        return YES;
    }

    // iOS 26 only.
    if ([key isEqualToString:kSPKPrefInterfaceScrollEdgeStyle]) {
        return SPKIsIOSVersionAtLeast(@"26.0");
    }

    if ([key isEqualToString:@"notifs_pill_liquid_glass"]) {
        return SPKIsIOSVersionAtLeast(@"26.0");
    }

    // iOS 26 only.
    if ([key isEqualToString:@"interface_oled_black_glass"]) {
        return SPKIsIOSVersionAtLeast(@"26.0");
    }

    // Needs iOS 16 and a recent iPhone.
    if ([key isEqualToString:@"general_preview_live_text"]) {
        return SPKLiveTextIsSupported();
    }

    if ([key isEqualToString:kSPKPrefInstantsDisableCameraControl]) {
        return SPKDeviceHasCameraControl();
    }

    if ([key hasPrefix:@"tools_flex_"]) {
        return SPKFlexIsBundled();
    }

    return YES;
}
