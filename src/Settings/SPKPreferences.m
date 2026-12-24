#import "SPKPreferences.h"
#import <sys/sysctl.h>

// A key of its own: the older one meant the opposite.
NSString *const kSPKPrefInterfaceDisableLiquidGlass = @"interface_disable_liquid_glass";

// The tweak's own look for its menus and dialogs. Off, they use the look of Instagram and iOS.
NSString *const kSPKPrefSparkleAppearance = @"action_button_sparkle_menu";
NSString *const kSPKPrefInterfaceLiquidGlassTabBarMode = @"interface_liquid_glass_tabbar_mode";
NSString *const kSPKPrefInterfaceScrollEdgeStyle = @"interface_scroll_edge_style";
NSNotificationName const SPKScrollEdgeStyleDidChangeNotification = @"SPKScrollEdgeStyleDidChangeNotification";
NSString *const kSPKPrefInstantsDisableCameraControl = @"instants_disable_camera_control";

NSString *SPKPrefActionButtonConfigKey(NSString *topicKey) {
    return [NSString stringWithFormat:@"%@_action_btn_cfg", topicKey ?: @""];
}

NSString *SPKPrefActionButtonDefaultActionKey(NSString *topicKey) {
    return [NSString stringWithFormat:@"%@_action_btn_default_action", topicKey ?: @""];
}

NSString *SPKPrefActionButtonBulkDownloadKey(NSString *topicKey) {
    return [NSString stringWithFormat:@"%@_action_btn_bulk_download_actions", topicKey ?: @""];
}

NSString *SPKPrefActionButtonBulkCopyKey(NSString *topicKey) {
    return [NSString stringWithFormat:@"%@_action_btn_bulk_copy_actions", topicKey ?: @""];
}

// One switch per group of notifications.
NSString *SPKPrefNotificationSectionKey(NSString *sectionIdentifier) {
    return [NSString stringWithFormat:@"notifs_section_%@", sectionIdentifier ?: @""];
}

BOOL SPKDeviceHasCameraControl(void) {
    static BOOL hasCameraControl = NO;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        char machine[64] = {0};
        size_t size = sizeof(machine);
        if (sysctlbyname("hw.machine", machine, &size, NULL, 0) != 0 || machine[0] == '\0') {
            return;
        }
        NSString *model = [NSString stringWithUTF8String:machine];

        // The iPhone 16e and 17e have no such button.
        static NSSet<NSString *> *cameraControlModels;
        cameraControlModels = [NSSet setWithArray:@[
            @"iPhone17,1", // iPhone 16 Pro
            @"iPhone17,2", // iPhone 16 Pro Max
            @"iPhone17,3", // iPhone 16
            @"iPhone17,4", // iPhone 16 Plus
            @"iPhone18,1", // iPhone 17 Pro
            @"iPhone18,2", // iPhone 17 Pro Max
            @"iPhone18,3", // iPhone 17
            @"iPhone18,4", // iPhone Air
            @"iPhone19,2", // iPhone 18 Pro
            @"iPhone19,3", // iPhone 18 Pro Max
            @"iPhone19,4", // iPhone Duo
        ]];
        hasCameraControl = [cameraControlModels containsObject:model];
    });
    return hasCameraControl;
}
