#import "SPKSharingSettingsProvider.h"

#import "../../Utils.h"
#import "../SPKTopicSettingsSupport.h"

// What happens when something is copied, shared or opened from a link, on any screen.
@implementation SPKSharingSettingsProvider

+ (NSArray<SPKSetting *> *)copyRows {
    SPKSetting *copyText = SPKSwitchSetting(@"Hold text to copy", @"text", @"general_copy_text");
    copyText.helpText = @"Any text in Instagram, without the hashtags at the end.";
    copyText.holdPlace = @"Any text";
    copyText.searchKeywords = @"copy text long press clipboard select caption";
    SPKSettingApplyState(copyText, @"Works on any text", nil);

    SPKSetting *stripTracking = SPKSwitchSetting(@"Copy links without tracking", @"shield", @"general_strip_share_link_tracking");
    stripTracking.helpText = @"The link no longer says who shared it.";
    stripTracking.searchKeywords = @"igshid utm referrer identifiers url";
    SPKSettingApplyState(stripTracking, @"Nobody knows who shared it", @"The link says who shared it");

    SPKSetting *holdSend = SPKSwitchSetting(@"Hold Send to copy link", @"link", @"general_hold_send_copy_link");
    holdSend.helpText = @"Hold the send button to copy the link of a post or reel.";
    holdSend.holdPlace = @"The send button of a post or reel";
    holdSend.searchKeywords = @"long press share button post link hold send";
    SPKSettingApplyState(holdSend, @"Hold Send on a post or reel", nil);
    return @[ copyText, stripTracking, holdSend ];
}

+ (NSArray<SPKSetting *> *)linkRows {
    SPKSetting *textLinks = SPKSwitchSetting(@"Make links tappable", @"web", @"general_tappable_text_links");
    textLinks.requiresRestart = YES;
    textLinks.helpText = @"Web links in captions and comments.";
    textLinks.searchKeywords = @"detect links in text url http https tappable caption comment";
    SPKSettingApplyState(textLinks, @"In captions and comments", @"They stay plain text");

    SPKSetting *linkOpening = [SPKSetting menuCellWithTitle:@"Open links in" icon:SPKSettingsIcon(@"external_link") menu:SPKLinkOpeningModeMenu()];
    linkOpening.helpText = @"Default keeps Instagram's browser. The others remove tracking. Meta pages and sign-ins stay in Instagram's browser.";
    linkOpening.searchKeywords = @"browser safari in-app tracking redirect external";
    return @[ textLinks, linkOpening ];
}

+ (NSArray<SPKSetting *> *)shareSheetRows {
    SPKSetting *pinRecipients = SPKSwitchSetting(@"Pin recipients", @"pin", @"general_share_sheet_pins");
    pinRecipients.helpText = @"Hold someone in the share sheet to keep them first, and again to remove them. Groups have their own button.";
    pinRecipients.holdPlace = @"Someone in the share sheet";
    pinRecipients.searchKeywords = @"share sheet pin top favorite recipients send";
    SPKSettingApplyState(pinRecipients, @"Hold someone to keep them first", @"Back to Instagram's order");

    SPKSetting *createGroup = SPKVisibleSwitchSetting(@"Create group button", @"group", @"general_hide_create_group", @"hide create group button send share sheet");
    createGroup.helpText = @"The button that creates a group, in the share sheet.";
    SPKSettingApplyState(createGroup, @"In the share sheet", @"Hidden from the share sheet");
    return @[ pinRecipients, createGroup ];
}

+ (SPKSetting *)rootSetting {
    SPKSetting *send = SPKSwitchSetting(@"Send", @"messages", @"general_confirm_send");
    send.helpText = @"From the share sheet.";
    SPKSetting *confirmations = SPKConfirmationsSetting(@[
        send,
        SPKSwitchSetting(@"Create group", @"group", @"general_confirm_create_group"),
        SPKSwitchSetting(@"Opening a link", @"external_link", @"general_confirm_open_link")
    ]);

    return SPKTopicNavigationSetting(@"Sharing & links", @"share", 24.0, @[
        SPKTopicSection(@"Copy", [self copyRows], nil),
        SPKTopicSection(@"Links", [self linkRows], nil),
        SPKTopicSection(@"Share sheet", [self shareSheetRows], nil),
        SPKTopicSection(@"", @[ confirmations ], nil),
    ]);
}

@end
