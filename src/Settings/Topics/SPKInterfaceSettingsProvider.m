#import "SPKInterfaceSettingsProvider.h"

#import <AVKit/AVKit.h>

#import "../../Shared/ActionButton/ActionButtonCore.h"
#import "../../Shared/Fonts/SPKFontManager.h"
#import "../../Shared/MediaPreview/SPKFullScreenImageViewController.h"
#import "../../Shared/UI/SPKChrome.h"
#import "../../Utils.h"
#import "../SPKActionSectionIconPickerViewController.h"
#import "../SPKAppIconCatalog.h"
#import "../SPKAppIconPickerViewController.h"
#import "../SPKFontPickerViewController.h"
#import "../SPKPreferenceAvailability.h"
#import "../SPKPreferences.h"
#import "../SPKTabEditorViewController.h"
#import "../SPKTopicSettingsSupport.h"
#import "SPKNotificationSettingsProvider.h"

@implementation SPKInterfaceSettingsProvider

+ (NSDictionary *)tabBarSection {
    // Layout, visible tabs, order, Saved, launch tab and swipe live on one page
    // that applies them together.
    SPKSetting *tabEditor = [SPKSetting navigationCellWithTitle:@"Tab editor"
                                                       subtitle:nil
                                                           icon:SPKSettingsIcon(@"edit")
                                                 viewController:[SPKTabEditorViewController new]];
    tabEditor.accessoryTextProvider = ^NSString * {
        return SPKTabEditorLayoutSummary();
    };
    tabEditor.searchKeywords = @"tab bar hide tabs order layout classic custom standard alternate saved launch tab swipe between tabs messages only single";

    // The tab bar only follows this choice once its glass is gone (LiquidGlass.xm).
    SPKSetting *whenScrolling = [SPKSetting menuCellWithTitle:@"When scrolling"
                                                         icon:SPKSettingsIcon(@"arrow_down")
                                                         menu:SPKLiquidGlassTabBarStateMenu()];
    whenScrolling.defaultsKey = kSPKPrefInterfaceLiquidGlassTabBarMode;
    whenScrolling.enabledProvider = ^BOOL {
        return [SPKUtils getBoolPref:kSPKPrefInterfaceDisableLiquidGlass];
    };
    whenScrolling.requirementText = @"Turn on Disable Liquid Glass";
    whenScrolling.helpText = @"What the tab bar does as you scroll: Default follows Instagram, Always shown keeps it in place, Hide slides it away.";
    whenScrolling.searchKeywords = @"hide on scroll tab bar behavior fixed";

    SPKSetting *swipeUp = [SPKSetting switchCellWithTitle:@"Swipe up to switch account"
                                                     icon:SPKSettingsIcon(@"user_circle")
                                              defaultsKey:@"interface_swipe_up_accounts"];
    swipeUp.helpText = @"Swipe up on the tab bar to open Instagram's list of your accounts.";
    swipeUp.searchKeywords = @"account switcher gesture change profile multiple accounts";

    return SPKTopicSection(@"Tab bar", @[ tabEditor, whenScrolling, swipeUp ], nil);
}

