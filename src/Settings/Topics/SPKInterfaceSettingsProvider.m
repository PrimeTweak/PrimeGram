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
    // Everything about the tab bar, on one page.
    SPKSetting *tabEditor = [SPKSetting navigationCellWithTitle:@"Tab editor"
                                                       subtitle:nil
                                                           icon:SPKSettingsIcon(@"edit")
                                                 viewController:[SPKTabEditorViewController new]];
    tabEditor.accessoryTextProvider = ^NSString * {
        return SPKTabEditorLayoutSummary();
    };
    tabEditor.searchKeywords = @"tab bar hide tabs order layout classic custom standard alternate saved launch tab swipe between tabs messages only single feed reels explore profile create";

    // Works only with the glass tab bar.
    SPKSetting *whenScrolling = [SPKSetting menuCellWithTitle:@"When scrolling"
                                                         icon:SPKSettingsIcon(@"arrow_down")
                                                         menu:SPKLiquidGlassTabBarStateMenu()];
    whenScrolling.defaultsKey = kSPKPrefInterfaceLiquidGlassTabBarMode;
    whenScrolling.enabledProvider = ^BOOL {
        return ![SPKUtils getBoolPref:kSPKPrefInterfaceDisableLiquidGlass];
    };
    whenScrolling.requirementText = @"Turn on Liquid Glass";
    whenScrolling.helpText = @"What the tab bar does as you scroll: Default follows Instagram, Always shown keeps it in place, Hide slides it away.";
    whenScrolling.searchKeywords = @"hide on scroll tab bar behavior fixed";

    SPKSetting *swipeUp = SPKSwitchSetting(@"Swipe up to switch account", @"user_circle", @"interface_swipe_up_accounts");
    swipeUp.helpText = @"Swipe up on the tab bar to open Instagram's list of your accounts.";
    swipeUp.searchKeywords = @"account switcher gesture change profile multiple accounts";
    SPKSettingApplyState(swipeUp, @"On the tab bar", nil);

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

    // Both apply at launch.
    SPKSetting *blackGlass = SPKSwitchSetting(@"Pure black glass", @"moon_filled", @"interface_oled_black_glass");
    blackGlass.icon = SPKSettingsSystemIcon(@"drop.fill", SPKSettingsCellIconPointSize, UIImageSymbolWeightRegular);
    blackGlass.requiresRestart = YES;
    blackGlass.helpText = @"Keeps Liquid Glass elements, such as the tab bar, pure black. Off gives them a dark gray tint so they stand out.";
    blackGlass.searchKeywords = @"black glass oled liquid glass tint tab bar";
    SPKSettingsApplyCondition(@[ blackGlass ], @"Turn on Pure black dark mode", ^BOOL {
        return SPKPrefIsAvailable(@"interface_oled_black_glass") && [SPKUtils getBoolPref:@"interface_oled_dark_mode"];
    });
    SPKSetting *pureBlack = SPKSwitchSetting(@"Pure black dark mode", @"moon", @"interface_oled_dark_mode");
    pureBlack.requiresRestart = YES;
    pureBlack.helpText = @"Makes Instagram's dark mode pure black, sheets included; message bubbles and search fields stay a shade lighter.";
    pureBlack.searchKeywords = @"oled black amoled dark mode theme";
    SPKSettingApplyState(pureBlack, @"Only in dark mode", nil);
    SPKSettingApplyPanel(pureBlack, @[ blackGlass ], NO, ^NSArray * {
        return @[ SPKTopicSection(@"", @[ blackGlass ], nil) ];
    });

    // The glass can be turned off on every iOS.
    SPKSetting *liquidGlass = SPKVisibleSwitchSetting(@"Liquid Glass", @"aura", kSPKPrefInterfaceDisableLiquidGlass, @"disable liquid glass revert old solid tab bar pill");
    liquidGlass.icon = SPKSettingsSystemIcon(@"drop", SPKSettingsCellIconPointSize, UIImageSymbolWeightRegular);
    liquidGlass.requiresRestart = YES;
    liquidGlass.helpText = @"Off brings back the solid tab bar and navigation from before iOS 26.";
    SPKSettingApplyState(liquidGlass, @"Follows iOS", @"Solid bars, as before iOS 26");

    SPKSetting *scrollEdge = [SPKSetting menuCellWithTitle:@"Top bar edge"
                                                      icon:SPKSettingsIcon(@"blend")
                                                      menu:SPKScrollEdgeStyleMenu()];
    scrollEdge.defaultsKey = kSPKPrefInterfaceScrollEdgeStyle;
    scrollEdge.helpText = @"How content meets the top bar as you scroll: Default follows iOS, Soft blurs it progressively, Hard ends it at a solid line. Off lets Instagram remove the effect and needs a restart.";
    scrollEdge.searchKeywords = @"scroll edge effect progressive blur top bar soft hard";

    return SPKTopicSection(@"Appearance", @[ appFont, appIcon, pureBlack, liquidGlass, scrollEdge ], nil);
}

