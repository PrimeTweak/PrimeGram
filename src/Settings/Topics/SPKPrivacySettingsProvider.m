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

// The eye of these panels: a round that leads to them, and the first thing their ⓘ explains.
static SPKSetting *SPKEyeButtonRound(NSString *helpText) {
    SPKSetting *round = [SPKSetting staticCellWithTitle:kSPKEyeButtonTitle subtitle:@"" icon:SPKSettingsIcon(@"eye")];
    round.helpText = helpText;
    return round;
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
    eyeStaysOn.helpText = @"Marks every story as seen after one tap on the eye button, until you tap again or leave.";
    SPKSettingApplyState(eyeStaysOn, @"For every story, until you leave", @"One story at a time");
    eyeStaysOn.searchKeywords = @"manual seen toggle eye button";
    eyeStaysOn.switchValueProvider = ^BOOL {
        return SPKStoryEyeButtonTogglesSeenReceipts();
    };
    eyeStaysOn.switchChangeHandler = ^(BOOL isOn) {
        SPKPreferenceSetObject(isOn ? @"toggle" : @"tap", kSPKStoryViewsModeKey);
    };

    SPKSetting *grayWatched = SPKSwitchSetting(@"Gray out watched stories", @"circle", @"stories_manual_seen_keep_local");
    grayWatched.helpText = @"Turns the stories you watched gray, without telling anyone that you watched.";
    SPKSettingApplyState(grayWatched, @"Watched stories turn gray", @"Watched stories keep their ring");
    grayWatched.searchKeywords = @"keep seen locally device grey gray ring tray unseen receipt";

    SPKSetting *grayedOut = [SPKSetting navigationCellWithTitle:@"Grayed-out stories" subtitle:nil icon:SPKSettingsIcon(@"history") viewController:SPKStoryLocalSeenListViewController()];
    grayedOut.helpText = @"Lists the people whose stories you turned gray. Swipe someone away to make their stories unseen again.";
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
    userList.holdPlace = @"The eye button of a story";
    userList.helpText = @"Lists the people who always see that you watched.";

    // The list used while people see that you watch.
    SPKSetting *includedList = [SPKSetting navigationCellWithTitle:SPKStoryManualSeenListTitle(NO) subtitle:nil icon:SPKSettingsIcon(@"users") viewController:nil];
    includedList.navViewControllerProvider = userList.navViewControllerProvider;
    includedList.accessoryTextProvider = ^NSString * {
        return [NSString stringWithFormat:@"%lu", (unsigned long)SPKStoryManualSeenUserList(NO).count];
    };
    includedList.helpText = @"Lists the only people who don't see that you watched. You can also add someone with Stop marking stories, in the action button of a story or a profile.";
    SPKSettingsApplyCondition(@[ includedList ], @"Turn on Story views", ^BOOL {
        return !SPKStoryManualSeenEnabled();
    });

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
    storyViews.helpText = @"Lets people see that you watched their story.";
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
    return SPKSettingApplyPanel(storyViews, @[ SPKEyeButtonRound(@"Tap it in a story to show that you watched it.") ], YES, ^NSArray * {
        return @[
            SPKPanelCircles(@"Mark as seen on", markSeenOn),
            SPKPanelCircles(@"Next story after", nextStoryAfter),
            SPKTopicSection(@"", @[ eyeStaysOn, grayWatched, grayedOut, userList, includedList ], nil)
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

    SPKSetting *asBubble = SPKSwitchSetting(@"Floating eye button", @"circle", @"msgs_seen_button_position");
    asBubble.helpText = @"Makes the eye button float above the message box. Drag it anywhere.";
    SPKSettingApplyState(asBubble, @"Drag it anywhere", @"It stays in the top bar");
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
    chatList.holdPlace = @"The eye button of a chat";
    chatList.helpText = @"Lists the chats that always see that you read them. You can also add a chat from its eye button.";

    SPKSettingsApplyCondition([markSeenOn arrayByAddingObjectsFromArray:@[ asBubble, chatList ]], @"Turn off Read receipts", ^BOOL {
        return [SPKUtils getBoolPref:@"msgs_manual_seen"];
    });

    // The list used while people see that you read.
    SPKSetting *includedList = [SPKSetting navigationCellWithTitle:SPKDirectManualSeenListTitle(NO) subtitle:nil icon:SPKSettingsIcon(@"users") viewController:nil];
    includedList.navViewControllerProvider = chatList.navViewControllerProvider;
    includedList.accessoryTextProvider = ^NSString * {
        return [NSString stringWithFormat:@"%lu", (unsigned long)SPKDirectManualSeenThreadCount(NO)];
    };
    includedList.helpText = @"Lists the only chats that don't see that you read them. You can also add a chat by holding it in the inbox.";
    SPKSettingsApplyCondition(@[ includedList ], @"Turn on Read receipts", ^BOOL {
        return ![SPKUtils getBoolPref:@"msgs_manual_seen"];
    });

    SPKSetting *readReceipts = SPKVisibleSwitchSetting(@"Read receipts", @"check", @"msgs_manual_seen", @"manually mark chats seen manual eye button");
    readReceipts.helpText = @"Lets people see that you read their messages.";
    readReceipts.panelTitle = kSPKEyeButtonTitle;
    SPKSettingApplyState(readReceipts, @"They see that you read it", @"Nobody sees that you read it");
    return SPKSettingApplyPanel(readReceipts, @[ SPKEyeButtonRound(@"Tap it in a chat to show that you read it.") ], YES, ^NSArray * {
        return @[ SPKPanelCircles(@"Mark as seen on", markSeenOn), SPKTopicSection(@"", @[ asBubble, chatList, includedList ], nil) ];
    });
}

// "Next photo after eye button", behind a switch that hides what was seen.
static SPKSetting *SPKSeenSettingWithNext(SPKSetting *setting, NSString *nextTitle, NSString *nextHelp, NSString *nextKey) {
    SPKSetting *next = SPKSwitchSetting(nextTitle, @"autoscroll", nextKey);
    next.helpText = nextHelp;
    SPKSettingApplyState(next, @"Moves on after the eye button", @"Stays on the same one");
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
    openedPhotos.helpText = @"Lets people see that you opened a disappearing photo or video, sent with View once or Allow replay.";
    SPKSettingApplyState(openedPhotos, @"They see that you opened it", @"Nobody sees that you opened it");
    SPKSeenSettingWithNext(openedPhotos, @"Next photo after eye button", @"Opens the next photo when the eye button marks this one as seen.", @"msgs_advance_visual_on_seen");

    SPKSetting *typing = SPKVisibleSwitchSetting(@"Typing indicator", @"keyboard", @"msgs_disable_typing", @"hide that you're typing status disable");
    typing.helpText = @"Lets people see that you are typing.";
    SPKSettingApplyState(typing, @"They see you typing", @"Nobody sees you typing");

    // One switch for disappearing photos and vanish mode.
    SPKSetting *screenshots = [SPKSetting switchCellWithTitle:@"Chat screenshots" icon:SPKScreenshotIcon() defaultsKey:@"msgs_disable_screenshot_detection"];
    screenshots.invertsSwitchValue = YES;
    screenshots.switchValueProvider = ^BOOL {
        return ![SPKUtils getBoolPref:@"msgs_disable_screenshot_detection"] || ![SPKUtils getBoolPref:@"msgs_hide_vanish_screenshot"];
    };
    screenshots.switchChangeHandler = ^(BOOL isOn) {
        SPKPreferenceSetObject(@(!isOn), @"msgs_disable_screenshot_detection");
        SPKPreferenceSetObject(@(!isOn), @"msgs_hide_vanish_screenshot");
    };
    screenshots.helpText = @"Tells people when you take a screenshot of a disappearing photo or video, or in vanish mode.";
    screenshots.searchKeywords = @"disable screenshot detection vanish view once media alert";
    SPKSettingApplyState(screenshots, @"They are told", @"Nobody is told");

    return @[ SPKReadReceiptsSetting(), openedPhotos, typing, screenshots ];
}

#pragma mark - Instants and previews

static NSArray<SPKSetting *> *SPKPrivacyInstantsRows(void) {
    SPKSetting *views = SPKVisibleSwitchSetting(@"Instant views", @"eye", @"instants_manual_seen", @"manually mark seen receipts unseen eye");
    views.helpText = @"Lets people see that you watched their Instant.";
    SPKSettingApplyState(views, @"They see that you watched", @"Nobody sees that you watched");
    SPKSeenSettingWithNext(views, @"Next Instant after eye button", @"Opens the next Instant when the eye button marks this one as seen.", @"instants_advance_on_manual_seen");

    SPKSetting *screenshots = SPKVisibleSwitchSetting(@"Instant screenshots", @"photo", @"instants_allow_screenshot", @"disable screenshot detection alert");
    screenshots.icon = SPKScreenshotIcon();
    screenshots.helpText = @"Tells people when you take a screenshot of their Instant.";
    SPKSettingApplyState(screenshots, @"They are told", @"Nobody is told");
    return @[ views, screenshots ];
}

static NSArray<SPKSetting *> *SPKPrivacyPreviewRows(void) {
    SPKSetting *stories = SPKSwitchSetting(@"Preview stories", @"story", @"stories_unlock_preview");
    stories.helpText = @"Lets you look at a story without being seen, when you hold it in the tray.";
    stories.searchKeywords = @"unlock story preview without being seen";
    stories.holdPlace = @"A story in the tray";
    stories.requiresRestart = YES;
    SPKSettingApplyState(stories, @"Hold a story to look", nil);

    SPKSetting *chats = SPKSwitchSetting(@"Preview chats", @"messages", @"msgs_unlock_preview");
    chats.helpText = @"Lets you read a chat without being seen, when you hold it in the inbox.";
    chats.searchKeywords = @"unlock preview without being seen";
    chats.holdPlace = @"A chat in the inbox";
    SPKSettingApplyState(chats, @"Hold a chat to read", nil);
    return @[ stories, chats ];
}

#pragma mark - Invisible

static NSString *const kSPKShownBeforeInvisibleKey = @"general_shown_before_invisible";

// One switch over everything people can see of you. Turned off, it brings back what was shown
// before.
static SPKSetting *SPKInvisibleSetting(NSArray<SPKSetting *> *rows) {
    SPKSetting *invisible = SPKSwitchSetting(@"Invisible", @"eye_off", kSPKShownBeforeInvisibleKey);
    invisible.drivesOthers = YES;
    invisible.helpText = @"Hides everything at once: nobody sees that you watched, read, typed or took a screenshot.";
    invisible.searchKeywords = @"ghost incognito hide everything anonymous";
    SPKSettingApplyState(invisible, @"Nobody sees what you do", @"Back to what was shown before");
    invisible.switchValueProvider = ^BOOL {
        for (SPKSetting *row in rows) {
            if (SPKSettingsSwitchRowIsOn(row))
                return NO;
        }
        return YES;
    };
    invisible.switchChangeHandler = ^(BOOL isOn) {
        NSArray<NSString *> *shownBefore = SPKPreferenceObjectForKey(kSPKShownBeforeInvisibleKey);
        NSMutableArray<NSString *> *shown = [NSMutableArray array];
        for (SPKSetting *row in rows) {
            if (SPKSettingsSwitchRowIsOn(row))
                [shown addObject:row.defaultsKey];
            // Without a memory of what was shown, everything comes back.
            BOOL shows = !isOn && (shownBefore.count == 0 || [shownBefore containsObject:row.defaultsKey]);
            if (row.switchChangeHandler)
                row.switchChangeHandler(shows);
            else
                SPKPreferenceSetObject(@(!shows), row.defaultsKey);
        }
        SPKPreferenceSetObject(isOn ? shown : @[], kSPKShownBeforeInvisibleKey);
    };
    return invisible;
}

static NSArray *SPKPrivacySettingsSections(void) {
    SPKSetting *storyViews = SPKStoryViewsSetting();
    NSArray<SPKSetting *> *messages = SPKPrivacyMessagesRows(), *instants = SPKPrivacyInstantsRows();
    NSArray<SPKSetting *> *seen = [[@[ storyViews ] arrayByAddingObjectsFromArray:messages] arrayByAddingObjectsFromArray:instants];
    return @[
        SPKTopicSection(@"", @[ SPKInvisibleSetting(seen) ], nil),
        SPKTopicSection(@"Stories", @[ storyViews ], nil),
        SPKTopicSection(@"Messages", messages, nil),
        SPKTopicSection(@"Instants", instants, nil),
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
