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
    tabEditor.searchKeywords = @"tab bar hide tabs order layout classic custom standard alternate saved launch tab swipe between tabs messages only single feed reels explore profile create when scrolling hide on scroll behavior fixed";
    tabEditor.pageKeys = SPKTabEditorKeys();
    tabEditor.searchSectionsProvider = ^NSArray * {
        return SPKTabEditorSearchSections();
    };

    return SPKTopicSection(@"Tab bar", @[ tabEditor ], nil);
}

+ (NSDictionary *)appearanceSection {
    SPKSetting *appFont = [SPKSetting navigationCellWithTitle:@"App font"
                                                     subtitle:nil
                                                         icon:SPKSettingsIcon(@"text")
                                               viewController:[[SPKFontPickerViewController alloc] init]];
    appFont.accessoryTextProvider = ^NSString * {
        return [SPKFontManager selectedFamilyName] ?: @"Default";
    };
    appFont.helpText = @"Changes the font of Instagram. You can import a .otf, .ttf or .ttc file.";
    appFont.pageKeys = @[ kSPKPrefInterfaceCustomFont ];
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
    appIcon.helpText = @"Changes the app icon to another one that comes with Instagram.";
    appIcon.pageKeys = @[ @"general_app_icon_identifier" ];
    appIcon.searchKeywords = @"alternate icons bundle";

    // Both apply at launch.
    SPKSetting *blackGlass = SPKSwitchSetting(@"Pure black glass", @"moon_filled", @"interface_oled_black_glass");
    blackGlass.icon = SPKSettingsSystemIcon(@"drop.fill", SPKSettingsCellIconPointSize, UIImageSymbolWeightRegular);
    blackGlass.requiresRestart = YES;
    blackGlass.helpText = @"Makes the glass pure black instead of dark gray.";
    SPKSettingApplyState(blackGlass, @"The glass is pure black", @"The glass is dark gray");
    blackGlass.searchKeywords = @"black glass oled liquid glass tint tab bar";
    SPKSettingsApplyCondition(@[ blackGlass ], @"Turn on Pure black dark mode", ^BOOL {
        return SPKPrefIsAvailable(@"interface_oled_black_glass") && [SPKUtils getBoolPref:@"interface_oled_dark_mode"];
    });
    SPKSetting *pureBlack = SPKSwitchSetting(@"Pure black dark mode", @"moon", @"interface_oled_dark_mode");
    pureBlack.helpText = @"Makes dark mode pure black. Message bubbles and search fields stay a little lighter.";
    pureBlack.requiresRestart = YES;
    pureBlack.searchKeywords = @"oled black amoled dark mode theme";
    SPKSettingApplyState(pureBlack, @"Dark mode is pure black", @"Dark mode is Instagram's own");
    SPKSettingApplyPanel(pureBlack, @[ blackGlass ], NO, ^NSArray * {
        return @[ SPKTopicSection(@"", @[ blackGlass ], nil) ];
    });

    // The glass can be turned off on every iOS.
    SPKSetting *liquidGlass = SPKVisibleSwitchSetting(@"Liquid Glass", @"aura", kSPKPrefInterfaceDisableLiquidGlass, @"disable liquid glass revert old solid tab bar pill");
    liquidGlass.icon = SPKSettingsSystemIcon(@"drop", SPKSettingsCellIconPointSize, UIImageSymbolWeightRegular);
    liquidGlass.requiresRestart = YES;
    liquidGlass.helpText = @"Shows the glass bars of iOS 26 instead of solid ones.";
    SPKSettingApplyState(liquidGlass, @"Glass bars, as in iOS 26", @"Solid bars, as before iOS 26");

    SPKSetting *scrollEdge = [SPKSetting menuCellWithTitle:@"Top bar edge"
                                                      icon:SPKSettingsIcon(@"blend")
                                                      menu:SPKScrollEdgeStyleMenu()];
    scrollEdge.defaultsKey = kSPKPrefInterfaceScrollEdgeStyle;
    scrollEdge.helpText = @"Chooses how the content meets the top bar: Soft blurs it, Hard draws a line, Automatic follows iOS, Default follows Instagram.";
    scrollEdge.searchKeywords = @"scroll edge effect progressive blur top bar soft hard";

    return SPKTopicSection(@"Appearance", @[ appFont, appIcon, pureBlack, liquidGlass, scrollEdge ], nil);
}

