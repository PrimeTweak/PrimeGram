#import "SPKMessagesSettingsProvider.h"

#import "../../Features/Messages/AccurateActiveStatus.h"
#import "../../Features/Messages/BackgroundNotification.h"
#import "../../Features/Messages/DeletedMessagesLog/SPKDeletedMessagesStorage.h"
#import "../../Features/Messages/DeletedMessagesLog/SPKDeletedMessagesViewController.h"
#import "../../Shared/Account/SPKAccountManager.h"
#import "../../Shared/ActionButton/SPKActionButtonConfiguration.h"
#import "../../Shared/Gallery/SPKGalleryLockViewController.h"
#import "../../Shared/Location/SPKFakeLocationSettingsViewController.h"
#import "../../Shared/Messages/SPKDirectHiddenChats.h"
#import "../../Shared/Messages/SPKDirectHiddenChatsLockManager.h"
#import "../../Shared/Messages/SPKPresenceTracking.h"
#import "../../Shared/UI/SPKDialog.h"
#import "../../Utils.h"
#import "../SPKSettingsViewController.h"
#import "../SPKTopicSettingsSupport.h"
#import "SPKMessagesPicture.h"

static NSString *const kSPKMessagesActionButtonEnabledKey = @"msgs_action_btn";
static NSString *const kSPKMessagesChatMediaButtonEnabledKey = @"msgs_action_btn_chat_media";
static NSString *const kSPKMessagesAudioCallConfirmKey = @"msgs_confirm_audio_call";
static NSString *const kSPKMessagesVideoCallConfirmKey = @"msgs_confirm_video_call";

static NSArray *SPKMessagesSettingsSections(void);

#pragma mark - Hidden chats

// The passcode belongs to the phone, not to one account.
static NSArray<SPKSetting *> *SPKHiddenChatsLockRows(void) {
    SPKSetting *lockSwitch = SPKSwitchSetting(@"Passcode lock", @"lock", @"");
    lockSwitch.helpText = @"Face ID, Touch ID or a passcode before hidden chats are revealed. The passcode is separate from the gallery and settings ones.";
    lockSwitch.searchKeywords = @"require authentication face id touch id";
    lockSwitch.switchValueProvider = ^BOOL {
        return [SPKDirectHiddenChatsLockManager sharedManager].isLockEnabled;
    };
    lockSwitch.switchChangeHandler = ^(BOOL enabled) {
        SPKDirectHiddenChatsLockManager *manager = [SPKDirectHiddenChatsLockManager sharedManager];
        UIViewController *presenter = SPKSettingsTopPresenter();
        if (enabled && !manager.isLockEnabled) {
            [SPKGalleryLockViewController presentMode:SPKGalleryLockModeSetPasscode
                                           forManager:manager
                                   fromViewController:presenter
                                           completion:^(__unused BOOL success) {
                                               SPKSettingsRefreshOpenPages();
                                           }];
            return;
        }
        if (!enabled && manager.isLockEnabled) {
            [SPKDialog presentFromController:presenter
                                       title:@"Turn off the hidden chats passcode"
                                     message:@"Revealing hidden chats will no longer ask for authentication."
                                     actions:@[
                                         [SPKDialogAction actionWithTitle:@"Cancel"
                                                                    style:SPKDialogActionStyleCancel
                                                                  handler:^{
                                                                      SPKSettingsRefreshOpenPages();
                                                                  }],
                                         [SPKDialogAction actionWithTitle:@"Disable"
                                                                    style:SPKDialogActionStyleDestructive
                                                                  handler:^{
                                                                      [manager removePasscode];
                                                                      SPKSettingsRefreshOpenPages();
                                                                  }],
                                     ]];
        }
    };

    SPKSetting *changePasscode = [SPKSetting buttonCellWithTitle:@"Change passcode"
                                                        subtitle:nil
                                                            icon:SPKSettingsIcon(@"key")
                                                          action:^{
                                                              [SPKGalleryLockViewController presentMode:SPKGalleryLockModeChangePasscode
                                                                                             forManager:[SPKDirectHiddenChatsLockManager sharedManager]
                                                                                     fromViewController:SPKSettingsTopPresenter()
                                                                                             completion:^(__unused BOOL success){
                                                                                             }];
                                                          }];
    changePasscode.helpText = @"Replaces the passcode after checking the current one.";
    return @[ lockSwitch, changePasscode ];
}

