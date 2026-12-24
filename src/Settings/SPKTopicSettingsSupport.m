#import "SPKTopicSettingsSupport.h"
#import "../Shared/UI/SPKNotificationCenter.h"
#import "SPKActionButtonDefaultActionPickerViewController.h"
#import "SPKBulkActionMenuEditViewController.h"
#import "SPKEditActionsListViewController.h"
#import "SPKPreferences.h"
#import "SPKSettingsViewController.h"

#import "../AssetUtils.h"
#import "../Shared/AutoSave/SPKAutoSave.h"
#import "../Shared/ActionButton/SPKActionButtonConfiguration.h"
#import "../Shared/ActionButton/SPKActionDescriptor.h"
#import "../Utils.h"

CGFloat const SPKSettingsCellIconPointSize = 24.0;
NSString *const SPKTopicSectionPictureKey = @"spk_sectionPicture";
NSString *const SPKTopicSectionSharedRowsKey = @"spk_sectionSharedRows";

UIViewController *SPKSettingsTopPresenter(void) {
    UIViewController *presenter = UIApplication.sharedApplication.keyWindow.rootViewController;
    while (presenter.presentedViewController)
        presenter = presenter.presentedViewController;
    return presenter;
}

void SPKSettingsRefreshOpenPages(void) {
    [[NSNotificationCenter defaultCenter] postNotificationName:SPKSettingAccessoryTextDidChangeNotification object:nil];
}

NSDictionary *SPKTopicSection(NSString *header, NSArray *rows, NSString *footer) {
    NSMutableDictionary *section = [@{
        @"header" : header ?: @"",
        @"rows" : rows ?: @[]
    } mutableCopy];

    if (footer.length > 0) {
        section[@"footer"] = footer;
    }

    return [section copy];
}

NSDictionary *SPKTopicPictureSection(NSArray *rows, NSArray *sharedRows, SPKSettingsPictureView * (^makePicture)(void)) {
    return @{
        @"header" : @"",
        @"rows" : rows,
        SPKTopicSectionPictureKey : [makePicture copy],
        SPKTopicSectionSharedRowsKey : sharedRows
    };
}

SPKSetting *SPKSettingApplyState(SPKSetting *setting, NSString *on, NSString *off) {
    __weak SPKSetting *weakSetting = setting;
    setting.stateTextProvider = ^NSString * {
        return SPKSettingsSwitchRowIsOn(weakSetting) ? on : off ?: on;
    };
    return setting;
}

SPKSetting *SPKSettingApplyPanel(SPKSetting *setting, NSArray<SPKSetting *> *rounds, BOOL more, NSArray * (^sections)(void)) {
    setting.rounds = rounds;
    setting.hasMoreRound = more;
    setting.panelSectionsProvider = sections;
    return setting;
}

void SPKSettingsApplyCondition(NSArray<SPKSetting *> *rows, NSString *requirement, BOOL (^applies)(void)) {
    for (SPKSetting *row in rows) {
        row.requirementText = requirement;
        row.hiddenProvider = ^BOOL {
            return !applies();
        };
    }
}

#pragma mark - Groups

// The names when they are short, a number otherwise.
static NSString *SPKGroupNames(NSArray<SPKSetting *> *choices, NSString *fallback) {
    NSString *names = [[choices valueForKey:@"title"] componentsJoinedByString:@", "];
    return names.length < 17 ? names : fallback;
}

