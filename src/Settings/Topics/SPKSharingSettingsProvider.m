#import "SPKSharingSettingsProvider.h"

#import "../../Utils.h"
#import "../SPKTopicSettingsSupport.h"

// What happens when something is copied, shared or opened from a link, on any screen.
@implementation SPKSharingSettingsProvider

+ (NSArray<SPKSetting *> *)copyRows {
    SPKSetting *copyText = SPKSwitchSetting(@"Hold text to copy", @"text", @"general_copy_text");
    copyText.helpText = @"Hold any text in Instagram to copy it. Hashtags at the end are left out.";
    copyText.searchKeywords = @"copy text long press clipboard select caption";
    SPKSettingApplyState(copyText, @"Works on any text", nil);

    SPKSetting *stripTracking = SPKSwitchSetting(@"Copy links without tracking", @"shield", @"general_strip_share_link_tracking");
    stripTracking.helpText = @"The copied link loses the IDs Instagram uses to track who shared it.";
    stripTracking.searchKeywords = @"igshid utm referrer identifiers url";
    SPKSettingApplyState(stripTracking, @"Nobody knows who shared it", @"The link says who shared it");

    SPKSetting *holdSend = SPKSwitchSetting(@"Hold Send to copy link", @"link", @"general_hold_send_copy_link");
    holdSend.helpText = @"Hold the send or share button to copy the link of the post.";
    holdSend.searchKeywords = @"long press share button post link hold send";
    SPKSettingApplyState(holdSend, @"The link of the post", nil);
    return @[ copyText, stripTracking, holdSend ];
}

+ (NSArray<SPKSetting *> *)linkRows {
    SPKSetting *textLinks = SPKSwitchSetting(@"Make links tappable", @"web", @"general_tappable_text_links");
    textLinks.requiresRestart = YES;
    textLinks.helpText = @"Makes web links in captions and comments tappable. Nothing is loaded until the tap.";
    textLinks.searchKeywords = @"detect links in text url http https tappable caption comment";
    SPKSettingApplyState(textLinks, @"In captions and comments", nil);

    SPKSetting *linkOpening = [SPKSetting menuCellWithTitle:@"Open links in" icon:SPKSettingsIcon(@"external_link") menu:SPKLinkOpeningModeMenu()];
    linkOpening.helpText = @"Default keeps Instagram's browser; links detected in text open in In-app Safari. Other choices remove tracking, and Meta pages and sign-ins always stay in Instagram's browser.";
    linkOpening.searchKeywords = @"browser safari in-app tracking redirect external";
    return @[ textLinks, linkOpening ];
}

+ (NSArray<SPKSetting *> *)shareSheetRows {
    SPKSetting *pinRecipients = SPKSwitchSetting(@"Pin recipients", @"pin", @"general_share_sheet_pins");
    pinRecipients.helpText = @"Hold a person in the share sheet to pin them at the top, and again to unpin. Holding a group still shows its members, with a button to pin it.";
    pinRecipients.searchKeywords = @"share sheet pin top favorite recipients send";
    SPKSettingApplyState(pinRecipients, @"Hold someone to keep them first", nil);

    SPKSetting *createGroup = SPKVisibleSwitchSetting(@"Create group button", @"group", @"general_hide_create_group", @"hide create group button send share sheet");
    createGroup.helpText = @"Off removes the button that creates a group from the share sheet.";
    SPKSettingApplyState(createGroup, @"In the share sheet", @"Hidden from the share sheet");
    return @[ pinRecipients, createGroup ];
}

+ (SPKSetting *)rootSetting {
    SPKSetting *confirmations = SPKConfirmationsSetting(@[
        SPKSwitchSetting(@"Send", @"messages", @"general_confirm_send"),
        SPKSwitchSetting(@"Create group", @"group", @"general_confirm_create_group"),
        SPKSwitchSetting(@"Opening a link", @"external_link", @"general_confirm_open_link")
    ]);
    confirmations.helpText = @"Send asks before the share sheet sends a post, a story or a comment.";

    return SPKTopicNavigationSetting(@"Sharing & links", @"share", 24.0, @[
        SPKTopicSection(@"Copy", [self copyRows], nil),
        SPKTopicSection(@"Links", [self linkRows], nil),
        SPKTopicSection(@"Share sheet", [self shareSheetRows], nil),
        SPKTopicSection(@"", @[ confirmations ], nil),
    ]);
}

@end
