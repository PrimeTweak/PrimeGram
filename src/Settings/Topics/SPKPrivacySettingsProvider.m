#import "SPKPrivacySettingsProvider.h"

#import "../../Shared/Messages/SPKDirectSeenContext.h"
#import "../../Shared/Stories/SPKStoryContext.h"
#import "../../Shared/Stories/SPKStoryLocalSeen.h"
#import "../../Utils.h"
#import "../SPKSettingsViewController.h"
#import "../SPKToggleMenu.h"
#import "../SPKTopicSettingsSupport.h"

// What others learn from you: seen receipts, typing and screenshot alerts.
static NSArray *SPKPrivacySettingsSections(void);

// Rebuilt on every appearance so the list counts stay current, and when a
// manual-seen control changes which list its row opens.
@interface SPKPrivacySettingsViewController : SPKSettingsViewController
@end

@implementation SPKPrivacySettingsViewController
- (instancetype)init {
    return [super initWithTitle:@"Privacy" sections:SPKPrivacySettingsSections() reduceMargin:NO];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self replaceSections:SPKPrivacySettingsSections()];
}

- (void)menuChanged:(UICommand *)command {
    [super menuChanged:command];
    if ([command.propertyList[@"defaultsKey"] isEqualToString:@"stories_manual_seen_mode"])
        [self replaceSections:SPKPrivacySettingsSections()];
}

- (void)switchChanged:(UISwitch *)sender {
    SPKSetting *row = [self settingForSender:sender];
    [super switchChanged:sender];
    if ([row.defaultsKey isEqualToString:@"msgs_manual_seen"] ||
        [row.defaultsKey isEqualToString:@"msgs_manual_visual_seen"])
        [self replaceSections:SPKPrivacySettingsSections()];
}
@end