+ (SPKSetting *)fullScreenViewerSetting {
    SPKSetting *startMuted = SPKSwitchSetting(@"Start muted", @"volume_off", @"feed_expanded_vid_start_muted");
    startMuted.helpText = @"A video opened full screen starts with no sound.";
    startMuted.searchKeywords = @"start videos muted expand sound full screen";

    SPKSetting *mediaInfo = SPKSwitchSetting(@"Media info", @"info", @"general_preview_show_metadata");
    mediaInfo.helpText = @"Shows who posted it and when, over the photo or video.";
    mediaInfo.searchKeywords = @"show media info author date overlay metadata";

    SPKSetting *selectText = SPKSwitchSetting(@"Select text", @"text", @"general_preview_live_text");
    selectText.helpText = @"Recognizes text in the photo and adds a button to select and copy it.";
    selectText.searchKeywords = @"select text in photos live text copy ocr recognize";
    selectText.hiddenProvider = ^BOOL {
        return !SPKLiveTextIsSupported();
    };

    SPKSetting *pictureInPicture = [SPKSetting switchCellWithTitle:@"Picture in Picture"
                                                              icon:SPKSettingsSystemIcon(@"pip", SPKSettingsCellIconPointSize, UIImageSymbolWeightRegular)
                                                       defaultsKey:@"general_preview_allow_pip"];
    pictureInPicture.helpText = @"Videos keep playing in a floating window when you leave the viewer or the app.";
    pictureInPicture.searchKeywords = @"pip floating window video background";
    pictureInPicture.hiddenProvider = ^BOOL {
        return ![AVPictureInPictureController isPictureInPictureSupported];
    };

    return SPKGroupSetting(@"Full screen viewer", @"zoom", SPKGroupWordingTools, @[ startMuted, mediaInfo, selectText, pictureInPicture ]);
}

+ (NSDictionary *)appSection {
    SPKSetting *haptics = SPKVisibleSwitchSetting(@"Haptics", @"haptics", @"general_disable_haptics", @"disable haptics app vibration vibrations taptic feedback");
    haptics.icon = SPKSettingsHapticsIcon();
    SPKSettingApplyState(haptics, @"The phone vibrates as you tap", @"Nothing vibrates");

    SPKSetting *holdLogo = SPKVisibleSwitchSetting(@"Hold logo", @"hand", @"feed_disable_appicon_gesture", @"ignore hold on logo disable app icon gesture long press picker");
    holdLogo.helpText = @"Off, holding the Instagram logo in Home no longer opens Instagram's icon picker. PrimeGram's own picker is App icon.";
    SPKSettingApplyState(holdLogo, @"Opens Instagram's icon picker", @"Opens nothing");

    return SPKTopicSection(@"App", @[ [self fullScreenViewerSetting], haptics, holdLogo ], nil);
}

// The look of the tweak's menus and dialogs, on by default.
+ (SPKSetting *)menuStyleSetting {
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
    // The row shows the chosen icon.
    menuIcon.iconProvider = ^UIImage * {
        return SPKSettingsIcon(SPKActionButtonOpenMenuIconName());
    };
    menuIcon.helpText = @"The icon of an action button whose tap opens the menu, and of the PrimeGram button on the Instants camera.";
    menuIcon.searchKeywords = @"glyph action button open menu icon";

    SPKSetting *showDate = SPKSwitchSetting(@"Show post date", @"calendar", @"general_action_btn_show_date");
    showDate.helpText = @"Shows when the post was published at the top of the action button's menu.";
    showDate.searchKeywords = @"show date in menu timestamp posted exact time";

    SPKSetting *menuStyle = SPKSwitchSetting(@"PrimeGram menu style", @"list", kSPKPrefSparkleAppearance);
    menuStyle.helpText = @"Draws PrimeGram's menus and confirmations in its own material, with a line between every row. Off leaves them to Instagram and iOS.";
    menuStyle.searchKeywords = @"primegram style menu action button confirmation dialog alert native";
    SPKSettingApplyState(menuStyle, @"PrimeGram's own look", @"Instagram's look");
    // Both options apply to either look.
    return SPKSettingApplyPanel(menuStyle, @[ menuIcon, showDate ], NO, ^NSArray * {
        return @[ SPKTopicSection(@"", @[ menuIcon, showDate ], nil) ];
    });
}

+ (NSDictionary *)primeGramSection {
    SPKSetting *inScreenshots = SPKVisibleSwitchSetting(@"Visible in screenshots", @"eye", @"interface_hide_ui_on_capture", @"hide primegram in screenshots controls on capture screenshot recording mirror redact");
    inScreenshots.icon = SPKSettingsSystemIcon(@"camera.viewfinder", SPKSettingsCellIconPointSize, UIImageSymbolWeightRegular);
    inScreenshots.action = ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:SPKHideUIOnCapturePreferenceDidChangeNotification object:nil];
    };
    inScreenshots.helpText = @"Off, PrimeGram's interface vanishes from screenshots, screen recordings and mirroring.";
    SPKSettingApplyState(inScreenshots, @"PrimeGram shows in captures", @"Hidden from captures");

    SPKSetting *banners = [SPKSetting navigationCellWithTitle:@"Banners"
                                                     subtitle:nil
                                                         icon:SPKSettingsIcon(@"notification")
                                                  navSections:[SPKNotificationSettingsProvider sections]];
    banners.helpText = @"The banners PrimeGram shows when something finishes or fails, and what Instagram's own banners reveal.";
    banners.searchKeywords = @"notifications toast pill";

    return SPKTopicSection(@"PrimeGram", @[ [self menuStyleSetting], inScreenshots, banners ], nil);
}

+ (SPKSetting *)rootSetting {
    return SPKTopicNavigationSetting(@"Interface", @"interface", 24.0, @[
        [self tabBarSection],
        [self appearanceSection],
        [self appSection],
        [self primeGramSection],
    ]);
}

@end