static SPKSetting *SPKHiddenChatsSetting(void) {
    SPKSetting *revealReset = [SPKSetting menuCellWithTitle:@"Hide again" icon:SPKSettingsIcon(@"clock") menu:SPKHiddenChatsRevealResetMenu()];
    revealReset.helpText = @"When revealed chats go back into hiding: on leaving the inbox, on leaving the app, or only when you hold the title again.";

    SPKSetting *notifications = SPKSwitchSetting(@"Notifications", @"notification_off", @"msgs_hidden_chats_mute_notifications");
    notifications.helpText = @"Mutes hidden chats on Instagram, messages and calls, so nothing arrives for them. Unhiding lifts the mute unless the chat was already muted.";
    notifications.searchKeywords = @"mute notifications hidden chats";
    // Also applies to chats that are already hidden.
    notifications.action = ^{
        SPKDirectHiddenChatsSyncNativeMute([SPKUtils getBoolPref:@"msgs_hidden_chats_mute_notifications"]);
    };

    SPKSetting *badge = SPKSwitchSetting(@"Badge", @"messages", @"msgs_hidden_chats_exclude_badge");
    badge.icon = SPKSettingsSystemIcon(@"app.badge", SPKSettingsCellIconPointSize, UIImageSymbolWeightRegular);
    badge.helpText = @"Unread messages in hidden chats stay out of the messages badge.";
    badge.searchKeywords = @"exclude from badge unread";

    SPKSetting *shareSheet = SPKSwitchSetting(@"Share sheet", @"share", @"msgs_hidden_chats_hide_in_share_sheet");
    shareSheet.helpText = @"Keeps hidden chats out of suggested recipients when sharing or starting a message. Search still finds them, and holding the group button shows them for that sheet.";
    shareSheet.searchKeywords = @"hide from share sheet recipients";

    SPKSetting *list = [SPKSetting navigationCellWithTitle:@"Chat list" subtitle:nil icon:SPKSettingsIcon(@"list") viewController:SPKDirectHiddenChatsListViewController()];
    // The number is hidden while the lock is on.
    list.accessoryTextProvider = ^NSString * {
        return [[SPKDirectHiddenChatsLockManager sharedManager] requiresAuthentication] ? @"" : [NSString stringWithFormat:@"%lu", (unsigned long)SPKDirectHiddenChatCount()];
    };
    list.helpText = @"Every hidden chat. Add one by username, or swipe a row to unhide it.";
    list.navigationGate = ^(void (^allow)(void)) {
        SPKDirectHiddenChatsAuthenticate(SPKSettingsTopPresenter(), ^(BOOL granted) {
            if (granted)
                allow();
        });
    };

    NSArray<SPKSetting *> *lockRows = SPKHiddenChatsLockRows();
    NSArray<SPKSetting *> *hideFrom = @[ notifications, badge, shareSheet ];
    SPKSettingsApplyCondition([[@[ revealReset, list ] arrayByAddingObjectsFromArray:hideFrom] arrayByAddingObjectsFromArray:lockRows], @"Turn on Hidden chats", ^BOOL {
        return [SPKUtils getBoolPref:@"msgs_hidden_chats"];
    });
    SPKSettingsApplyCondition(@[ lockRows.lastObject ], @"Turn on Passcode lock", ^BOOL {
        return [SPKUtils getBoolPref:@"msgs_hidden_chats"] && [SPKDirectHiddenChatsLockManager sharedManager].isLockEnabled;
    });

    SPKSetting *hiddenChats = SPKSwitchSetting(@"Hidden chats", @"messages_off", @"msgs_hidden_chats");
    hiddenChats.helpText = @"Hold a chat in the inbox to hide it, and hold the inbox title to bring hidden chats back.";
    hiddenChats.searchKeywords = @"hide chats conceal private inbox lock";
    SPKSettingApplyState(hiddenChats, @"Kept out of the inbox", nil);
    return SPKSettingApplyPanel(hiddenChats, @[ notifications, list ], YES, ^NSArray * {
        return @[
            SPKTopicSection(@"", @[ revealReset ], nil),
            SPKPanelCircles(@"Hide from", hideFrom),
            SPKTopicSection(@"", [@[ list ] arrayByAddingObjectsFromArray:lockRows], nil)
        ];
    });
}

