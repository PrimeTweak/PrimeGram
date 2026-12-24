#import "SPKPrivacySettingsProvider.h"

#import "../../Features/Messages/MessageSeenButtons.h"
#import "../../Shared/Messages/SPKDirectSeenContext.h"
#import "../../Shared/Stories/SPKStoryContext.h"
#import "../../Shared/Stories/SPKStoryLocalSeen.h"
#import "../../Utils.h"
#import "../SPKTopicSettingsSupport.h"

// What others can learn: seen receipts, typing and screenshots.

static NSString *const kSPKStoryViewsModeKey = @"stories_manual_seen_mode";
static NSString *const kSPKEyeButtonTitle = @"Eye button";

// The eye of these panels: a round that leads to them.
static SPKSetting *SPKEyeButtonRound(void) {
    return [SPKSetting staticCellWithTitle:kSPKEyeButtonTitle subtitle:@"" icon:SPKSettingsIcon(@"eye")];
}

#pragma mark - Stories

static SPKSetting *SPKStoryViewsSetting(void) {
    BOOL (^whileHidden)(void) = ^BOOL {
        return SPKStoryManualSeenEnabled();
    };
    NSString *requirement = @"Turn off Story views";

    NSArray<SPKSetting *> *markSeenOn = @[
        SPKSwitchSetting(@"Like", @"heart", @"stories_mark_seen_on_like"),
        SPKSwitchSetting(@"Reply", @"reply", @"stories_mark_seen_on_reply")
    ];
    SPKSetting *nextAfterEye = SPKSwitchSetting(@"Eye button", @"eye", @"stories_advance_on_manual_seen");
    NSArray<SPKSetting *> *nextStoryAfter = @[
        nextAfterEye,
        SPKSwitchSetting(@"Like", @"heart", @"stories_advance_on_like_seen"),
        SPKSwitchSetting(@"Reply", @"reply", @"stories_advance_on_reply_seen")
    ];

    SPKSetting *eyeStaysOn = SPKSwitchSetting(@"Eye button stays on", @"eye", kSPKStoryViewsModeKey);
    eyeStaysOn.helpText = @"Off, the eye button marks one story as seen. On, one tap makes every story count as seen until you tap it again or leave stories.";
    eyeStaysOn.searchKeywords = @"manual seen toggle eye button";
    eyeStaysOn.switchValueProvider = ^BOOL {
        return SPKStoryEyeButtonTogglesSeenReceipts();
    };
    eyeStaysOn.switchChangeHandler = ^(BOOL isOn) {
        SPKPreferenceSetObject(isOn ? @"toggle" : @"tap", kSPKStoryViewsModeKey);
    };

    SPKSetting *grayWatched = SPKSwitchSetting(@"Gray out watched stories", @"circle", @"stories_manual_seen_keep_local");
    grayWatched.helpText = @"Watched stories turn gray and move to the end of the tray, but nobody sees that you watched. The eye button still marks them seen.";
    grayWatched.searchKeywords = @"keep seen locally device grey gray ring tray unseen receipt";

    SPKSetting *grayedOut = [SPKSetting navigationCellWithTitle:@"Grayed-out stories" subtitle:nil icon:SPKSettingsIcon(@"history") viewController:SPKStoryLocalSeenListViewController()];
    grayedOut.helpText = @"People whose stories you grayed out. Swipe someone away, or tap the trash button, to make their stories unseen again.";
    grayedOut.searchKeywords = @"seen locally grey gray reset unseen";
    grayedOut.accessoryTextProvider = ^NSString * {
        return [NSString stringWithFormat:@"%lu", (unsigned long)SPKStoryLocalSeenUserCount()];
    };

    SPKSetting *userList = [SPKSetting navigationCellWithTitle:SPKStoryManualSeenListTitle(YES) subtitle:nil icon:SPKSettingsIcon(@"users") viewController:nil];
    userList.navViewControllerProvider = ^UIViewController * {
        return SPKStoryManualSeenListViewController();
    };
    userList.accessoryTextProvider = ^NSString * {
        return [NSString stringWithFormat:@"%lu", (unsigned long)SPKStoryManualSeenUserList(YES).count];
    };
    userList.helpText = @"They always see that you watched their stories, without the eye button.";

    NSArray<SPKSetting *> *options = [@[ eyeStaysOn, grayWatched, userList ] arrayByAddingObjectsFromArray:markSeenOn];
    SPKSettingsApplyCondition([options arrayByAddingObjectsFromArray:nextStoryAfter], requirement, whileHidden);
    // Concerns one story at a time, so not a button that stays on.
    SPKSettingsApplyCondition(@[ nextAfterEye ], requirement, ^BOOL {
        return SPKStoryManualSeenEnabled() && !SPKStoryEyeButtonTogglesSeenReceipts();
    });
    // Stays while there are stories to reset.
    SPKSettingsApplyCondition(@[ grayedOut ], @"Turn on Gray out watched stories", ^BOOL {
        return SPKStoryLocalSeenEnabled() || SPKStoryLocalSeenUserCount() > 0;
    });

    SPKSetting *storyViews = SPKSwitchSetting(@"Story views", @"eye", kSPKStoryViewsModeKey);
    storyViews.helpText = @"Off, nobody sees that you watched their story until you tap the eye button.";
    storyViews.searchKeywords = @"manually mark seen manual receipts eye button toggle tap";
    storyViews.invertsSwitchValue = YES;
    storyViews.switchValueProvider = ^BOOL {
        return !SPKStoryManualSeenEnabled();
    };
    storyViews.switchChangeHandler = ^(BOOL isOn) {
        SPKPreferenceSetObject(isOn ? @"off" : @"tap", kSPKStoryViewsModeKey);
    };
    storyViews.panelTitle = kSPKEyeButtonTitle;
    SPKSettingApplyState(storyViews, @"They see that you watched", @"Nobody sees that you watched");
    return SPKSettingApplyPanel(storyViews, @[ SPKEyeButtonRound() ], YES, ^NSArray * {
        return @[
            SPKPanelCircles(@"Mark seen on", markSeenOn),
            SPKPanelCircles(@"Next story after", nextStoryAfter),
            SPKTopicSection(@"", @[ eyeStaysOn, grayWatched, grayedOut, userList ], nil)
        ];
    });
}