static NSDictionary *SPKPrivacyStoriesSection(void) {
    BOOL manualSeen = SPKStoryManualSeenEnabled();

    SPKSetting *preview = [SPKSetting switchCellWithTitle:@"Preview without being seen"
                                                     icon:SPKSettingsIcon(@"story")
                                              defaultsKey:@"stories_unlock_preview"];
    preview.helpText = @"The story long-press menu shows the story without adding you to its viewers.";
    preview.searchKeywords = @"unlock story preview";

    SPKSetting *manualSeenMode = [SPKSetting menuCellWithTitle:@"Manually mark seen"
                                                          icon:SPKSettingsIcon(@"eye")
                                                          menu:SPKStoryManualSeenModeMenu()];
    manualSeenMode.defaultsKey = @"stories_manual_seen_mode";
    manualSeenMode.helpText = @"On tap keeps each story unseen until you tap the eye button; Toggle makes the eye button send seen receipts until you tap it again or leave stories. Either mode reveals the options below.";
    manualSeenMode.searchKeywords = @"manual seen receipts eye button toggle tap";

    SPKSetting *markSeenGate = SPKToggleMenuRowSetting(@"Mark seen on…", @"eye", @[
        [SPKToggleMenuItem itemWithTitle:@"Like"
                                iconName:@"heart"
                             defaultsKey:@"stories_mark_seen_on_like"],
        [SPKToggleMenuItem itemWithTitle:@"Reply"
                                iconName:@"reply"
                             defaultsKey:@"stories_mark_seen_on_reply"],
    ]);
    markSeenGate.hiddenProvider = ^BOOL {
        return !SPKStoryManualSeenEnabled();
    };
    markSeenGate.requirementText = @"Turn on Manually mark seen";
    markSeenGate.searchKeywords = @"mark seen like reply auto";

    SPKToggleMenuItem *eyeButton = [SPKToggleMenuItem itemWithTitle:@"Eye button"
                                                           iconName:@"eye"
                                                        defaultsKey:@"stories_advance_on_manual_seen"];
    // A seen receipts toggle has no single story to advance past.
    eyeButton.hiddenProvider = ^BOOL {
        return SPKStoryEyeButtonTogglesSeenReceipts();
    };
    SPKSetting *nextStoryGate = SPKToggleMenuRowSetting(@"Next story after…", @"autoscroll", @[
        eyeButton,
        [SPKToggleMenuItem itemWithTitle:@"Like"
                                iconName:@"heart"
                             defaultsKey:@"stories_advance_on_like_seen"],
        [SPKToggleMenuItem itemWithTitle:@"Reply"
                                iconName:@"reply"
                             defaultsKey:@"stories_advance_on_reply_seen"],
    ]);
    nextStoryGate.helpText = @"Moves to the next story once the eye button, a like or a reply marks the story seen.";
    nextStoryGate.searchKeywords = @"advance auto next story eye button like reply";
    // A like or a reply only moves on once it has marked the story seen.
    nextStoryGate.hiddenProvider = ^BOOL {
        return !SPKStoryManualSeenEnabled();
    };
    nextStoryGate.requirementText = @"Turn on Manually mark seen";

    SPKSetting *keepSeenLocally = [SPKSetting switchCellWithTitle:@"Gray out watched stories"
                                                             icon:SPKSettingsIcon(@"circle")
                                                      defaultsKey:@"stories_manual_seen_keep_local"];
    keepSeenLocally.helpText = @"Watched stories turn gray and move to the end of the tray without sending a seen receipt. The eye button still marks them seen. Turning this on reveals Grayed-out stories.";
    keepSeenLocally.searchKeywords = @"keep seen locally device grey gray ring tray unseen receipt";
    keepSeenLocally.requirementText = @"Turn on Manually mark seen";
    keepSeenLocally.hiddenProvider = ^BOOL {
        return !SPKStoryManualSeenEnabled();
    };
    keepSeenLocally.reloadsTableOnSwitchChange = YES;

    SPKSetting *locallySeen = [SPKSetting navigationCellWithTitle:@"Grayed-out stories"
                                                         subtitle:nil
                                                             icon:SPKSettingsIcon(@"history")
                                                   viewController:SPKStoryLocalSeenListViewController()];
    locallySeen.helpText = @"People whose stories you grayed out. Swipe someone away, or tap the trash button, to make their stories unseen again.";
    locallySeen.searchKeywords = @"seen locally grey gray reset unseen";
    locallySeen.requirementText = @"Turn on Gray out watched stories";
    locallySeen.accessoryTextProvider = ^NSString * {
        return [NSString stringWithFormat:@"%lu", (unsigned long)SPKStoryLocalSeenUserCount()];
    };
    // Kept while records remain, so stories seen locally can still be reset.
    locallySeen.hiddenProvider = ^BOOL {
        return !SPKStoryLocalSeenEnabled() && SPKStoryLocalSeenUserCount() == 0;
    };

    SPKSetting *userList = [SPKSetting navigationCellWithTitle:SPKStoryManualSeenListTitle(manualSeen)
                                                      subtitle:nil
                                                          icon:SPKSettingsIcon(@"users")
                                                viewController:SPKStoryManualSeenListViewController()];
    userList.userInfo = @{@"accessoryText" : [NSString stringWithFormat:@"%lu", (unsigned long)SPKStoryManualSeenUserList(manualSeen).count]};
    userList.helpText = @"Stories from these users are marked seen as usual, without the eye button.";
    userList.hiddenProvider = ^BOOL {
        return !SPKStoryManualSeenEnabled();
    };
    userList.requirementText = @"Turn on Manually mark seen";

    return SPKTopicSection(@"Stories", @[ preview, manualSeenMode, markSeenGate, nextStoryGate, keepSeenLocally, locallySeen, userList ], nil);
}