#pragma mark - Activity notifications

static SPKSetting *SPKActivityNotificationsSetting(void) {
    // Runs after the preference is written.
    void (^askForNotifications)(void) = ^{
        if (SPKPresenceNotificationsEnabled() && [SPKUtils getBoolPref:@"msgs_presence_background_notification"])
            SPKBackgroundNotificationRequestAuthorization();
    };

    NSArray<SPKSetting *> *events = @[
        SPKSwitchSetting(@"Comes online", @"circle_check", @"msgs_presence_notify_online"),
        SPKSwitchSetting(@"Goes offline", @"circle_xmark", @"msgs_presence_notify_offline"),
        SPKSwitchSetting(@"Starts typing", @"keyboard", @"msgs_presence_notify_typing"),
        SPKSwitchSetting(@"Reads my message", @"eye", @"msgs_presence_notify_read")
    ];

    SPKSetting *people = [SPKSetting navigationCellWithTitle:@"People" subtitle:nil icon:SPKSettingsIcon(@"users") viewController:SPKPresenceListViewController()];
    people.accessoryTextProvider = ^NSString * {
        return [NSString stringWithFormat:@"%lu", (unsigned long)SPKPresencePeopleCount()];
    };
    people.helpText = @"Who you get notifications about. Add someone here, or hold the eye button in their chat.";

    SPKSetting *background = SPKSwitchSetting(@"Notify in background", @"notification", @"msgs_presence_background_notification");
    background.helpText = @"An iOS notification while you are in another app. Mostly for typing and read: Instagram stops checking who is online when it is not on screen.";
    background.action = askForNotifications;

    SPKSettingsApplyCondition([@[ people, background ] arrayByAddingObjectsFromArray:events], @"Turn on Activity notifications", ^BOOL {
        return [SPKUtils getBoolPref:@"msgs_presence_notifications"];
    });

    SPKSetting *master = SPKSwitchSetting(@"Activity notifications", @"user_check", @"msgs_presence_notifications");
    master.helpText = @"Tells you when people you choose come online, leave, type or read your messages. It works for as long as iOS keeps Instagram running.";
    master.searchKeywords = @"presence online offline typing read seen track";
    master.action = askForNotifications;
    SPKSettingApplyState(master, @"When people come or go", nil);
    return SPKSettingApplyPanel(master, [events subarrayWithRange:NSMakeRange(0, 2)], YES, ^NSArray * {
        return @[ SPKPanelCircles(@"When someone", events), SPKTopicSection(@"", @[ people, background ], nil) ];
    });
}

#pragma mark - Chat

static SPKSetting *SPKAccurateStatusSetting(void) {
    SPKSetting *interval = [SPKSetting stepperCellWithTitle:@"Check every" icon:SPKSettingsIcon(@"clock") defaultsKey:@"msgs_presence_refresh_interval" min:10 max:300 step:5 unit:@" s"];
    interval.searchKeywords = @"check active status refresh interval seconds presence online";
    interval.action = ^{
        SPKRefreshAccurateActiveStatus();
    };
    SPKSettingsApplyCondition(@[ interval ], @"Turn on Accurate active status", ^BOOL {
        return [SPKUtils getBoolPref:@"msgs_presence_accurate_status"];
    });

    SPKSetting *accurateStatus = SPKSwitchSetting(@"Accurate active status", @"circle", @"msgs_presence_accurate_status");
    accurateStatus.helpText = @"The green dot goes away as soon as someone leaves, instead of a few minutes later. It checks more often, which uses more battery.";
    accurateStatus.searchKeywords = @"presence online green dot refresh activity";
    accurateStatus.action = ^{
        SPKRefreshAccurateActiveStatus();
    };
    SPKSettingApplyState(accurateStatus, @"The green dot is exact", @"The green dot stays a few minutes");
    return SPKSettingApplyPanel(accurateStatus, @[ interval ], NO, ^NSArray * {
        return @[ SPKTopicSection(@"", @[ interval ], nil) ];
    });
}