#pragma mark - Messages

static SPKSetting *SPKReadReceiptsSetting(void) {
    NSArray<SPKSetting *> *markSeenOn = @[
        SPKSwitchSetting(@"Send", @"messages", @"msgs_seen_on_send"),
        SPKSwitchSetting(@"Reply", @"reply", @"msgs_seen_on_reply"),
        SPKSwitchSetting(@"Reaction", @"reactions", @"msgs_seen_on_reaction"),
        SPKSwitchSetting(@"Typing", @"keyboard", @"msgs_seen_on_typing")
    ];

    SPKSetting *asBubble = SPKSwitchSetting(@"Show as a bubble", @"circle", @"msgs_seen_button_position");
    asBubble.helpText = @"Off, the eye button is in the top bar. On, it is a bubble above the message box that you can drag; scroll to snap it back.";
    asBubble.searchKeywords = @"seen button position top bottom bubble";
    asBubble.switchValueProvider = ^BOOL {
        return [[SPKUtils getStringPref:@"msgs_seen_button_position"] isEqualToString:@"bottom"];
    };
    asBubble.switchChangeHandler = ^(BOOL isOn) {
        SPKPreferenceSetObject(isOn ? @"bottom" : @"top", @"msgs_seen_button_position");
        [[NSNotificationCenter defaultCenter] postNotificationName:SPKMessageSeenButtonPositionDidChangeNotification object:nil];
    };

    SPKSetting *chatList = [SPKSetting navigationCellWithTitle:SPKDirectManualSeenListTitle(YES) subtitle:nil icon:SPKSettingsIcon(@"users") viewController:nil];
    chatList.navViewControllerProvider = ^UIViewController * {
        return SPKDirectManualSeenListViewController();
    };
    chatList.accessoryTextProvider = ^NSString * {
        return [NSString stringWithFormat:@"%lu", (unsigned long)SPKDirectManualSeenThreadCount(YES)];
    };
    chatList.helpText = @"These chats always see that you read them. You can also add one from the eye button, or by holding it in the inbox.";

    SPKSettingsApplyCondition([markSeenOn arrayByAddingObjectsFromArray:@[ asBubble, chatList ]], @"Turn off Read receipts", ^BOOL {
        return [SPKUtils getBoolPref:@"msgs_manual_seen"];
    });

    SPKSetting *readReceipts = SPKVisibleSwitchSetting(@"Read receipts", @"check", @"msgs_manual_seen", @"manually mark chats seen manual eye button");
    readReceipts.helpText = @"Off, nobody sees that you read their messages until you tap the eye button of the chat.";
    readReceipts.panelTitle = kSPKEyeButtonTitle;
    SPKSettingApplyState(readReceipts, @"They see that you read it", @"Nobody sees that you read it");
    return SPKSettingApplyPanel(readReceipts, @[ SPKEyeButtonRound() ], YES, ^NSArray * {
        return @[ SPKPanelCircles(@"Mark seen on", markSeenOn), SPKTopicSection(@"", @[ asBubble, chatList ], nil) ];
    });
}

// "Next photo after eye button", behind a switch that hides what was seen.
static SPKSetting *SPKSeenSettingWithNext(SPKSetting *setting, NSString *nextTitle, NSString *nextHelp, NSString *nextKey) {
    SPKSetting *next = SPKSwitchSetting(nextTitle, @"autoscroll", nextKey);
    next.helpText = nextHelp;
    next.searchKeywords = @"advance after manual seen eye button";
    NSString *seenKey = setting.defaultsKey;
    SPKSettingsApplyCondition(@[ next ], [@"Turn off " stringByAppendingString:setting.title], ^BOOL {
        return [SPKUtils getBoolPref:seenKey];
    });
    return SPKSettingApplyPanel(setting, @[ next ], NO, ^NSArray * {
        return @[ SPKTopicSection(@"", @[ next ], nil) ];
    });
}