static NSDictionary *SPKPrivacyMessagesSection(void) {
    BOOL manualSeen = [SPKUtils getBoolPref:@"msgs_manual_seen"];

    SPKSetting *preview = [SPKSetting switchCellWithTitle:@"Preview without being seen"
                                                     icon:SPKSettingsIcon(@"messages")
                                              defaultsKey:@"msgs_unlock_preview"];
    preview.helpText = @"The chat long-press menu shows the real messages without marking them seen.";
    preview.searchKeywords = @"unlock preview";

    SPKSetting *manualSeenSwitch = [SPKSetting switchCellWithTitle:@"Manually mark chats seen"
                                                              icon:SPKSettingsIcon(@"eye")
                                                       defaultsKey:@"msgs_manual_seen"];
    manualSeenSwitch.helpText = @"Chats stop sending read receipts until you tap the eye button. Turning this on reveals the options below, including which chats are excluded.";
    manualSeenSwitch.reloadsTableOnSwitchChange = YES;

    SPKSetting *markSeenGate = SPKToggleMenuRowSetting(@"Mark seen on…", @"eye", @[
        [SPKToggleMenuItem itemWithTitle:@"Message send"
                                iconName:@"messages"
                             defaultsKey:@"msgs_seen_on_send"],
        [SPKToggleMenuItem itemWithTitle:@"Message reply"
                                iconName:@"reply"
                             defaultsKey:@"msgs_seen_on_reply"],
        [SPKToggleMenuItem itemWithTitle:@"Reaction"
                                iconName:@"reactions"
                             defaultsKey:@"msgs_seen_on_reaction"],
        [SPKToggleMenuItem itemWithTitle:@"Typing"
                                iconName:@"keyboard"
                             defaultsKey:@"msgs_seen_on_typing"],
    ]);
    markSeenGate.hiddenProvider = ^BOOL {
        return ![SPKUtils getBoolPref:@"msgs_manual_seen"];
    };
    markSeenGate.requirementText = @"Turn on Manually mark chats seen";
    markSeenGate.searchKeywords = @"mark seen send reply reaction typing auto";

    // Up and down arrows mirror the placement on both the menu items and the cell.
    SPKSetting *seenButtonPosition = SPKSettingApplySelectedMenuIcon([SPKSetting menuCellWithTitle:@"Seen button position"
                                                                                              icon:SPKSettingsIcon(@"pin")
                                                                                              menu:SPKSeenButtonPositionMenu()],
                                                                     SPKSettingsIcon(@"arrow_up"));
    seenButtonPosition.helpText = @"The eye button lives in the top bar, or as a draggable bubble above the composer — scroll to snap the bubble back.";
    seenButtonPosition.hiddenProvider = ^BOOL {
        return ![SPKUtils getBoolPref:@"msgs_manual_seen"];
    };
    seenButtonPosition.requirementText = @"Turn on Manually mark chats seen";

    SPKSetting *chatList = [SPKSetting navigationCellWithTitle:SPKDirectManualSeenListTitle(manualSeen)
                                                      subtitle:nil
                                                          icon:SPKSettingsIcon(@"users")
                                                viewController:SPKDirectManualSeenListViewController()];
    chatList.userInfo = @{@"accessoryText" : [NSString stringWithFormat:@"%lu", (unsigned long)SPKDirectManualSeenThreadCount(manualSeen)]};
    chatList.helpText = @"Excluded chats keep Instagram's normal read receipts; in Included mode only the listed chats are held. Also manageable from the eye button or a long-press in the inbox.";
    chatList.hiddenProvider = ^BOOL {
        return ![SPKUtils getBoolPref:@"msgs_manual_seen"];
    };
    chatList.requirementText = @"Turn on Manually mark chats seen";

    SPKSetting *manualMediaSeen = [SPKSetting switchCellWithTitle:@"Manually mark media seen"
                                                             icon:SPKSettingsIcon(@"eye")
                                                      defaultsKey:@"msgs_manual_visual_seen"];
    manualMediaSeen.helpText = @"Photos and videos stop sending read receipts until the eye is tapped. Turning this on reveals Next photo after eye button.";
    manualMediaSeen.reloadsTableOnSwitchChange = YES;

    SPKSetting *advanceVisual = [SPKSetting switchCellWithTitle:@"Next photo after eye button"
                                                           icon:SPKSettingsIcon(@"autoscroll")
                                                    defaultsKey:@"msgs_advance_visual_on_seen"];
    advanceVisual.helpText = @"Moves to the next photo once you mark the current one as seen yourself.";
    advanceVisual.searchKeywords = @"advance after manual seen";
    advanceVisual.hiddenProvider = ^BOOL {
        return ![SPKUtils getBoolPref:@"msgs_manual_visual_seen"];
    };
    advanceVisual.requirementText = @"Turn on Manually mark media seen";

    SPKSetting *hideTyping = [SPKSetting switchCellWithTitle:@"Hide that you're typing"
                                                        icon:SPKSettingsIcon(@"keyboard")
                                                 defaultsKey:@"msgs_disable_typing"];
    hideTyping.helpText = @"The other person no longer sees you typing.";
    hideTyping.searchKeywords = @"typing status indicator disable";

    // One switch for both surfaces: view-once media and vanish mode keep their
    // own keys, written together so they never diverge.
    SPKSetting *screenshotDetection = [SPKSetting switchCellWithTitle:@"Disable screenshot detection"
                                                                 icon:SPKSettingsIcon(@"warning")
                                                          defaultsKey:@""];
    screenshotDetection.switchValueProvider = ^BOOL {
        return [SPKUtils getBoolPref:@"msgs_disable_screenshot_detection"] && [SPKUtils getBoolPref:@"msgs_hide_vanish_screenshot"];
    };
    screenshotDetection.switchChangeHandler = ^(BOOL isOn) {
        SPKPreferenceSetObject(@(isOn), @"msgs_disable_screenshot_detection");
        SPKPreferenceSetObject(@(isOn), @"msgs_hide_vanish_screenshot");
    };
    screenshotDetection.helpText = @"Stops the screenshot alert on view-once media and in vanish mode.";
    screenshotDetection.searchKeywords = @"screenshot detection vanish view once media";

    return SPKTopicSection(@"Messages", @[ preview, manualSeenSwitch, markSeenGate, seenButtonPosition, chatList,
                                           manualMediaSeen, advanceVisual, hideTyping, screenshotDetection ], nil);
}