// Its switch is on another page, so the row stays visible and names it.
static SPKSetting *SPKAudioGatedSwitch(NSString *title, NSString *iconName, NSString *defaultsKey) {
    SPKSetting *setting = SPKSwitchSetting(title, iconName, defaultsKey);
    setting.enabledProvider = ^BOOL {
        return [SPKUtils getBoolPref:@"downloads_audio_enabled"];
    };
    setting.requirementText = @"Turn on Audio downloads in Downloads";
    return setting;
}

static SPKSetting *SPKAttachmentsSetting(void) {
    SPKSetting *gallery = SPKSwitchSetting(@"Gallery", @"sparkle_gallery", @"msgs_upload_gallery_media");
    gallery.helpText = @"Adds Upload photo to the + menu of a chat, to send media from your PrimeGram Gallery.";
    gallery.searchKeywords = @"send photo from primegram gallery composer plus menu picture upload";

    SPKSetting *files = SPKSwitchSetting(@"Files", @"document", @"msgs_send_files");
    files.helpText = @"Adds Upload file to the + menu of a chat, to send a document from the Files app. Up to 25 MB, Instagram's own limit.";
    files.searchKeywords = @"send files document pdf upload composer plus menu";

    SPKSetting *audio = SPKSwitchSetting(@"Audio files", @"audio_upload", @"msgs_upload_audio_messages");
    audio.helpText = @"Send an audio file from your device as a voice message.";
    audio.searchKeywords = @"send audio upload composer plus menu voice video";

    SPKSetting *trimAudio = SPKSwitchSetting(@"Trim audio before sending", @"trim", @"msgs_audio_upload_trim");
    trimAudio.helpText = @"Adds a Trim & send option so you can cut the file before it goes out.";
    trimAudio.searchKeywords = @"cut editor length";
    SPKSettingsApplyCondition(@[ trimAudio ], @"Turn on Audio files", ^BOOL {
        return [SPKUtils getBoolPref:@"msgs_upload_audio_messages"];
    });

    SPKSetting *attachments = SPKGroupSetting(@"Attachments", @"circle_add", SPKGroupWordingTools, @[ gallery, files, audio ]);
    attachments.helpText = @"More to send from the + menu of a chat.";
    attachments.panelSectionsProvider = ^NSArray * {
        return @[ SPKTopicSection(@"", @[ trimAudio ], nil) ];
    };
    return attachments;
}

static SPKSetting *SPKHoldMessageSetting(void) {
    SPKSetting *downloadVoice = SPKAudioGatedSwitch(@"Download voice", @"audio_download", @"msgs_download_audio_messages");
    downloadVoice.helpText = @"Adds audio actions to the menu of voice messages.";
    downloadVoice.searchKeywords = @"download voice messages audio save";

    SPKSetting *gifTitle = SPKSwitchSetting(@"GIF title", @"gif", @"msgs_gif_title");
    gifTitle.helpText = @"Shows a GIF's name and channel in its message menu; tap to copy the name. Each lookup asks giphy.com about that GIF.";
    gifTitle.searchKeywords = @"gif name title channel giphy copy";

    SPKSetting *saveGifs = SPKSwitchSetting(@"Save GIFs and stickers", @"sticker", @"msgs_save_gifs");
    saveGifs.helpText = @"Adds a Save row to the menu of GIFs and animated stickers. They go to Photos.";
    saveGifs.searchKeywords = @"download gif sticker giphy save";

    SPKSetting *holdMessage = SPKGroupSetting(@"Hold a message", @"hand", SPKGroupWordingTools, @[ downloadVoice, gifTitle, saveGifs ]);
    holdMessage.helpText = @"What is added to the menu that opens when you hold a message.";
    return holdMessage;
}

