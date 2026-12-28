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
    eyeStaysOn.helpText = @"One tap marks every story as seen, until you tap again or leave.";
    SPKSettingApplyState(eyeStaysOn, @"For every story, until you leave", @"One story at a time");
    eyeStaysOn.searchKeywords = @"manual seen toggle eye button";
    eyeStaysOn.switchValueProvider = ^BOOL {
        return SPKStoryEyeButtonTogglesSeenReceipts();
    };
    eyeStaysOn.switchChangeHandler = ^(BOOL isOn) {
        SPKPreferenceSetObject(isOn ? @"toggle" : @"tap", kSPKStoryViewsModeKey);
    };

    SPKSetting *grayWatched = SPKSwitchSetting(@"Gray out watched stories", @"circle", @"stories_manual_seen_keep_local");
    grayWatched.helpText = @"Watched stories turn gray, and nobody is told that you watched.";
    SPKSettingApplyState(grayWatched, @"Watched stories turn gray", @"Watched stories keep their ring");
    grayWatched.searchKeywords = @"keep seen locally device grey gray ring tray unseen receipt";

    SPKSetting *grayedOut = [SPKSetting navigationCellWithTitle:@"Grayed-out stories" subtitle:nil icon:SPKSettingsIcon(@"history") viewController:SPKStoryLocalSeenListViewController()];
    grayedOut.helpText = @"Swipe someone away to make their stories unseen again.";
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
    userList.helpText = @"They always see that you watched.";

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
    storyViews.helpText = @"Off, nobody sees that you watched until you tap the eye button.";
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
    asBubble.helpText = @"The eye button floats above the message box. Drag it anywhere.";
    SPKSettingApplyState(asBubble, @"Drag it anywhere", @"Back in the top bar");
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
    chatList.helpText = @"They always see that you read them. The eye button can add one too.";

    SPKSettingsApplyCondition([markSeenOn arrayByAddingObjectsFromArray:@[ asBubble, chatList ]], @"Turn off Read receipts", ^BOOL {
        return [SPKUtils getBoolPref:@"msgs_manual_seen"];
    });

    SPKSetting *readReceipts = SPKVisibleSwitchSetting(@"Read receipts", @"check", @"msgs_manual_seen", @"manually mark chats seen manual eye button");
    readReceipts.helpText = @"Off, nobody sees that you read until you tap the eye button.";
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
    openedPhotos.helpText = @"The disappearing ones. Off, nobody knows until you tap the eye button.";
    SPKSettingApplyState(openedPhotos, @"They see that you opened it", @"Nobody sees that you opened it");
    SPKSeenSettingWithNext(openedPhotos, @"Next photo after eye button", @"Moves to the next photo once you mark this one as seen.", @"msgs_advance_visual_on_seen");

    SPKSetting *typing = SPKVisibleSwitchSetting(@"Typing status", @"keyboard", @"msgs_disable_typing", @"hide that you're typing indicator disable");
    typing.helpText = @"Off, nobody sees you typing.";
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
    screenshots.helpText = @"Of view-once media and vanish mode. Off, nobody is told.";
    screenshots.searchKeywords = @"disable screenshot detection vanish view once media alert";
    SPKSettingApplyState(screenshots, @"They are told", @"Nobody is told");

    return @[ SPKReadReceiptsSetting(), openedPhotos, typing, screenshots ];
}

#pragma mark - Instants and previews

static NSArray<SPKSetting *> *SPKPrivacyInstantsRows(void) {
    SPKSetting *views = SPKVisibleSwitchSetting(@"Instant views", @"eye", @"instants_manual_seen", @"manually mark seen receipts unseen eye");
    views.helpText = @"Off, nobody sees that you watched until you tap the eye button.";
    SPKSettingApplyState(views, @"They see that you watched", @"Nobody sees that you watched");
    SPKSeenSettingWithNext(views, @"Next Instant after eye button", @"Moves to the next Instant once you mark this one as seen.", @"instants_advance_on_manual_seen");

    SPKSetting *screenshots = SPKVisibleSwitchSetting(@"Instant screenshots", @"photo", @"instants_allow_screenshot", @"disable screenshot detection alert");
    screenshots.icon = SPKScreenshotIcon();
    screenshots.helpText = @"Off, nobody is told.";
    SPKSettingApplyState(screenshots, @"They are told", @"Nobody is told");
    return @[ views, screenshots ];
}

static NSArray<SPKSetting *> *SPKPrivacyPreviewRows(void) {
    SPKSetting *stories = SPKSwitchSetting(@"Preview stories", @"story", @"stories_unlock_preview");
    stories.helpText = @"Hold a story to look without being seen.";
    stories.searchKeywords = @"unlock story preview without being seen";
    stories.holdPlace = @"A story in the tray";
    stories.requiresRestart = YES;
    SPKSettingApplyState(stories, @"Hold a story to look", nil);

    SPKSetting *chats = SPKSwitchSetting(@"Preview chats", @"messages", @"msgs_unlock_preview");
    chats.helpText = @"Hold a chat to read without being seen.";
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
    invisible.helpText = @"On, the seven switches below are off: nobody sees that you watched, read, typed or took a screenshot. Off, what was shown before comes back.";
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