static NSString *SPKGroupStateText(SPKSetting *group, SPKGroupWording wording) {
    NSMutableArray<SPKSetting *> *on = [NSMutableArray array];
    NSMutableArray<SPKSetting *> *off = [NSMutableArray array];
    for (SPKSetting *choice in SPKSettingsVisibleRows(group.choices))
        [SPKSettingsSwitchRowIsOn(choice) ? on : off addObject:choice];
    BOOL all = off.count == 0, none = on.count == 0;
    NSString *(^partOf)(NSArray *) = ^NSString *(NSArray *part) {
        return SPKGroupNames(part, [NSString stringWithFormat:@"%lu of %lu", (unsigned long)part.count, (unsigned long)(on.count + off.count)]);
    };
    NSString *(^numberOf)(NSArray *, NSString *) = ^NSString *(NSArray *part, NSString *noun) {
        return SPKGroupNames(part, [NSString stringWithFormat:@"%lu %@%@", (unsigned long)part.count, noun, part.count > 1 ? @"s" : @""]);
    };

    switch (wording) {
    case SPKGroupWordingPlaces:
        return all ? @"Shown everywhere" : none ? @"Hidden everywhere" : [@"Hidden in " stringByAppendingString:numberOf(off, @"place")];
    case SPKGroupWordingThings:
        return all ? @"All shown" : none ? @"All hidden" : [@"Hidden: " stringByAppendingString:partOf(off)];
    case SPKGroupWordingBanners:
        return all ? @"Shown for everything" : none ? @"All hidden" : [@"Hidden for " stringByAppendingString:numberOf(off, @"kind")];
    case SPKGroupWordingConfirmations:
        return all ? @"Always asks" : none ? @"Never asks" : [@"Asks for " stringByAppendingString:numberOf(on, @"action")];
    case SPKGroupWordingTools:
        return all ? @"All added" : none ? @"None added" : [@"Added: " stringByAppendingString:partOf(on)];
    case SPKGroupWordingOpenings:
        return all ? @"Opens with everything" : none ? @"Opens from here only" : [@"Opens with " stringByAppendingString:partOf(on)];
    case SPKGroupWordingContents:
        return all ? @"Everything" : none ? @"Nothing" : [@"Without " stringByAppendingString:partOf(off)];
    }
    return nil;
}

SPKSetting *SPKGroupSetting(NSString *title, NSString *iconName, SPKGroupWording wording, NSArray<SPKSetting *> *choices) {
    NSDictionary<NSNumber *, NSString *> *choicesTitles = @{
        @(SPKGroupWordingPlaces) : @"Shown in",
        @(SPKGroupWordingThings) : @"Shown",
        @(SPKGroupWordingBanners) : @"Shown for",
        @(SPKGroupWordingConfirmations) : @"Ask before",
        @(SPKGroupWordingTools) : @"Added",
        @(SPKGroupWordingOpenings) : @"Opens with",
        @(SPKGroupWordingContents) : @"Include"
    };
    SPKSetting *group = [SPKSetting groupCellWithTitle:title icon:SPKSettingsIcon(iconName) choicesTitle:choicesTitles[@(wording)] choices:choices];
    __weak SPKSetting *weakGroup = group;
    group.stateTextProvider = ^NSString * {
        return weakGroup ? SPKGroupStateText(weakGroup, wording) : nil;
    };
    return group;
}

SPKSetting *SPKSwitchSetting(NSString *title, NSString *iconName, NSString *key) {
    return [SPKSetting switchCellWithTitle:title icon:SPKSettingsIcon(iconName) defaultsKey:key];
}

SPKSetting *SPKConfirmationsSetting(NSArray<SPKSetting *> *choices) {
    SPKSetting *group = SPKGroupSetting(@"Confirmations", @"circle_check", SPKGroupWordingConfirmations, choices);
    group.searchKeywords = @"confirm ask before";
    return group;
}

SPKSetting *SPKVisibleSwitchSetting(NSString *title, NSString *iconName, NSString *hidingKey, NSString *keywords) {
    SPKSetting *row = [SPKSetting switchCellWithTitle:title icon:SPKSettingsIcon(iconName) defaultsKey:hidingKey];
    row.invertsSwitchValue = YES;
    row.searchKeywords = keywords;
    return row;
}

UIImage *SPKSettingsIcon(NSString *name) {
    return [SPKAssetUtils instagramIconNamed:name pointSize:SPKSettingsCellIconPointSize];
}