+ (NSDictionary *)appearanceSection {
    SPKSetting *appFont = [SPKSetting navigationCellWithTitle:@"App font"
                                                     subtitle:nil
                                                         icon:SPKSettingsIcon(@"text")
                                               viewController:[[SPKFontPickerViewController alloc] init]];
    appFont.accessoryTextProvider = ^NSString * {
        return [SPKFontManager selectedFamilyName] ?: @"Default";
    };
    appFont.helpText = @"Replaces the default font app-wide with one you import (.otf, .ttf or .ttc).";
    appFont.searchKeywords = @"font typeface import otf ttf custom";

    // Dark palette and its glass tint: both apply at launch.
    SPKSetting *oledDarkMode = [SPKSetting switchCellWithTitle:@"Pure black dark mode"
                                                          icon:SPKSettingsIcon(@"moon")
                                                   defaultsKey:@"interface_oled_dark_mode"
                                               requiresRestart:YES];
    oledDarkMode.helpText = @"Makes Instagram's dark mode pure black, sheets included; message bubbles and search fields stay a shade lighter. Only applies in dark mode. Turning this on reveals Pure black glass.";
    oledDarkMode.searchKeywords = @"oled black amoled dark mode theme";
    oledDarkMode.reloadsTableOnSwitchChange = YES;

    SPKSetting *blackGlass = [SPKSetting switchCellWithTitle:@"Pure black glass"
                                                        icon:SPKSettingsIcon(@"moon_filled")
                                                 defaultsKey:@"interface_oled_black_glass"
                                             requiresRestart:YES];
    blackGlass.helpText = @"Keeps Liquid Glass elements, such as the tab bar, pure black. Off gives them a dark gray tint so they stand out.";
    blackGlass.searchKeywords = @"black glass oled liquid glass tint tab bar";
    blackGlass.hiddenProvider = ^BOOL {
        return !SPKPrefIsAvailable(@"interface_oled_black_glass") || ![SPKUtils getBoolPref:@"interface_oled_dark_mode"];
    };
    blackGlass.requirementText = @"Turn on Pure black dark mode";

    // One switch on every iOS: taking the glass away is the useful direction now
    // that Instagram ships it to everyone.
    SPKSetting *disableGlass = [SPKSetting switchCellWithTitle:@"Disable Liquid Glass"
                                                          icon:SPKSettingsIcon(@"aura")
                                                   defaultsKey:kSPKPrefInterfaceDisableLiquidGlass
                                               requiresRestart:YES];
    disableGlass.helpText = @"Brings back the solid tab bar and navigation from before iOS 26.";
    disableGlass.searchKeywords = @"liquid glass revert old solid tab bar pill";
    // When scrolling, in Tab bar, waits on this switch.
    disableGlass.reloadsTableOnSwitchChange = YES;

    SPKSetting *scrollEdge = [SPKSetting menuCellWithTitle:@"Top bar edge"
                                                      icon:SPKSettingsIcon(@"blend")
                                                      menu:SPKScrollEdgeStyleMenu()];
    scrollEdge.defaultsKey = kSPKPrefInterfaceScrollEdgeStyle;
    scrollEdge.helpText = @"How content meets the top bar as you scroll: Default follows iOS, Soft blurs it progressively, Hard ends it at a solid line. Off lets Instagram remove the effect and needs a restart.";
    scrollEdge.searchKeywords = @"scroll edge effect progressive blur top bar soft hard";

    return SPKTopicSection(@"Appearance", @[ appFont, oledDarkMode, blackGlass, disableGlass, scrollEdge ], nil);
}

+ (NSDictionary *)appSection {
    SPKAppIconPickerViewController *iconPicker = [[SPKAppIconPickerViewController alloc] initWithSelectedIdentifier:[SPKAppIconCatalog currentAppIconIdentifier]
                                                                                                           onSelect:nil];
    SPKSetting *appIcon = [SPKSetting navigationCellWithTitle:@"App icon"
                                                     subtitle:nil
                                                         icon:SPKSettingsIcon(@"app")
                                               viewController:iconPicker];
    appIcon.accessoryTextProvider = ^NSString * {
        SPKAppIconItem *currentIcon = [SPKAppIconCatalog currentAppIcon];
        return currentIcon.displayName.length > 0 ? currentIcon.displayName : @"Default";
    };
    appIcon.helpText = @"Only icons that ship inside the installed Instagram app can be used.";
    appIcon.searchKeywords = @"alternate icons bundle";

    SPKSetting *ignoreLogoHold = [SPKSetting switchCellWithTitle:@"Ignore hold on logo"
                                                            icon:SPKSettingsIcon(@"circle_off")
                                                     defaultsKey:@"feed_disable_appicon_gesture"];
    ignoreLogoHold.helpText = @"Holding the Instagram logo in Home no longer opens Instagram's icon picker. PrimeGram's own picker is App icon.";
    ignoreLogoHold.searchKeywords = @"disable app icon gesture logo long press picker";

    SPKSetting *disableHaptics = [SPKSetting switchCellWithTitle:@"Disable haptics"
                                                            icon:SPKSettingsIcon(@"haptics")
                                                     defaultsKey:@"general_disable_haptics"];
    disableHaptics.searchKeywords = @"app vibration vibrations taptic feedback";

    return SPKTopicSection(@"App", @[ appIcon, ignoreLogoHold, disableHaptics ], nil);
}

+ (NSDictionary *)fullScreenSection {
    SPKSetting *startMuted = [SPKSetting switchCellWithTitle:@"Start videos muted"
                                                        icon:SPKSettingsIcon(@"volume_off")
                                                 defaultsKey:@"feed_expanded_vid_start_muted"];
    startMuted.helpText = @"A video opened full screen starts with no sound.";
    startMuted.searchKeywords = @"expand videos muted sound full screen";

    SPKSetting *showMediaInfo = [SPKSetting switchCellWithTitle:@"Show media info"
                                                           icon:SPKSettingsIcon(@"info")
                                                    defaultsKey:@"general_preview_show_metadata"];
    showMediaInfo.searchKeywords = @"author date overlay metadata";

    SPKSetting *selectText = [SPKSetting switchCellWithTitle:@"Select text in photos"
                                                        icon:SPKSettingsIcon(@"caption")
                                                 defaultsKey:@"general_preview_live_text"];
    selectText.helpText = @"Recognizes text in the expanded photo and adds a button to select and copy it.";
    selectText.searchKeywords = @"live text copy ocr recognize";
    selectText.hiddenProvider = ^BOOL {
        return !SPKLiveTextIsSupported();
    };

    SPKSetting *pictureInPicture = [SPKSetting switchCellWithTitle:@"Picture in Picture"
                                                              icon:SPKSettingsSystemIcon(@"pip", SPKSettingsCellIconPointSize, UIImageSymbolWeightRegular)
                                                       defaultsKey:@"general_preview_allow_pip"];
    pictureInPicture.helpText = @"Expanded videos keep playing in a floating window when you leave the viewer or the app.";
    pictureInPicture.searchKeywords = @"pip floating window video background";
    pictureInPicture.hiddenProvider = ^BOOL {
        return ![AVPictureInPictureController isPictureInPictureSupported];
    };

    return SPKTopicSection(@"Full screen", @[ startMuted, showMediaInfo, selectText, pictureInPicture ], nil);
}