static NSDictionary *SPKPrivacyInstantsSection(void) {
    SPKSetting *manualSeen = [SPKSetting switchCellWithTitle:@"Manually mark seen"
                                                        icon:SPKSettingsIcon(@"eye")
                                                 defaultsKey:@"instants_manual_seen"];
    manualSeen.helpText = @"Instants stay unseen as you watch, and an eye button in the viewer marks one as seen. Turning this on reveals Next Instant after eye button.";
    manualSeen.searchKeywords = @"seen receipts unseen eye";
    manualSeen.reloadsTableOnSwitchChange = YES;

    SPKSetting *advance = [SPKSetting switchCellWithTitle:@"Next Instant after eye button"
                                                     icon:SPKSettingsIcon(@"autoscroll")
                                              defaultsKey:@"instants_advance_on_manual_seen"];
    advance.helpText = @"Moves to the next Instant after the eye button marks one as seen.";
    advance.searchKeywords = @"advance on eye button";
    advance.hiddenProvider = ^BOOL {
        return ![SPKUtils getBoolPref:@"instants_manual_seen"];
    };
    advance.requirementText = @"Turn on Manually mark seen";

    SPKSetting *screenshot = [SPKSetting switchCellWithTitle:@"Disable screenshot detection"
                                                        icon:SPKSettingsIcon(@"warning")
                                                 defaultsKey:@"instants_allow_screenshot"];
    screenshot.helpText = @"Screenshot an Instant without the sender being told.";

    return SPKTopicSection(@"Instants", @[ manualSeen, advance, screenshot ], nil);
}

static NSArray *SPKPrivacySettingsSections(void) {
    return @[ SPKPrivacyStoriesSection(), SPKPrivacyMessagesSection(), SPKPrivacyInstantsSection() ];
}

@implementation SPKPrivacySettingsProvider

+ (SPKSetting *)rootSetting {
    SPKSetting *setting = [SPKSetting navigationCellWithTitle:@"Privacy"
                                                     subtitle:nil
                                                         icon:SPKSettingsIcon(@"eye")
                                               viewController:[[SPKPrivacySettingsViewController alloc] init]];
    setting.searchKeywords = @"seen receipts read typing screenshot";
    setting.searchSectionsProvider = ^NSArray * {
        return SPKPrivacySettingsSections();
    };
    return SPKSettingApplyIconTint(setting, [SPKUtils SPKColor_InstagramPrimaryText]);
}

@end