UIImage *SPKSettingsSystemIcon(NSString *name, CGFloat pointSize, UIImageSymbolWeight weight) {
    UIImage *symbol = [SPKAssetUtils resolvedImageNamed:name
                                              pointSize:pointSize
                                                 weight:weight
                                                 source:SPKResolvedImageSourceSystemSymbol
                                          renderingMode:UIImageRenderingModeAlwaysTemplate];
    if (!symbol)
        return nil;

    // Apple's icons have various widths, so each is fitted in the same square as the others.
    CGFloat side = SPKSettingsCellIconPointSize;
    CGSize canvasSize = CGSizeMake(side, side);
    CGSize sourceSize = symbol.size;
    if (sourceSize.width <= 0.0 || sourceSize.height <= 0.0) {
        return symbol;
    }

    CGFloat scale = MIN(canvasSize.width / sourceSize.width, canvasSize.height / sourceSize.height);
    CGSize drawSize = CGSizeMake(sourceSize.width * scale, sourceSize.height * scale);
    CGRect drawRect = CGRectMake((canvasSize.width - drawSize.width) / 2.0,
                                 (canvasSize.height - drawSize.height) / 2.0,
                                 drawSize.width,
                                 drawSize.height);

    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
    format.opaque = NO;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:canvasSize format:format];
    UIImage *normalized = [renderer imageWithActions:^(UIGraphicsImageRendererContext *_Nonnull context) {
        [symbol drawInRect:CGRectIntegral(drawRect)];
    }];
    return [normalized imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

UIImage *SPKSettingsHapticsIcon(void) {
    return SPKSettingsSystemIcon(@"iphone.radiowaves.left.and.right", SPKSettingsCellIconPointSize, UIImageSymbolWeightRegular);
}

SPKSetting *SPKSettingApplyIconTint(SPKSetting *setting, UIColor *tintColor) {
    setting.iconTintColor = tintColor;
    return setting;
}

static UIImage *SPKSelectedMenuIconInMenu(UIMenu *menu) {
    for (UIMenuElement *element in menu.children) {
        if ([element isKindOfClass:[UIMenu class]]) {
            UIImage *icon = SPKSelectedMenuIconInMenu((UIMenu *)element);
            if (icon)
                return icon;
            continue;
        }

        if (![element isKindOfClass:[UICommand class]])
            continue;
        UICommand *command = (UICommand *)element;
        NSDictionary *propertyList = command.propertyList;
        NSString *defaultsKey = propertyList[@"defaultsKey"];
        NSString *value = propertyList[@"value"];
        NSString *iconName = propertyList[@"iconName"];
        if (defaultsKey.length == 0 || value.length == 0 || iconName.length == 0)
            continue;

        // Read like every other setting, so an account's own choice is found.
        NSString *saved = [SPKUtils getStringPref:defaultsKey];
        if ([saved isEqualToString:value]) {
            return SPKSettingsIcon(iconName);
        }
    }

    return nil;
}

SPKSetting *SPKSettingApplySelectedMenuIcon(SPKSetting *setting, UIImage *fallbackIcon) {
    __weak SPKSetting *weakSetting = setting;
    setting.iconProvider = ^UIImage * {
        SPKSetting *strongSetting = weakSetting;
        if (!strongSetting)
            return fallbackIcon;
        return SPKSelectedMenuIconInMenu(strongSetting.baseMenu) ?: fallbackIcon ?
                                                                                 : strongSetting.icon;
    };
    return setting;
}

SPKSetting *SPKTopicNavigationSetting(NSString *title, NSString *iconName, CGFloat iconSize, NSArray *sections) {
    CGFloat resolvedIconSize = iconSize > 0.0 ? iconSize : SPKSettingsCellIconPointSize;
    return SPKSettingApplyIconTint([SPKSetting navigationCellWithTitle:title
                                                              subtitle:@""
                                                                  icon:[SPKAssetUtils instagramIconNamed:iconName pointSize:resolvedIconSize]
                                                           navSections:sections],
                                   [SPKUtils SPKColor_InstagramPrimaryText]);
}

SPKSetting *SPKActionButtonPictureSetting(NSString *enabledKey) {
    SPKSetting *row = [SPKSetting switchCellWithTitle:@"Action button" icon:SPKSettingsIcon(@"action") defaultsKey:enabledKey];
    row.helpText = @"Tap runs the default action. Hold opens the full action menu.";
    return row;
}

static SPKSetting *SPKActionButtonDefaultActionNavigationSetting(SPKActionButtonSource source) {
    SPKSetting *setting = [SPKSetting navigationCellWithTitle:@"Tap action"
                                                     subtitle:nil
                                                         icon:SPKSettingsIcon(@"action")
                                               viewController:[[SPKActionButtonDefaultActionPickerViewController alloc] initWithSource:source]];
    setting.helpText = @"What a single tap on the action button does. Open menu opens the whole menu instead of running an action.";
    setting.accessoryTextProvider = ^NSString * {
        return SPKActionButtonDefaultActionTitleForSource(source);
    };
    setting.iconProvider = ^UIImage * {
        return SPKSettingsIcon(SPKActionButtonDefaultActionIconNameForSource(source));
    };
    return setting;
}

static SPKSetting *SPKActionButtonConfigurationNavigationSetting(SPKActionButtonSource source, NSString *topicTitle) {
    SPKSetting *setting = [SPKSetting navigationCellWithTitle:@"Configure menu"
                                                     subtitle:nil
                                                         icon:SPKSettingsIcon(@"list")
                                               viewController:[[SPKEditActionsListViewController alloc] initWithSource:source topicTitle:topicTitle]];
    setting.helpText = @"Everything the action button opens. Swipe an action left to take it out of the menu, right to put it back, and hold to drag it \u2014 between the first level, a submenu, or a new one.";
    return setting;
}

SPKSetting *SPKActionButtonRowSetting(SPKActionButtonSource source, NSString *enabledKey, NSString *topicTitle, NSArray<SPKSetting *> *moreRows) {
    SPKSetting *tapAction = SPKActionButtonDefaultActionNavigationSetting(source);
    SPKSetting *configure = SPKActionButtonConfigurationNavigationSetting(source, topicTitle);
    NSArray<SPKSetting *> *rows = [@[ tapAction, configure ] arrayByAddingObjectsFromArray:moreRows ?: @[]];
    SPKSettingsApplyCondition(rows, @"Turn on Action button", ^BOOL {
        return [SPKUtils getBoolPref:enabledKey];
    });

    SPKSetting *row = SPKSwitchSetting(@"Action button", @"action", enabledKey);
    row.helpText = @"Tap runs the default action. Hold opens the full action menu.";
    row.searchKeywords = @"show action button shortcut long press";
    SPKSettingApplyState(row, @"Shown", @"Hidden");
    return SPKSettingApplyPanel(row, @[ tapAction, configure ], moreRows.count > 0, ^NSArray * {
        return @[ SPKTopicSection(@"", rows, nil) ];
    });
}

UICommand *SPKChoiceCommand(NSString *title, NSString *iconName, NSString *defaultsKey, NSString *value, BOOL requiresRestart) {
    NSMutableDictionary *propertyList = [@{ @"defaultsKey" : defaultsKey, @"value" : value } mutableCopy];
    if (requiresRestart)
        propertyList[@"requiresRestart"] = @YES;
    if (iconName.length > 0)
        propertyList[@"iconName"] = iconName;
    // The selector is only needed to make the command: nothing sends it.
    return [UICommand commandWithTitle:title image:nil action:@selector(select:) propertyList:propertyList];
}

UIMenu *SPKReelsTapControlMenu(void) {
    return [UIMenu menuWithChildren:@[
        SPKChoiceCommand(@"Default", nil, @"reels_tap_control", @"default", YES),
        [UIMenu menuWithTitle:@""
                        image:nil
                   identifier:nil
                      options:UIMenuOptionsDisplayInline
                     children:@[
                         SPKChoiceCommand(@"Pause or play", nil, @"reels_tap_control", @"pause", YES),
                         SPKChoiceCommand(@"Mute or unmute", nil, @"reels_tap_control", @"mute", YES)
                     ]]
    ]];
}

UIMenu *SPKReelsAutoScrollDefaultMenu(void) {
    return [UIMenu menuWithChildren:@[
        SPKChoiceCommand(@"Default", nil, @"reels_auto_scroll_default", @"default", NO),
        [UIMenu menuWithTitle:@""
                        image:nil
                   identifier:nil
                      options:UIMenuOptionsDisplayInline
                     children:@[
                         SPKChoiceCommand(@"On", nil, @"reels_auto_scroll_default", @"on", NO),
                         SPKChoiceCommand(@"Off", nil, @"reels_auto_scroll_default", @"off", NO)
                     ]]
    ]];
}

UIMenu *SPKCommentSortModeMenu(void) {
    return [UIMenu menuWithChildren:@[
        SPKChoiceCommand(@"Instagram's order", @"sort", @"feed_comments_sort_mode", @"default", NO),
        SPKChoiceCommand(@"Newest first", @"clock", @"feed_comments_sort_mode", @"newest", NO),
        SPKChoiceCommand(@"Oldest first", @"clock", @"feed_comments_sort_mode", @"oldest", NO)
    ]];
}

UIMenu *SPKMainFeedModeMenu(void) {
    return [UIMenu menuWithChildren:@[
        SPKChoiceCommand(@"For you", @"heart", @"feed_mode", @"default", YES),
        SPKChoiceCommand(@"Following", @"users", @"feed_mode", @"following", YES)
    ]];
}

UIMenu *SPKHiddenChatsRevealResetMenu(void) {
    return [UIMenu menuWithChildren:@[
        SPKChoiceCommand(@"On leaving the inbox", nil, @"msgs_hidden_chats_reveal_reset", @"leave_inbox", NO),
        SPKChoiceCommand(@"On leaving the app", nil, @"msgs_hidden_chats_reveal_reset", @"background", NO),
        SPKChoiceCommand(@"Manually", nil, @"msgs_hidden_chats_reveal_reset", @"never", NO)
    ]];
}

UIMenu *SPKLastActiveFormatMenu(void) {
    return [UIMenu menuWithChildren:@[
        SPKChoiceCommand(@"Off", nil, @"msgs_last_active_format", @"off", NO),
        SPKChoiceCommand(@"Smart", nil, @"msgs_last_active_format", @"smart", NO),
        SPKChoiceCommand(@"Date & time", nil, @"msgs_last_active_format", @"datetime", NO)
    ]];
}


UIMenu *SPKLiquidGlassTabBarStateMenu(void) {
    return [UIMenu menuWithChildren:@[
        SPKChoiceCommand(@"Default", nil, kSPKPrefInterfaceLiquidGlassTabBarMode, @"default", YES),
        [UIMenu menuWithTitle:@""
                        image:nil
                   identifier:nil
                      options:UIMenuOptionsDisplayInline
                     children:@[
                         SPKChoiceCommand(@"Always shown", nil, kSPKPrefInterfaceLiquidGlassTabBarMode, @"fixed", YES),
                         SPKChoiceCommand(@"Hide", nil, kSPKPrefInterfaceLiquidGlassTabBarMode, @"hide", YES)
                     ]]
    ]];
}

// Only "Off" needs a restart.
UIMenu *SPKScrollEdgeStyleMenu(void) {
    return [UIMenu menuWithChildren:@[
        SPKChoiceCommand(@"Off", nil, kSPKPrefInterfaceScrollEdgeStyle, @"off", YES),
        [UIMenu menuWithTitle:@""
                        image:nil
                   identifier:nil
                      options:UIMenuOptionsDisplayInline
                     children:@[
                         SPKChoiceCommand(@"Default", nil, kSPKPrefInterfaceScrollEdgeStyle, @"default", NO),
                         SPKChoiceCommand(@"Soft", nil, kSPKPrefInterfaceScrollEdgeStyle, @"soft", NO),
                         SPKChoiceCommand(@"Hard", nil, kSPKPrefInterfaceScrollEdgeStyle, @"hard", NO)
                     ]]
    ]];
}

UIMenu *SPKPlaybackSpeedScopeMenu(NSString *defaultsKey) {
    return [UIMenu menuWithChildren:@[
        SPKChoiceCommand(@"This video", nil, defaultsKey, @"video", NO),
        SPKChoiceCommand(@"This session", nil, defaultsKey, @"session", NO),
        SPKChoiceCommand(@"Always", nil, defaultsKey, @"always", NO)
    ]];
}

UIMenu *SPKSwipeCloseCommentsDirectionMenu(void) {
    static NSString *const kSPKSwipeCloseCommentsDirectionKey = @"general_comments_swipe_close_direction";
    return [UIMenu menuWithChildren:@[
        SPKChoiceCommand(@"Both", @"left_right", kSPKSwipeCloseCommentsDirectionKey, @"both", NO),
        SPKChoiceCommand(@"Left", @"arrow_left", kSPKSwipeCloseCommentsDirectionKey, @"left", NO),
        SPKChoiceCommand(@"Right", @"arrow_right", kSPKSwipeCloseCommentsDirectionKey, @"right", NO)
    ]];
}

UIMenu *SPKCacheAutoClearMenu(void) {
    return [UIMenu menuWithChildren:@[
        SPKChoiceCommand(@"Never", nil, @"general_cache_auto_clear", @"never", NO),
        SPKChoiceCommand(@"Every open", nil, @"general_cache_auto_clear", @"always", NO),
        SPKChoiceCommand(@"Daily", nil, @"general_cache_auto_clear", @"daily", NO),
        SPKChoiceCommand(@"Weekly", nil, @"general_cache_auto_clear", @"weekly", NO),
        SPKChoiceCommand(@"Monthly", nil, @"general_cache_auto_clear", @"monthly", NO)
    ]];
}

UIMenu *SPKLinkOpeningModeMenu(void) {
    return [UIMenu menuWithChildren:@[
        SPKChoiceCommand(@"Default", nil, @"general_link_opening_mode", @"default", NO),
        [UIMenu menuWithTitle:@""
                        image:nil
                   identifier:nil
                      options:UIMenuOptionsDisplayInline
                     children:@[
                         SPKChoiceCommand(@"In-app Safari", nil, @"general_link_opening_mode", @"in_app", NO),
                         SPKChoiceCommand(@"Safari", nil, @"general_link_opening_mode", @"safari", NO),
                         SPKChoiceCommand(@"Always ask", nil, @"general_link_opening_mode", @"ask", NO)
                     ]]
    ]];
}

UIMenu *SPKNotificationProgressSubtitleStyleMenu(void) {
    return [UIMenu menuWithChildren:@[
        SPKChoiceCommand(@"Both", nil, kSPKNotificationProgressSubtitleStyleKey, @"both", NO),
        SPKChoiceCommand(@"Percent", nil, kSPKNotificationProgressSubtitleStyleKey, @"percent", NO),
        SPKChoiceCommand(@"Bytes", nil, kSPKNotificationProgressSubtitleStyleKey, @"bytes", NO),
        SPKChoiceCommand(@"Off", nil, kSPKNotificationProgressSubtitleStyleKey, @"off", NO)
    ]];
}

UIMenu *SPKNotificationStyleMenu(void) {
    return [UIMenu menuWithChildren:@[
        SPKChoiceCommand(@"PrimeGram pill", nil, kSPKNotificationStyleKey, @"pill", NO),
        SPKChoiceCommand(@"Instagram", nil, kSPKNotificationStyleKey, @"instagram", NO)
    ]];
}

UIMenu *SPKNotificationPillPositionMenu(void) {
    return [UIMenu menuWithChildren:@[
        SPKChoiceCommand(@"Top", @"arrow_up", kSPKNotificationPillPositionKey, @"top", NO),
        SPKChoiceCommand(@"Bottom", @"arrow_down", kSPKNotificationPillPositionKey, @"bottom", NO)
    ]];
}

UIMenu *SPKMediaVideoQualityMenu(void) {
    return [UIMenu menuWithChildren:@[
        SPKChoiceCommand(@"Standard", nil, @"downloads_video_quality", @"high_ignore_dash", NO),
        [UIMenu menuWithTitle:@""
                        image:nil
                   identifier:nil
                      options:UIMenuOptionsDisplayInline
                     children:@[
                         SPKChoiceCommand(@"Always ask", nil, @"downloads_video_quality", @"always_ask", NO),
                         SPKChoiceCommand(@"High", nil, @"downloads_video_quality", @"high", NO),
                         SPKChoiceCommand(@"Medium", nil, @"downloads_video_quality", @"medium", NO),
                         SPKChoiceCommand(@"Low", nil, @"downloads_video_quality", @"low", NO)
                     ]]
    ]];
}

UIMenu *SPKMediaPhotoQualityMenu(void) {
    return [UIMenu menuWithChildren:@[
        SPKChoiceCommand(@"Always ask", nil, @"downloads_photo_quality", @"always_ask", NO),
        SPKChoiceCommand(@"Max", nil, @"downloads_photo_quality", @"max", NO),
        SPKChoiceCommand(@"High", nil, @"downloads_photo_quality", @"high", NO),
        SPKChoiceCommand(@"Medium", nil, @"downloads_photo_quality", @"medium", NO),
        SPKChoiceCommand(@"Low", nil, @"downloads_photo_quality", @"low", NO)
    ]];
}

// The quality menu without "Always Ask", since nobody is there to answer. "Default" saves the
// file as it is, without converting it.
UIMenu *SPKAutoSaveDestinationMenu(void) {
    return [UIMenu menuWithChildren:@[
        SPKChoiceCommand(@"PrimeGram Gallery", nil, kSPKAutoSaveDestinationKey, @"gallery", NO),
        SPKChoiceCommand(@"Photos app", nil, kSPKAutoSaveDestinationKey, @"photos", NO)
    ]];
}

UIMenu *SPKAutoSaveVideoQualityMenu(void) {
    return [UIMenu menuWithChildren:@[
        SPKChoiceCommand(@"Standard", nil, kSPKAutoSaveVideoQualityKey, @"high_ignore_dash", NO),
        [UIMenu menuWithTitle:@""
                        image:nil
                   identifier:nil
                      options:UIMenuOptionsDisplayInline
                     children:@[
                         SPKChoiceCommand(@"High", nil, kSPKAutoSaveVideoQualityKey, @"high", NO),
                         SPKChoiceCommand(@"Medium", nil, kSPKAutoSaveVideoQualityKey, @"medium", NO),
                         SPKChoiceCommand(@"Low", nil, kSPKAutoSaveVideoQualityKey, @"low", NO)
                     ]]
    ]];
}

UIMenu *SPKAutoSavePhotoQualityMenu(void) {
    return [UIMenu menuWithChildren:@[
        SPKChoiceCommand(@"High", nil, kSPKAutoSavePhotoQualityKey, @"high", NO),
        SPKChoiceCommand(@"Low", nil, kSPKAutoSavePhotoQualityKey, @"low", NO)
    ]];
}

// Everyone, or only the people on a list. Chats use the word "Chats".
UIMenu *SPKAutoSaveFilterModeMenu(NSString *filterModeKey, NSString *subjectPlural) {
    return [UIMenu menuWithChildren:@[
        SPKChoiceCommand([NSString stringWithFormat:@"All %@", subjectPlural], nil, filterModeKey, @"all", NO),
        SPKChoiceCommand([NSString stringWithFormat:@"Selected %@", subjectPlural], nil, filterModeKey, @"selected", NO)
    ]];
}

UIMenu *SPKGalleryShortcutTargetMenu(void) {
    NSString *const kGalleryLongPressTabKey = @"gallery_quick_access_tab";
    NSString *const kGalleryQuickAccessDisabledValue = @"none";

    NSMutableArray<UIMenuElement *> *commands = [NSMutableArray array];

    NSArray<NSDictionary *> *items = @[
        @{@"title" : @"Off", @"value" : kGalleryQuickAccessDisabledValue, @"icon" : @"circle_off"},
        @{@"title" : @"Home", @"value" : @"mainfeed-tab", @"icon" : @"home"},
        @{@"title" : @"Reels", @"value" : @"reels-tab", @"icon" : @"reels"}
    ];

    NSMutableArray *allItems = [items mutableCopy];
    if ([SPKUtils tabOrderSetTo:@"classic"]) {
        [allItems addObject:@{@"title" : @"Create", @"value" : @"camera-tab", @"icon" : @"plus"}];
    } else {
        [allItems addObject:@{@"title" : @"Messages", @"value" : @"direct-inbox-tab", @"icon" : @"messages"}];
    }
    [allItems addObject:@{@"title" : @"Profile", @"value" : @"profile-tab", @"icon" : @"user_circle"}];

    for (NSDictionary *item in allItems) {
        NSString *title = item[@"title"];
        NSString *value = item[@"value"];
        NSString *iconName = item[@"icon"];

        [commands addObject:SPKChoiceCommand(title, iconName, kGalleryLongPressTabKey, value, YES)];
    }

    return [UIMenu menuWithChildren:commands];
}