+ (SPKSetting *)fullScreenViewerSetting {
    SPKSetting *startMuted = SPKSwitchSetting(@"Start muted", @"volume_off", @"feed_expanded_vid_start_muted");
    startMuted.helpText = @"Starts full screen videos without sound.";
    startMuted.searchKeywords = @"start videos muted expand sound full screen";

    SPKSetting *mediaInfo = SPKSwitchSetting(@"Media info", @"info", @"general_preview_show_metadata");
    mediaInfo.helpText = @"Shows who posted the photo or video, and when.";
    mediaInfo.searchKeywords = @"show media info author date overlay metadata";

    SPKSetting *selectText = SPKSwitchSetting(@"Select text", @"text", @"general_preview_live_text");
    selectText.helpText = @"Lets you select and copy the text in a photo.";
    selectText.searchKeywords = @"select text in photos live text copy ocr recognize";
    selectText.hiddenProvider = ^BOOL {
        return !SPKLiveTextIsSupported();
    };

    SPKSetting *pictureInPicture = [SPKSetting switchCellWithTitle:@"Picture in Picture"
                                                              icon:SPKSettingsSystemIcon(@"pip", SPKSettingsCellIconPointSize, UIImageSymbolWeightRegular)
                                                       defaultsKey:@"general_preview_allow_pip"];
    pictureInPicture.helpText = @"Keeps a video playing in a small window when you leave Instagram.";
    pictureInPicture.searchKeywords = @"pip floating window video background";
    pictureInPicture.hiddenProvider = ^BOOL {
        return ![AVPictureInPictureController isPictureInPictureSupported];
    };

    SPKSetting *viewer = SPKGroupSetting(@"Full screen viewer", @"zoom", SPKGroupWordingTools, @[ startMuted, mediaInfo, selectText, pictureInPicture ]);
    viewer.helpText = @"Adds tools to photos and videos opened full screen.";
    return viewer;
}

+ (NSDictionary *)appSection {
    SPKSetting *haptics = SPKVisibleSwitchSetting(@"Haptics", @"haptics", @"general_disable_haptics", @"disable haptics app vibration vibrations taptic feedback");
    haptics.helpText = @"Makes the phone vibrate lightly as you use Instagram.";
    haptics.icon = SPKSettingsHapticsIcon();
    SPKSettingApplyState(haptics, @"The phone vibrates as you tap", @"Nothing vibrates");

    SPKSetting *holdLogo = SPKVisibleSwitchSetting(@"Hold logo to change icon", @"hand", @"feed_disable_appicon_gesture", @"ignore hold on logo disable app icon gesture long press picker");
    holdLogo.holdPlace = @"The Instagram logo";
    holdLogo.helpText = @"Opens Instagram's icon picker when you hold its logo.";
    SPKSettingApplyState(holdLogo, @"Opens Instagram's icon picker", @"Holding the logo does nothing");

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
    iconPicker.title = @"Action button icon";
    SPKSetting *menuIcon = [SPKSetting navigationCellWithTitle:@"Action button icon"
                                                      subtitle:nil
                                                          icon:SPKSettingsIcon(@"action")
                                                viewController:iconPicker];
    // The row shows the chosen icon.
    menuIcon.iconProvider = ^UIImage * {
        return SPKSettingsIcon(SPKActionButtonOpenMenuIconName());
    };
    menuIcon.helpText = @"Chooses the icon of the action button when a tap opens its menu, and of the PrimeGram button in Instants.";
    menuIcon.pageKeys = @[ @"general_action_btn_default_menu_icon" ];
    menuIcon.searchKeywords = @"glyph action button open menu icon";

    SPKSetting *showDate = SPKSwitchSetting(@"Post date in menu", @"calendar", @"general_action_btn_show_date");
    showDate.helpText = @"Shows the date of the post at the top of the action button's menu.";
    SPKSettingApplyState(showDate, @"At the top of the menu", nil);
    showDate.searchKeywords = @"show date in menu timestamp posted exact time";

    SPKSetting *menuStyle = SPKSwitchSetting(@"PrimeGram menu style", @"list", kSPKPrefSparkleAppearance);
    menuStyle.helpText = @"Uses PrimeGram's own look for its menus and pop-ups, instead of Instagram's.";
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
    inScreenshots.helpText = @"Shows PrimeGram in your screenshots and screen recordings.";
    SPKSettingApplyState(inScreenshots, @"PrimeGram appears in screenshots", @"PrimeGram is hidden in screenshots");

    SPKSetting *banners = [SPKSetting navigationCellWithTitle:@"Banners"
                                                     subtitle:nil
                                                         icon:SPKSettingsIcon(@"notification")
                                                  navSections:[SPKNotificationSettingsProvider sections]];
    banners.helpText = @"Sets what PrimeGram's banners and Instagram's banners show.";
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