static NSArray<SPKSetting *> *SPKChatRows(void) {
    SPKSetting *lastActiveFormat = [SPKSetting menuCellWithTitle:@"Exact last-active time" icon:SPKSettingsIcon(@"clock") menu:SPKLastActiveFormatMenu()];
    lastActiveFormat.helpText = @"Shows when the other person was last active as a time instead of \"2h ago\".";
    lastActiveFormat.searchKeywords = @"last active presence status smart date time exact";

    SPKSetting *sendHD = SPKSwitchSetting(@"Always send in HD", @"hd", @"msgs_send_hd");
    sendHD.helpText = @"Turns on Instagram's HD button each time you pick photos and videos for a chat. You can still turn it off there.";
    sendHD.searchKeywords = @"quality high resolution photo video send";
    SPKSettingApplyState(sendHD, @"In HD without asking", @"HD is off until you tap it");

    SPKSetting *sendSilently = SPKSwitchSetting(@"Send silently", @"notification_off", @"msgs_send_silently");
    sendSilently.helpText = @"Your messages arrive without a notification on the other person's phone.";
    sendSilently.searchKeywords = @"silent message without notification quiet";
    SPKSettingApplyState(sendSilently, @"No notification for them", @"They get a notification");

    SPKSetting *vanishSwipe = SPKVisibleSwitchSetting(@"Vanish mode swipe", @"arrow_up", @"msgs_disable_vanish_swipe_up", @"disable vanish mode swipe swipe-up gesture");
    vanishSwipe.helpText = @"Off stops the swipe up in a chat that turns on vanish mode.";
    SPKSettingApplyState(vanishSwipe, @"Swipe up turns it on", @"Swiping up does nothing");

    // Counted once per visit, since reading the log takes time.
    NSString *ownerPK = SPKAccountManager.currentAccountPK;
    NSUInteger deletedLogCount = ownerPK.length > 0 ? [SPKDeletedMessagesStorage allMessagesForOwnerPK:ownerPK].count : 0;
    SPKSetting *deletedLog = [SPKSetting navigationCellWithTitle:@"Deleted messages" subtitle:nil icon:SPKSettingsIcon(@"channels") viewController:[SPKDeletedMessagesViewController new]];
    deletedLog.searchKeywords = @"saved messages log unsent";
    deletedLog.userInfo = @{@"accessoryText" : [NSString stringWithFormat:@"%lu", (unsigned long)deletedLogCount]};

    return @[ lastActiveFormat, SPKAccurateStatusSetting(), SPKAttachmentsSetting(), SPKHoldMessageSetting(), sendHD, sendSilently, vanishSwipe, deletedLog ];
}

#pragma mark - Page

// Rebuilt each time it appears, so the numbers stay right.
@interface SPKMessagesSettingsViewController : SPKSettingsViewController
@end

@implementation SPKMessagesSettingsViewController

- (instancetype)init {
    return [super initWithTitle:@"Messages" sections:SPKMessagesSettingsSections()];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self replaceSections:SPKMessagesSettingsSections()];
}

@end

