#import "SPKSharingSettingsProvider.h"

#import "../../Utils.h"
#import "../SPKToggleMenu.h"
#import "../SPKTopicSettingsSupport.h"

// What happens when something is copied, shared or opened from a link, on any screen.
@implementation SPKSharingSettingsProvider

+ (SPKSetting *)rootSetting {
    SPKSetting *copyText = [SPKSetting switchCellWithTitle:@"Hold text to copy"
                                                      icon:SPKSettingsIcon(@"text")
                                               defaultsKey:@"general_copy_text"];
    copyText.helpText = @"Long-press any text in Instagram to copy it. Hashtags at the end are left out.";
    copyText.searchKeywords = @"copy text long press clipboard select caption";

    SPKSetting *stripTracking = [SPKSetting switchCellWithTitle:@"Copy links without tracking"
                                                           icon:SPKSettingsIcon(@"user_unfollow")
                                                    defaultsKey:@"general_strip_share_link_tracking"];
    stripTracking.helpText = @"The copied link loses the IDs Instagram uses to track who shared it.";
    stripTracking.searchKeywords = @"igshid utm referrer identifiers url";

    SPKSetting *holdSendCopyLink = [SPKSetting switchCellWithTitle:@"Hold Send to copy link"
                                                              icon:SPKSettingsIcon(@"link")
                                                       defaultsKey:@"general_hold_send_copy_link"];
    holdSendCopyLink.helpText = @"Long-press the send or share button to get the post link.";
    holdSendCopyLink.searchKeywords = @"long press share button post link hold send";

    SPKSetting *textLinks = [SPKSetting switchCellWithTitle:@"Make links tappable"
                                                       icon:SPKSettingsIcon(@"web")
                                                defaultsKey:@"general_tappable_text_links"
                                            requiresRestart:YES];
    textLinks.helpText = @"Makes web links in captions and comments tappable. Nothing is loaded until the tap.";
    textLinks.searchKeywords = @"detect links in text url http https tappable caption comment";

    SPKSetting *linkOpening = [SPKSetting menuCellWithTitle:@"Open links in"
                                                       icon:SPKSettingsIcon(@"external_link")
                                                       menu:SPKLinkOpeningModeMenu()];
    linkOpening.helpText = @"Default keeps Instagram's browser; links detected in text open in In-app Safari. Other choices remove tracking, and Meta pages and sign-ins always stay in Instagram's browser.";
    linkOpening.searchKeywords = @"browser safari in-app tracking redirect external";

    SPKSetting *pinRecipients = [SPKSetting switchCellWithTitle:@"Pin recipients"
                                                           icon:SPKSettingsIcon(@"pin")
                                                    defaultsKey:@"general_share_sheet_pins"];
    pinRecipients.helpText = @"Long-press a person in the share sheet to pin them at the top, and again to unpin. Long-pressing a group still shows its members, with a button to pin it.";
    pinRecipients.searchKeywords = @"share sheet pin top favorite recipients send";

    SPKSetting *hideCreateGroup = [SPKSetting switchCellWithTitle:@"Hide create group button"
                                                             icon:SPKSettingsIcon(@"group")
                                                      defaultsKey:@"general_hide_create_group"];
    hideCreateGroup.helpText = @"Removes the button that creates a group from the share sheet.";
    hideCreateGroup.searchKeywords = @"send share sheet";

    SPKSetting *confirmations = SPKToggleMenuRowSetting(@"Confirmations", @"circle_check", @[
        [SPKToggleMenuItem itemWithTitle:@"Send"
                                iconName:@"messages"
                             defaultsKey:@"general_confirm_send"],
        [SPKToggleMenuItem itemWithTitle:@"Create group"
                                iconName:@"group"
                             defaultsKey:@"general_confirm_create_group"],
        [SPKToggleMenuItem itemWithTitle:@"Opening a link"
                                iconName:@"external_link"
                             defaultsKey:@"general_confirm_open_link"],
    ]);
    confirmations.helpText = @"Send asks before the share sheet sends a post, a story or a comment.";

    return SPKTopicNavigationSetting(@"Sharing & links", @"share", 24.0, @[
        SPKTopicSection(@"Copy", @[ copyText, stripTracking, holdSendCopyLink ], nil),
        SPKTopicSection(@"Links", @[ textLinks, linkOpening ], nil),
        SPKTopicSection(@"Share sheet", @[ pinRecipients, hideCreateGroup ], nil),
        SPKTopicSection(@"", @[ confirmations ], nil),
    ]);
}

@end