+ (NSDictionary *)sparkleSection {
    // Sparkle's own look, on by default. It decides how Sparkle's menus and
    // confirmations are drawn, so it lives here rather than on any one button.
    SPKSetting *sparkleLook = [SPKSetting switchCellWithTitle:@"PrimeGram menu style"
                                                         icon:SPKSettingsIcon(@"list")
                                                  defaultsKey:kSPKPrefSparkleAppearance];
    sparkleLook.helpText = @"Draws PrimeGram's menus and confirmations in its own material, with a line between every row. Off leaves them to Instagram and iOS.";
    sparkleLook.searchKeywords = @"primegram style menu action button confirmation dialog alert native";

    SPKActionSectionIconPickerViewController *iconPicker =
        [[SPKActionSectionIconPickerViewController alloc] initWithSelectedIconName:SPKActionButtonOpenMenuIconName()
                                                                          onSelect:^(NSString *iconName) {
                                                                              SPKPreferenceSetObject(iconName.length > 0 ? iconName : @"action", @"general_action_btn_default_menu_icon");
                                                                              [[NSNotificationCenter defaultCenter] postNotificationName:SPKActionButtonConfigurationDidChangeNotification object:nil];
                                                                          }];
    iconPicker.title = @"Menu icon";
    SPKSetting *menuIcon = [SPKSetting navigationCellWithTitle:@"Menu icon"
                                                      subtitle:nil
                                                          icon:SPKSettingsIcon(@"action")
                                                viewController:iconPicker];
    // The row's icon mirrors the chosen glyph, so the catalog name is not repeated as text.
    menuIcon.iconProvider = ^UIImage * {
        return SPKSettingsIcon(SPKActionButtonOpenMenuIconName());
    };
    menuIcon.helpText = @"The icon of an action button whose tap opens the menu, and of the PrimeGram button on the Instants camera.";
    menuIcon.searchKeywords = @"glyph action button open menu icon";

    SPKSetting *showDateInMenu = [SPKSetting switchCellWithTitle:@"Show post date in menu"
                                                            icon:SPKSettingsIcon(@"calendar")
                                                     defaultsKey:@"general_action_btn_show_date"];
    showDateInMenu.helpText = @"Shows when the post was published at the top of the action button's menu.";
    showDateInMenu.searchKeywords = @"show date in menu timestamp posted exact time";

    SPKSetting *hideOnCapture = [SPKSetting switchCellWithTitle:@"Hide PrimeGram in screenshots"
                                                           icon:SPKSettingsIcon(@"eye_off")
                                                    defaultsKey:@"interface_hide_ui_on_capture"];
    hideOnCapture.switchChangeHandler = ^(BOOL isOn) {
        [[NSUserDefaults standardUserDefaults] setBool:isOn forKey:@"interface_hide_ui_on_capture"];
        [[NSNotificationCenter defaultCenter] postNotificationName:SPKHideUIOnCapturePreferenceDidChangeNotification object:nil];
    };
    hideOnCapture.helpText = @"PrimeGram's interface vanishes from screenshots, screen recordings and mirroring.";
    hideOnCapture.searchKeywords = @"hide controls on capture screenshot recording mirror redact";

    SPKSetting *banners = [SPKSetting navigationCellWithTitle:@"Banners"
                                                     subtitle:nil
                                                         icon:SPKSettingsIcon(@"notification")
                                                  navSections:[SPKNotificationSettingsProvider sections]];
    banners.helpText = @"The banners PrimeGram shows when something finishes or fails, and what Instagram's own banners reveal.";
    banners.searchKeywords = @"notifications toast pill";

    return SPKTopicSection(@"PrimeGram", @[ sparkleLook, menuIcon, showDateInMenu, hideOnCapture, banners ], nil);
}

+ (SPKSetting *)rootSetting {
    return SPKTopicNavigationSetting(@"Interface", @"interface", 24.0, @[
        [self tabBarSection],
        [self appearanceSection],
        [self appSection],
        [self fullScreenSection],
        [self sparkleSection],
    ]);
}

@end