// The rows drawn by the picture.
static SPKMessagesPictureRows *SPKMessagesPictureSettings(void) {
    SPKMessagesPictureRows *rows = [SPKMessagesPictureRows new];

    rows.notesTray = SPKVisibleSwitchSetting(@"Notes tray", @"notes", @"msgs_hide_notes_tray", @"hide notes tray");
    rows.notesTray.helpText = @"Off removes the row of notes at the top of the inbox.";
    rows.noteText = [SPKSetting switchCellWithTitle:@"Copy note text"
                                               icon:SPKSettingsIcon(@"copy")
                                        defaultsKey:@"msgs_copy_note_text"];
    rows.noteText.helpText = @"Hold a note in the tray: Copy text appears when the note has text.";
    rows.downloadNotesAudio = SPKAudioGatedSwitch(@"Download Notes audio", @"audio_download", @"msgs_download_notes_audio");
    rows.downloadNotesAudio.helpText = @"Hold a note in the tray: Save audio appears when the note has audio. Needs Audio downloads, in Downloads.";
    rows.friendsMap = SPKVisibleSwitchSetting(@"Friends map", @"map", @"msgs_hide_friends_map", @"hide friends map");
    rows.mutedIcon = SPKVisibleSwitchSetting(@"Muted icon", @"notification_off", @"msgs_hide_muted_icon", @"hide muted icon bell mute chats");
    rows.mutedIcon.helpText = @"Off removes the crossed-out bell from muted chats. They stay muted.";
    // The same switch as on Ads & suggestions.
    rows.suggestedChats = SPKVisibleSwitchSetting(@"Suggested chats", @"messages", @"msgs_hide_suggested_chats", nil);

    NSString *elementKeywords = @"hide chat elements reels blend audio video call flag button";
    rows.reelsBlend = SPKVisibleSwitchSetting(@"Reels blend", @"blend", @"msgs_hide_reels_blend", elementKeywords);
    rows.audioCall = SPKVisibleSwitchSetting(@"Audio call", @"call", @"msgs_hide_audio_call_btn", elementKeywords);
    rows.videoCall = SPKVisibleSwitchSetting(@"Video call", @"video", @"msgs_hide_video_call_btn", elementKeywords);
    rows.flagButton = SPKVisibleSwitchSetting(@"Flag button", @"flag", @"msgs_hide_flag_btn", elementKeywords);

    rows.keepUnsent = [SPKSetting switchCellWithTitle:@"Unsent messages"
                                                 icon:SPKSettingsIcon(@"undo_circle")
                                          defaultsKey:@"msgs_keep_deleted"];
    rows.keepUnsent.helpText = @"On, unsent messages stay in the chat with an undo marker until the inbox reloads. Its options choose what to save in Deleted messages.";
    rows.keepUnsent.searchKeywords = @"keep unsent deleted messages unsend";

    rows.logDeleted = [SPKSetting switchCellWithTitle:@"Log deleted messages" icon:SPKSettingsIcon(@"logs") defaultsKey:@"msgs_deleted_log"];
    rows.logDeleted.helpText = @"Saves each message before it disappears, including view-once media, until you clear the log.";
    rows.logReactions = [SPKSetting switchCellWithTitle:@"Log removed reactions" icon:SPKSettingsIcon(@"reactions") defaultsKey:@"msgs_deleted_log_reactions"];
    rows.logReactions.helpText = @"Saves the reactions people take back.";
    rows.skipExcluded = [SPKSetting switchCellWithTitle:@"Skip excluded chats" icon:SPKSettingsIcon(@"circle_off") defaultsKey:@"msgs_deleted_log_respect_seen_list"];
    rows.skipExcluded.helpText = @"Leaves the chats excluded from the eye button, in Privacy, out of the log and its notifications.";
    rows.backgroundNotification = [SPKSetting switchCellWithTitle:@"Notify in background" icon:SPKSettingsIcon(@"notification") defaultsKey:@"msgs_unsent_background_notification"];
    rows.backgroundNotification.helpText = @"A notification when someone unsends a message while you are in another app. It works for as long as iOS keeps Instagram running.";
    // Runs after the preference is written.
    rows.backgroundNotification.action = ^{
        if ([SPKUtils getBoolPref:@"msgs_unsent_background_notification"])
            SPKBackgroundNotificationRequestAuthorization();
    };
    NSArray<SPKSetting *> *logRows = @[ rows.logDeleted, rows.logReactions, rows.skipExcluded, rows.backgroundNotification ];
    SPKSettingsApplyCondition(logRows, @"Turn on Unsent messages", ^BOOL {
        return [SPKUtils getBoolPref:@"msgs_keep_deleted"];
    });
    for (SPKSetting *row in logRows)
        row.searchKeywords = @"what to save log deleted removed reactions respect seen chat list";

    rows.chatMediaButton = SPKActionButtonSwitchSetting(kSPKMessagesChatMediaButtonEnabledKey);
    rows.chatMediaButton.title = @"Action button on chat photos";
    rows.chatMediaButton.icon = SPKSettingsIcon(@"photo");
    rows.chatMediaButton.helpText = @"On photos and videos opened full screen from a chat, in place of Instagram's Save button.";
    rows.disappearingButton = SPKActionButtonSwitchSetting(kSPKMessagesActionButtonEnabledKey);
    rows.disappearingButton.title = @"Action button on disappearing photos";
    rows.disappearingButton.icon = SPKSettingsIcon(@"view_once");
    rows.disappearingButton.helpText = @"On photos and videos that disappear once seen, above the message field.";
    return rows;
}