static UIImage *SPKScreenshotIcon(void) {
    return SPKSettingsSystemIcon(@"camera.viewfinder", SPKSettingsCellIconPointSize, UIImageSymbolWeightRegular);
}

static NSArray<SPKSetting *> *SPKPrivacyMessagesRows(void) {
    SPKSetting *openedPhotos = SPKVisibleSwitchSetting(@"Opened photos", @"photo", @"msgs_manual_visual_seen", @"manually mark media seen manual videos view once");
    openedPhotos.helpText = @"Off, nobody sees that you opened their disappearing photos and videos until you tap the eye button.";
    SPKSettingApplyState(openedPhotos, @"They see that you opened it", @"Nobody sees that you opened it");
    SPKSeenSettingWithNext(openedPhotos, @"Next photo after eye button", @"Moves to the next photo once you mark the current one as seen yourself.", @"msgs_advance_visual_on_seen");

    SPKSetting *typing = SPKVisibleSwitchSetting(@"Typing status", @"keyboard", @"msgs_disable_typing", @"hide that you're typing indicator disable");
    typing.helpText = @"Off, the other person no longer sees you typing.";
    SPKSettingApplyState(typing, @"They see you typing", @"Nobody sees you typing");

    // One switch for view-once media and vanish mode.
    SPKSetting *screenshots = [SPKSetting switchCellWithTitle:@"Screenshots" icon:SPKScreenshotIcon() defaultsKey:@"msgs_disable_screenshot_detection"];
    screenshots.invertsSwitchValue = YES;
    screenshots.switchValueProvider = ^BOOL {
        return ![SPKUtils getBoolPref:@"msgs_disable_screenshot_detection"] || ![SPKUtils getBoolPref:@"msgs_hide_vanish_screenshot"];
    };
    screenshots.switchChangeHandler = ^(BOOL isOn) {
        SPKPreferenceSetObject(@(!isOn), @"msgs_disable_screenshot_detection");
        SPKPreferenceSetObject(@(!isOn), @"msgs_hide_vanish_screenshot");
    };
    screenshots.helpText = @"Off, nobody is told about a screenshot of view-once media or of a chat in vanish mode.";
    screenshots.searchKeywords = @"disable screenshot detection vanish view once media alert";
    SPKSettingApplyState(screenshots, @"They are told", @"Nobody is told");

    return @[ SPKReadReceiptsSetting(), openedPhotos, typing, screenshots ];
}

#pragma mark - Instants and previews

static NSArray<SPKSetting *> *SPKPrivacyInstantsRows(void) {
    SPKSetting *views = SPKVisibleSwitchSetting(@"Instant views", @"eye", @"instants_manual_seen", @"manually mark seen receipts unseen eye");
    views.helpText = @"Off, Instants stay unseen as you watch, and an eye button in the viewer marks one as seen.";
    SPKSettingApplyState(views, @"They see that you watched", @"Nobody sees that you watched");
    SPKSeenSettingWithNext(views, @"Next Instant after eye button", @"Moves to the next Instant after the eye button marks one as seen.", @"instants_advance_on_manual_seen");

    SPKSetting *screenshots = SPKVisibleSwitchSetting(@"Instant screenshots", @"photo", @"instants_allow_screenshot", @"disable screenshot detection alert");
    screenshots.icon = SPKScreenshotIcon();
    screenshots.helpText = @"Off, you can take a screenshot of an Instant without the sender being told.";
    SPKSettingApplyState(screenshots, @"They are told", @"Nobody is told");
    return @[ views, screenshots ];
}

static NSArray<SPKSetting *> *SPKPrivacyPreviewRows(void) {
    SPKSetting *stories = SPKSwitchSetting(@"Preview stories", @"story", @"stories_unlock_preview");
    stories.helpText = @"Hold a story in the tray to look at it without being added to its viewers.";
    stories.searchKeywords = @"unlock story preview without being seen";
    SPKSettingApplyState(stories, @"Hold a story to look without being seen", nil);

    SPKSetting *chats = SPKSwitchSetting(@"Preview chats", @"messages", @"msgs_unlock_preview");
    chats.helpText = @"Hold a chat in the inbox to read the real messages without marking them seen.";
    chats.searchKeywords = @"unlock preview without being seen";
    SPKSettingApplyState(chats, @"Hold a chat to read without being seen", nil);
    return @[ stories, chats ];
}

static NSArray *SPKPrivacySettingsSections(void) {
    return @[
        SPKTopicSection(@"Stories", @[ SPKStoryViewsSetting() ], nil),
        SPKTopicSection(@"Messages", SPKPrivacyMessagesRows(), nil),
        SPKTopicSection(@"Instants", SPKPrivacyInstantsRows(), nil),
        SPKTopicSection(@"Preview", SPKPrivacyPreviewRows(), nil),
    ];
}

@implementation SPKPrivacySettingsProvider

+ (SPKSetting *)rootSetting {
    SPKSetting *setting = SPKTopicNavigationSetting(@"Privacy", @"eye", 24.0, SPKPrivacySettingsSections());
    setting.searchKeywords = @"seen receipts read typing screenshot";
    return setting;
}

@end
