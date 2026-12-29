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
    lockSwitch.helpText = @"Asks for Face ID, Touch ID or a passcode before showing hidden chats. This passcode is separate from PrimeGram's and the Gallery's.";
    SPKSettingApplyState(lockSwitch, @"Asks for a passcode", @"Shows them without a passcode");
    lockSwitch.searchKeywords = @"require authentication face id touch id";
    lockSwitch.switchValueProvider = ^BOOL {
        return [SPKDirectHiddenChatsLockManager sharedManager].isLockEnabled;
    };
    __weak SPKSetting *weakLockSwitch = lockSwitch;
    lockSwitch.switchChangeHandler = ^(BOOL enabled) {
        // Kept until the answer, since the page can make its rows again.
        SPKSetting *row = weakLockSwitch;
        SPKDirectHiddenChatsLockManager *manager = [SPKDirectHiddenChatsLockManager sharedManager];
        UIViewController *presenter = SPKSettingsTopPresenter();
        if (enabled && !manager.isLockEnabled) {
            [SPKGalleryLockViewController presentMode:SPKGalleryLockModeSetPasscode
                                           forManager:manager
                                   fromViewController:presenter
                                           completion:^(__unused BOOL success) {
                                               SPKSettingsRefreshOpenPages();
                                               SPKSettingsAnnounceSwitch(row, YES);
                                           }];
            return;
        }
        if (!enabled && manager.isLockEnabled) {
            [SPKDialog presentFromController:presenter
                                       title:@"Turn off the hidden chats passcode"
                                     message:@"Hidden chats show without a passcode. They stay hidden until you hold the inbox title."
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
                                                                      SPKSettingsAnnounceSwitch(row, NO);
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
    changePasscode.helpText = @"Changes the passcode of hidden chats, after asking for the current one.";
    return @[ lockSwitch, changePasscode ];
}

static SPKSetting *SPKHiddenChatsSetting(void) {
    SPKSetting *revealReset = [SPKSetting menuCellWithTitle:@"Hide again" icon:SPKSettingsIcon(@"clock") menu:SPKHiddenChatsRevealResetMenu()];
    revealReset.helpText = @"Chooses when hidden chats hide again after you showed them.";
    revealReset.searchKeywords = @"reveal hidden chats";

    SPKSetting *notifications = SPKSwitchSetting(@"Notifications", @"notification_off", @"msgs_hidden_chats_mute_notifications");
    notifications.helpText = @"Mutes hidden chats on Instagram, calls included.";
    notifications.searchKeywords = @"mute notifications hidden chats";
    // Also applies to chats that are already hidden.
    notifications.action = ^{
        SPKDirectHiddenChatsSyncNativeMute([SPKUtils getBoolPref:@"msgs_hidden_chats_mute_notifications"]);
    };

    SPKSetting *badge = SPKSwitchSetting(@"Unread badge", @"messages", @"msgs_hidden_chats_exclude_badge");
    badge.helpText = @"Leaves hidden chats out of the unread messages badge.";
    badge.icon = SPKSettingsSystemIcon(@"app.badge", SPKSettingsCellIconPointSize, UIImageSymbolWeightRegular);
    badge.searchKeywords = @"exclude from badge unread";

    SPKSetting *shareSheet = SPKSwitchSetting(@"Share sheet", @"share", @"msgs_hidden_chats_hide_in_share_sheet");
    shareSheet.helpText = @"Leaves hidden chats out of the share sheet's suggestions. Search still finds them.";
    shareSheet.searchKeywords = @"hide from share sheet recipients";

    SPKSetting *list = [SPKSetting navigationCellWithTitle:@"Chat list" subtitle:nil icon:SPKSettingsIcon(@"list") viewController:SPKDirectHiddenChatsListViewController()];
    list.helpText = @"Lists every hidden chat. Add one by username, or swipe a row to unhide it.";
    // The number is hidden while the lock is on.
    list.accessoryTextProvider = ^NSString * {
        return [[SPKDirectHiddenChatsLockManager sharedManager] requiresAuthentication] ? @"" : [NSString stringWithFormat:@"%lu", (unsigned long)SPKDirectHiddenChatCount()];
    };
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
    hiddenChats.helpText = @"Adds Hide chat to the menu you get by holding a chat. Hold the inbox title to show the hidden ones.";
    hiddenChats.holdPlace = @"A chat, or the inbox title to bring them back";
    hiddenChats.searchKeywords = @"hide chats conceal private inbox lock";
    SPKSettingApplyState(hiddenChats, @"Hold a chat to hide it", @"Every chat is back in the inbox");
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
    people.helpText = @"Chooses the people you are told about. You can also hold the eye button in their chat.";

    SPKSetting *background = SPKSwitchSetting(@"Notify in background", @"notification", @"msgs_presence_background_notification");
    background.helpText = @"Tells you when someone types or reads while you use another app, but not who is online. It stops if you close Instagram.";
    SPKSettingApplyState(background, @"While you use another app", @"Only inside Instagram");
    background.action = askForNotifications;

    SPKSettingsApplyCondition([@[ people, background ] arrayByAddingObjectsFromArray:events], @"Turn on Activity notifications", ^BOOL {
        return [SPKUtils getBoolPref:@"msgs_presence_notifications"];
    });

    SPKSetting *master = SPKSwitchSetting(@"Activity notifications", @"user_check", @"msgs_presence_notifications");
    master.helpText = @"Tells you when the people you choose come online, leave, type or read your message.";
    master.searchKeywords = @"presence online offline typing read seen track";
    master.action = askForNotifications;
    SPKSettingApplyState(master, @"When the people you choose are active", @"You are not told");
    return SPKSettingApplyPanel(master, [events subarrayWithRange:NSMakeRange(0, 2)], YES, ^NSArray * {
        return @[ SPKPanelCircles(@"When someone", events), SPKTopicSection(@"", @[ people, background ], nil) ];
    });
}

#pragma mark - Chat

static SPKSetting *SPKAccurateStatusSetting(void) {
    SPKSetting *interval = [SPKSetting stepperCellWithTitle:@"Check every" icon:SPKSettingsIcon(@"clock") defaultsKey:@"msgs_presence_refresh_interval" min:10 max:300 step:5 unit:@" s"];
    interval.helpText = @"Chooses how often PrimeGram checks who is still online.";
    interval.searchKeywords = @"check active status refresh interval seconds presence online";
    interval.action = ^{
        SPKRefreshAccurateActiveStatus();
    };
    SPKSettingsApplyCondition(@[ interval ], @"Turn on Accurate active status", ^BOOL {
        return [SPKUtils getBoolPref:@"msgs_presence_accurate_status"];
    });

    SPKSetting *accurateStatus = SPKSwitchSetting(@"Accurate active status", @"circle", @"msgs_presence_accurate_status");
    accurateStatus.helpText = @"Removes the green dot as soon as someone leaves. Uses more battery.";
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
    gallery.helpText = @"Sends photos and videos from PrimeGram's Gallery.";
    gallery.searchKeywords = @"send photo from primegram gallery composer plus menu picture upload";

    SPKSetting *files = SPKSwitchSetting(@"Files", @"document", @"msgs_send_files");
    files.helpText = @"Sends a document from the Files app, up to 25 MB.";
    files.searchKeywords = @"send files document pdf upload composer plus menu";

    SPKSetting *audio = SPKSwitchSetting(@"Audio files", @"audio_upload", @"msgs_upload_audio_messages");
    audio.helpText = @"Sends a sound from your device as a voice message.";
    audio.searchKeywords = @"send audio upload composer plus menu voice video";

    SPKSetting *trimAudio = SPKSwitchSetting(@"Trim audio before sending", @"trim", @"msgs_audio_upload_trim");
    trimAudio.helpText = @"Adds Trim & send, to cut a sound before sending it.";
    SPKSettingApplyState(trimAudio, @"Cut the file before it goes out", @"Sent whole");
    trimAudio.searchKeywords = @"cut editor length";
    SPKSettingsApplyCondition(@[ trimAudio ], @"Turn on Audio files", ^BOOL {
        return [SPKUtils getBoolPref:@"msgs_upload_audio_messages"];
    });

    SPKSetting *attachments = SPKGroupSetting(@"Attachments", @"circle_add", SPKGroupWordingTools, @[ gallery, files, audio ]);
    attachments.helpText = @"Adds Gallery, Files and Audio files to the + menu of a chat.";
    attachments.panelSectionsProvider = ^NSArray * {
        return @[ SPKTopicSection(@"", @[ trimAudio ], nil) ];
    };
    return attachments;
}

static SPKSetting *SPKHoldMessageSetting(void) {
    SPKSetting *downloadVoice = SPKAudioGatedSwitch(@"Download voice messages", @"audio_download", @"msgs_download_audio_messages");
    downloadVoice.helpText = @"Adds Audio to the menu of a voice message, to save, share or play it.";
    downloadVoice.searchKeywords = @"download voice messages audio save";

    SPKSetting *gifTitle = SPKSwitchSetting(@"GIF title", @"gif", @"msgs_gif_title");
    gifTitle.helpText = @"Shows the name of a GIF in its menu. Tap the name to copy it. It is looked up on giphy.com.";
    gifTitle.searchKeywords = @"gif name title channel giphy copy";

    SPKSetting *saveGifs = SPKSwitchSetting(@"Save GIFs and stickers", @"sticker", @"msgs_save_gifs");
    saveGifs.helpText = @"Adds Save to the menu of a GIF or sticker, to keep it in Photos.";
    saveGifs.searchKeywords = @"download gif sticker giphy save";

    SPKSetting *holdMessage = SPKGroupSetting(@"Message tools", @"hand", SPKGroupWordingTools, @[ downloadVoice, gifTitle, saveGifs ]);
    holdMessage.helpText = @"Adds options for voice messages, GIFs and stickers to the menu you get by holding a message.";
    holdMessage.holdPlace = @"A message";
    return holdMessage;
}

static SPKSetting *SPKLastActiveSetting(void) {
    SPKSetting *lastActiveFormat = [SPKSetting menuCellWithTitle:@"Exact last-active time" icon:SPKSettingsIcon(@"clock") menu:SPKLastActiveFormatMenu()];
    lastActiveFormat.helpText = @"Shows the exact time someone was last active. Smart adds the date only when it was another day.";
    lastActiveFormat.searchKeywords = @"last active presence status smart date time exact";
    return lastActiveFormat;
}

static SPKSetting *SPKSendHDSetting(void) {
    SPKSetting *sendHD = SPKSwitchSetting(@"Always send in HD", @"hd", @"msgs_send_hd");
    sendHD.helpText = @"Turns HD on each time you pick photos and videos. You can still turn it off before sending.";
    sendHD.searchKeywords = @"quality high resolution photo video send";
    SPKSettingApplyState(sendHD, @"In HD without asking", @"HD is off until you tap it");
    return sendHD;
}

static NSArray<SPKSetting *> *SPKChatRows(void) {
    SPKSetting *sendSilently = SPKSwitchSetting(@"Send silently", @"notification_off", @"msgs_send_silently");
    sendSilently.helpText = @"Sends your messages without a notification on their phone.";
    sendSilently.searchKeywords = @"silent message without notification quiet";
    SPKSettingApplyState(sendSilently, @"No notification for them", @"They get a notification");

    SPKSetting *vanishSwipe = SPKVisibleSwitchSetting(@"Vanish mode swipe", @"arrow_up", @"msgs_disable_vanish_swipe_up", @"disable vanish mode swipe swipe-up gesture");
    vanishSwipe.helpText = @"Opens vanish mode when you swipe up in a chat.";
    SPKSettingApplyState(vanishSwipe, @"Swiping up turns it on", @"Swiping up does nothing");

    // Counted once per visit, since reading the log takes time.
    NSString *ownerPK = SPKAccountManager.currentAccountPK;
    NSUInteger deletedLogCount = ownerPK.length > 0 ? [SPKDeletedMessagesStorage allMessagesForOwnerPK:ownerPK].count : 0;
    SPKSetting *deletedLog = [SPKSetting navigationCellWithTitle:@"Deleted messages" subtitle:nil icon:SPKSettingsIcon(@"channels") viewController:[SPKDeletedMessagesViewController new]];
    deletedLog.searchKeywords = @"saved messages log unsent";
    deletedLog.userInfo = @{@"accessoryText" : [NSString stringWithFormat:@"%lu", (unsigned long)deletedLogCount]};

    return @[ deletedLog, sendSilently, vanishSwipe ];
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
    rows.notesTray.helpText = @"Shows the row of notes at the top of the inbox.";
    rows.noteText = [SPKSetting switchCellWithTitle:@"Copy note text"
                                               icon:SPKSettingsIcon(@"copy")
                                        defaultsKey:@"msgs_copy_note_text"];
    rows.noteText.helpText = @"Adds Copy text to the menu you get by holding a note.";
    rows.noteText.holdPlace = @"A note";
    SPKSettingApplyState(rows.noteText, @"Hold a note to copy it", nil);
    rows.downloadNotesAudio = SPKAudioGatedSwitch(@"Download note audio", @"audio_download", @"msgs_download_notes_audio");
    rows.downloadNotesAudio.helpText = @"Adds Audio to the menu you get by holding a note, to save, share or play its sound. Needs Audio downloads, in Downloads.";
    rows.downloadNotesAudio.holdPlace = @"A note with music";
    SPKSettingApplyState(rows.downloadNotesAudio, @"Hold a note to save its sound", nil);
    rows.friendsMap = SPKVisibleSwitchSetting(@"Friends map", @"map", @"msgs_hide_friends_map", @"hide friends map");
    rows.friendsMap.helpText = @"Shows the map of your friends at the top of the inbox.";
    rows.mutedIcon = SPKVisibleSwitchSetting(@"Muted icon", @"notification_off", @"msgs_hide_muted_icon", @"hide muted icon bell mute chats");
    rows.mutedIcon.helpText = @"Shows the crossed-out bell on muted chats.";
    // The same switch as on Ads & suggestions.
    rows.suggestedChats = SPKVisibleSwitchSetting(@"Suggested chats", @"messages", @"msgs_hide_suggested_chats", @"hide suggested channels");
    rows.suggestedChats.helpText = @"Shows the chats Instagram suggests in Messages, such as channels.";

    NSString *elementKeywords = @"hide chat elements reels blend audio video call flag button";
    rows.reelsBlend = SPKVisibleSwitchSetting(@"Reels blend", @"blend", @"msgs_hide_reels_blend", elementKeywords);
    rows.reelsBlend.helpText = @"Shows the Blend button of a chat, which opens the reels picked for both of you.";
    rows.audioCall = SPKVisibleSwitchSetting(@"Audio call button", @"call", @"msgs_hide_audio_call_btn", elementKeywords);
    rows.videoCall = SPKVisibleSwitchSetting(@"Video call button", @"video", @"msgs_hide_video_call_btn", elementKeywords);
    rows.flagButton = SPKVisibleSwitchSetting(@"Flag button", @"flag", @"msgs_hide_flag_btn", elementKeywords);
    rows.flagButton.helpText = @"Shows the flag button at the top of a chat, which marks it for later.";

    rows.lastActive = SPKLastActiveSetting();
    rows.accurateStatus = SPKAccurateStatusSetting();
    rows.holdMessage = SPKHoldMessageSetting();
    rows.sendHD = SPKSendHDSetting();
    rows.attachments = SPKAttachmentsSetting();

    rows.keepUnsent = [SPKSetting switchCellWithTitle:@"Unsent messages"
                                                 icon:SPKSettingsIcon(@"undo_circle")
                                          defaultsKey:@"msgs_keep_deleted"];
    rows.keepUnsent.helpText = @"Keeps the messages people unsend until the inbox reloads.";
    rows.keepUnsent.searchKeywords = @"keep unsent deleted messages unsend";

    rows.logDeleted = [SPKSetting switchCellWithTitle:@"Log deleted messages" icon:SPKSettingsIcon(@"logs") defaultsKey:@"msgs_deleted_log"];
    rows.logDeleted.helpText = @"Saves the messages people unsend in Deleted messages, disappearing photos and videos included.";
    SPKSettingApplyState(rows.logDeleted, @"Kept until you clear the log", @"Nothing new is kept");
    rows.logReactions = [SPKSetting switchCellWithTitle:@"Log removed reactions" icon:SPKSettingsIcon(@"reactions") defaultsKey:@"msgs_deleted_log_reactions"];
    rows.logReactions.helpText = @"Also saves the reactions people take back.";
    SPKSettingApplyState(rows.logReactions, @"Kept with the messages", nil);
    rows.skipExcluded = [SPKSetting switchCellWithTitle:@"Skip excluded chats" icon:SPKSettingsIcon(@"circle_off") defaultsKey:@"msgs_deleted_log_respect_seen_list"];
    rows.skipExcluded.helpText = @"Leaves the chats you excluded in Privacy out of the log.";
    SPKSettingApplyState(rows.skipExcluded, @"Excluded chats are left out", @"Every chat is kept");
    rows.backgroundNotification = [SPKSetting switchCellWithTitle:@"Notify in background" icon:SPKSettingsIcon(@"notification") defaultsKey:@"msgs_unsent_background_notification"];
    rows.backgroundNotification.helpText = @"Tells you when someone unsends a message while you use another app. It stops if you close Instagram.";
    SPKSettingApplyState(rows.backgroundNotification, @"While you use another app", @"Only inside Instagram");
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
    rows.chatMediaButton.helpText = @"Replaces Instagram's Save button with the action button, on photos and videos opened from a chat.";
    rows.disappearingButton = SPKActionButtonSwitchSetting(kSPKMessagesActionButtonEnabledKey);
    rows.disappearingButton.helpText = @"Adds the action button above the message box, on disappearing photos and videos.";
    rows.disappearingButton.title = @"Action button on disappearing photos";
    rows.disappearingButton.icon = SPKSettingsIcon(@"view_once");
    return rows;
}

static NSArray *SPKMessagesSettingsSections(void) {
    SPKSetting *replayViewOnce = SPKSwitchSetting(@"Replay view-once media", @"view_once", @"msgs_disable_view_once");
    replayViewOnce.helpText = @"Lets you replay the photos and videos people send with View once.";
    replayViewOnce.searchKeywords = @"disable view-once limitations replay view twice limit";
    SPKSettingApplyState(replayViewOnce, @"View once can be replayed", @"View once opens only once");

    SPKSetting *stayOnMessage = SPKSwitchSetting(@"Stay on current video", @"autoplay_off", @"msgs_stop_visual_auto_advance");
    stayOnMessage.helpText = @"Keeps a disappearing video on screen when it ends, instead of moving to the next one.";
    stayOnMessage.searchKeywords = @"stop next replay end vanishing";
    SPKSettingApplyState(stayOnMessage, @"Never moves on by itself", @"Moves on when it ends");

    SPKSetting *confirmations = SPKConfirmationsSetting(@[
        SPKSwitchSetting(@"Audio call", @"call", kSPKMessagesAudioCallConfirmKey),
        SPKSwitchSetting(@"Video call", @"video", kSPKMessagesVideoCallConfirmKey),
        SPKSwitchSetting(@"Refresh inbox", @"arrow_cw", @"msgs_confirm_refresh"),
        SPKSwitchSetting(@"Double tap", @"hand_point", @"msgs_confirm_double_tap"),
        SPKSwitchSetting(@"Reactions", @"reactions", @"msgs_confirm_reaction"),
        SPKSwitchSetting(@"Send reel to chat", @"reels", @"msgs_confirm_reel_send_to_thread"),
        SPKSwitchSetting(@"Voice messages", @"voice", @"msgs_confirm_voice_msg"),
        SPKSwitchSetting(@"Vanish mode", @"vanish", @"msgs_confirm_vanish_mode"),
        SPKSwitchSetting(@"Change theme", @"palette", @"msgs_confirm_theme_change")
    ]);

    SPKMessagesPictureRows *shown = SPKMessagesPictureSettings();
    return @[
        SPKTopicPictureSection(@[
            shown.notesTray, shown.noteText, shown.downloadNotesAudio, shown.friendsMap, shown.reelsBlend, shown.audioCall, shown.videoCall, shown.flagButton,
            shown.mutedIcon, shown.lastActive, shown.accurateStatus, shown.holdMessage, shown.sendHD, shown.attachments, shown.keepUnsent, shown.logDeleted,
            shown.logReactions, shown.skipExcluded, shown.backgroundNotification, shown.chatMediaButton, shown.disappearingButton
        ],
                               @[ shown.suggestedChats ],
                               ^SPKSettingsPictureView * {
                                   return [[SPKMessagesPicture alloc] initWithRows:shown];
                               }),
        SPKTopicSceneSection(0, @"Inbox", @[ SPKHiddenChatsSetting(), SPKActivityNotificationsSetting(), SPKFakeLocationSetting() ]),
        SPKTopicSceneSection(1, @"Chat", SPKChatRows()),
        SPKTopicSceneSection(2, @"Media", @[ replayViewOnce, stayOnMessage, SPKActionButtonRowSetting(SPKActionButtonSourceDirect) ]),
        SPKTopicSection(@"", @[ confirmations ], nil),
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