static NSArray *SPKMessagesSettingsSections(void) {
    SPKSetting *replayViewOnce = SPKSwitchSetting(@"Replay view-once media", @"view_once", @"msgs_disable_view_once");
    replayViewOnce.helpText = @"Photos and videos sent to view once can be opened again.";
    replayViewOnce.searchKeywords = @"disable view-once limitations replay view twice limit";
    SPKSettingApplyState(replayViewOnce, @"Opens as often as you want", @"Opens once, then it is gone");

    SPKSetting *stayOnMessage = SPKSwitchSetting(@"Stay on current message", @"autoplay_off", @"msgs_stop_visual_auto_advance");
    stayOnMessage.helpText = @"Keeps a disappearing photo or video open when it ends, instead of jumping to the next one.";
    stayOnMessage.searchKeywords = @"stop next replay end vanishing";
    SPKSettingApplyState(stayOnMessage, @"Waits for your tap", @"Jumps to the next one");

    SPKSetting *confirmations = SPKConfirmationsSetting(@[
        SPKSwitchSetting(@"Audio call", @"call", kSPKMessagesAudioCallConfirmKey),
        SPKSwitchSetting(@"Video call", @"video", kSPKMessagesVideoCallConfirmKey),
        SPKSwitchSetting(@"Inbox refresh", @"arrow_cw", @"msgs_confirm_refresh"),
        SPKSwitchSetting(@"Double tap", @"hand_point", @"msgs_confirm_double_tap"),
        SPKSwitchSetting(@"Reactions", @"reactions", @"msgs_confirm_reaction"),
        SPKSwitchSetting(@"Send reel to chat", @"reels", @"msgs_confirm_reel_send_to_thread"),
        SPKSwitchSetting(@"Voice messages", @"voice", @"msgs_confirm_voice_msg"),
        SPKSwitchSetting(@"Vanish mode", @"vanish", @"msgs_confirm_vanish_mode"),
        SPKSwitchSetting(@"Theme change", @"palette", @"msgs_confirm_theme_change")
    ]);

    SPKMessagesPictureRows *shown = SPKMessagesPictureSettings();
    return @[
        SPKTopicPictureSection(@[
            shown.notesTray, shown.noteText, shown.downloadNotesAudio, shown.friendsMap, shown.reelsBlend, shown.audioCall, shown.videoCall, shown.flagButton,
            shown.mutedIcon, shown.keepUnsent, shown.logDeleted, shown.logReactions, shown.skipExcluded, shown.backgroundNotification,
            shown.chatMediaButton, shown.disappearingButton
        ],
                               @[ shown.suggestedChats ],
                               ^SPKSettingsPictureView * {
                                   return [[SPKMessagesPicture alloc] initWithRows:shown];
                               }),
        SPKTopicSection(@"Inbox", @[ SPKHiddenChatsSetting(), SPKActivityNotificationsSetting(), SPKFakeLocationSetting() ], nil),
        SPKTopicSection(@"Chat", SPKChatRows(), nil),
        SPKTopicSection(@"Disappearing", @[ replayViewOnce, stayOnMessage ], nil),
        SPKTopicSection(@"", @[ SPKActionButtonRowSetting(SPKActionButtonSourceDirect, @[ shown.chatMediaButton, shown.disappearingButton ]), confirmations ], nil),
    ];
}

@implementation SPKMessagesSettingsProvider

+ (SPKSetting *)rootSetting {
    SPKSetting *setting = [SPKSetting navigationCellWithTitle:@"Messages"
                                                     subtitle:nil
                                                         icon:SPKSettingsIcon(@"messages")
                                               viewController:[[SPKMessagesSettingsViewController alloc] init]];
    setting.searchSectionsProvider = ^NSArray * {
        return SPKMessagesSettingsSections();
    };
    return SPKSettingApplyIconTint(setting, [SPKUtils SPKColor_InstagramPrimaryText]);
}

@end
