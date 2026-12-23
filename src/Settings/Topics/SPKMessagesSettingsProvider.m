#import "SPKMessagesSettingsProvider.h"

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
#import "../SPKToggleMenu.h"
#import "../SPKTopicSettingsSupport.h"
#import "SPKMessagesPicture.h"

static NSString *const kSPKMessagesActionButtonEnabledKey = @"msgs_action_btn";
static NSString *const kSPKMessagesActionButtonChatMediaKey = @"msgs_action_btn_chat_media";
static NSString *const kSPKMessagesAudioCallConfirmKey = @"msgs_confirm_audio_call";
static NSString *const kSPKMessagesVideoCallConfirmKey = @"msgs_confirm_video_call";

static NSArray *SPKMessagesSettingsSections(void);
static NSArray *SPKHiddenChatsSettingsSections(void);

// The passcode lives in the keychain, so this lock covers the device rather than
// one account.
static NSArray<SPKSetting *> *SPKHiddenChatsLockRows(void) {
    SPKSetting *lockSwitch = [SPKSetting switchCellWithTitle:@"Passcode lock"
                                                        icon:SPKSettingsIcon(@"lock")
                                                 defaultsKey:@""];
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
                                               SPKSettingsReloadPresenter(presenter);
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
                                                                      SPKSettingsReloadPresenter(presenter);
                                                                  }],
                                         [SPKDialogAction actionWithTitle:@"Disable"
                                                                    style:SPKDialogActionStyleDestructive
                                                                  handler:^{
                                                                      [manager removePasscode];
                                                                      SPKSettingsReloadPresenter(presenter);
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
    changePasscode.hiddenProvider = ^BOOL {
        return ![SPKDirectHiddenChatsLockManager sharedManager].isLockEnabled;
    };
    changePasscode.requirementText = @"Turn on Passcode lock";

    return @[ lockSwitch, changePasscode ];
}

// Rebuilt on the master switch so the sections it gates come and go with their
// headers, and on every appearance so the list count stays current.
@interface SPKHiddenChatsSettingsViewController : SPKSettingsViewController
@end

@implementation SPKHiddenChatsSettingsViewController
- (instancetype)init {
    return [super initWithTitle:@"Hidden chats" sections:SPKHiddenChatsSettingsSections() reduceMargin:NO];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self replaceSections:SPKHiddenChatsSettingsSections()];
}

- (void)switchChanged:(UISwitch *)sender {
    SPKSetting *row = [self settingForSender:sender];
    [super switchChanged:sender];
    if ([row.defaultsKey isEqualToString:@"msgs_hidden_chats"])
        [self replaceSections:SPKHiddenChatsSettingsSections()];
}
@end

static NSArray *SPKHiddenChatsSettingsSections(void) {
    SPKSetting *hideChats = [SPKSetting switchCellWithTitle:@"Hide chats"
                                                       icon:SPKSettingsIcon(@"messages_off")
                                                defaultsKey:@"msgs_hidden_chats"];
    hideChats.helpText = @"Long-press a chat in the inbox to hide it, and long-press the inbox title to bring hidden chats back.";
    hideChats.searchKeywords = @"hidden chats conceal private inbox";
    if (![SPKUtils getBoolPref:@"msgs_hidden_chats"])
        return @[ SPKTopicSection(@"", @[ hideChats ], nil) ];

    SPKSetting *revealReset = SPKSettingApplySelectedMenuIcon([SPKSetting menuCellWithTitle:@"Hide again"
                                                                                       icon:SPKSettingsIcon(@"clock")
                                                                                       menu:SPKHiddenChatsRevealResetMenu()],
                                                              SPKSettingsIcon(@"clock"));
    revealReset.helpText = @"When revealed chats go back into hiding: on leaving the inbox, on leaving the app, or only when you long-press the title again.";

    SPKSetting *muteNotifications = [SPKSetting switchCellWithTitle:@"Mute notifications"
                                                               icon:SPKSettingsIcon(@"notification_off")
                                                        defaultsKey:@"msgs_hidden_chats_mute_notifications"];
    muteNotifications.helpText = @"Mutes hidden chats on Instagram, messages and calls, so nothing arrives for them. Unhiding lifts the mute unless the chat was already muted.";
    // Runs after the preference is written, so chats hidden earlier end up in the
    // same state as ones hidden afterwards.
    muteNotifications.action = ^{
        SPKDirectHiddenChatsSyncNativeMute([SPKUtils getBoolPref:@"msgs_hidden_chats_mute_notifications"]);
    };

    SPKSetting *excludeBadge = [SPKSetting switchCellWithTitle:@"Exclude from badge"
                                                          icon:SPKSettingsSystemIcon(@"app.badge", SPKSettingsCellIconPointSize, UIImageSymbolWeightRegular)
                                                   defaultsKey:@"msgs_hidden_chats_exclude_badge"];
    excludeBadge.helpText = @"Unread messages in hidden chats stay out of the messages badge.";

    SPKSetting *shareSheet = [SPKSetting switchCellWithTitle:@"Hide from share sheet"
                                                        icon:SPKSettingsIcon(@"messages")
                                                 defaultsKey:@"msgs_hidden_chats_hide_in_share_sheet"];
    shareSheet.helpText = @"Keeps hidden chats out of suggested recipients when sharing or starting a message. Search still finds them, and holding the group button shows them for that sheet.";

    SPKSetting *list = [SPKSetting navigationCellWithTitle:@"Chat list"
                                                  subtitle:nil
                                                      icon:SPKSettingsIcon(@"users")
                                            viewController:SPKDirectHiddenChatsListViewController()];
    // The count stays withheld while the lock is armed: it is part of what the lock protects.
    list.userInfo = @{
        @"accessoryText" : [[SPKDirectHiddenChatsLockManager sharedManager] requiresAuthentication]
            ? @""
            : [NSString stringWithFormat:@"%lu", (unsigned long)SPKDirectHiddenChatCount()]
    };
    list.helpText = @"Every hidden chat. Add one by username, or swipe a row to unhide it.";
    list.navigationGate = ^(void (^allow)(void)) {
        SPKDirectHiddenChatsAuthenticate(SPKSettingsTopPresenter(), ^(BOOL granted) {
            if (granted)
                allow();
        });
    };

    return @[
        SPKTopicSection(@"", @[ hideChats ], nil),
        SPKTopicSection(@"Behavior", @[ revealReset, muteNotifications, excludeBadge, shareSheet ], nil),
        SPKTopicSection(@"", @[ list ], nil),
        SPKTopicSection(@"Lock", SPKHiddenChatsLockRows(), nil),
    ];
}

// Off, or how many chats are hidden; just On while the lock withholds the count.
static NSString *SPKHiddenChatsSettingsSummary(void) {
    if (![SPKUtils getBoolPref:@"msgs_hidden_chats"])
        return @"Off";
    if ([[SPKDirectHiddenChatsLockManager sharedManager] requiresAuthentication])
        return @"On";
    return [NSString stringWithFormat:@"%lu hidden", (unsigned long)SPKDirectHiddenChatCount()];
}

// R5b: its master is on another page, so the row stays visible, greyed, and names it.
static SPKSetting *SPKAudioGatedSwitch(NSString *title, UIImage *icon, NSString *defaultsKey) {
    SPKSetting *setting = [SPKSetting switchCellWithTitle:title icon:icon defaultsKey:defaultsKey];
    setting.enabledProvider = ^BOOL {
        return [SPKUtils getBoolPref:@"downloads_audio_enabled"];
    };
    setting.requirementText = @"Turn on Audio downloads in Downloads";
    return setting;
}

// Rebuilt on every appearance so the counts in the accessories stay current.
@interface SPKMessagesSettingsViewController : SPKSettingsViewController
@end

@implementation SPKMessagesSettingsViewController
- (instancetype)init {
    return [super initWithTitle:@"Messages" sections:SPKMessagesSettingsSections() reduceMargin:NO];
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
    rows.noteText.helpText = @"Long-press a note in the tray — the option appears when the note has text.";
    rows.downloadNotesAudio = SPKAudioGatedSwitch(@"Download Notes audio", SPKSettingsIcon(@"audio"), @"msgs_download_notes_audio");
    rows.downloadNotesAudio.helpText = @"Long-press a note in the tray — the option appears when the note has audio. Needs Audio downloads, in Downloads.";
    rows.friendsMap = SPKVisibleSwitchSetting(@"Friends map", @"map", @"msgs_hide_friends_map", @"hide friends map");
    rows.mutedIcon = SPKVisibleSwitchSetting(@"Muted icon", @"notification_off", @"msgs_hide_muted_icon", @"hide muted icon bell mute chats");
    rows.mutedIcon.helpText = @"Off removes the crossed-out bell from muted chats. They stay muted.";
    // A second way to a switch of Ads & suggestions.
    rows.suggestedChats = SPKVisibleSwitchSetting(@"Suggested chats", @"messages", @"msgs_hide_suggested_chats", nil);

    NSString *elementKeywords = @"hide chat elements reels blend audio video call flag button";
    rows.reelsBlend = SPKVisibleSwitchSetting(@"Reels blend", @"blend", @"msgs_hide_reels_blend", elementKeywords);
    rows.audioCall = SPKVisibleSwitchSetting(@"Audio call", @"call", @"msgs_hide_audio_call_btn", elementKeywords);
    rows.videoCall = SPKVisibleSwitchSetting(@"Video call", @"video", @"msgs_hide_video_call_btn", elementKeywords);
    rows.flagButton = SPKVisibleSwitchSetting(@"Flag button", @"flag", @"msgs_hide_flag_btn", elementKeywords);

    rows.keepUnsent = [SPKSetting switchCellWithTitle:@"Unsent messages"
                                                 icon:SPKSettingsIcon(@"undo_circle")
                                          defaultsKey:@"msgs_keep_deleted"];
    rows.keepUnsent.helpText = @"On, unsent messages stay in the chat with an undo marker until the inbox reloads. It also reveals the Deleted messages page and what to save in it.";
    rows.keepUnsent.searchKeywords = @"keep unsent deleted messages unsend";
    rows.keepUnsent.reloadsTableOnSwitchChange = YES;

    rows.logDeleted = [SPKSetting switchCellWithTitle:@"Log deleted messages" icon:SPKSettingsIcon(@"logs") defaultsKey:@"msgs_deleted_log"];
    rows.logDeleted.helpText = @"Saves each message before it disappears, including view-once media, until you clear the log.";
    rows.logReactions = [SPKSetting switchCellWithTitle:@"Log removed reactions" icon:SPKSettingsIcon(@"reactions") defaultsKey:@"msgs_deleted_log_reactions"];
    rows.logReactions.helpText = @"Saves the reactions people take back.";
    rows.skipExcluded = [SPKSetting switchCellWithTitle:@"Skip excluded chats" icon:SPKSettingsIcon(@"eye") defaultsKey:@"msgs_deleted_log_respect_seen_list"];
    rows.skipExcluded.helpText = @"Leaves the chats on your seen list out of the log and its notifications.";
    rows.backgroundNotification = [SPKSetting switchCellWithTitle:@"Notify in background" icon:SPKSettingsIcon(@"notification") defaultsKey:@"msgs_unsent_background_notification"];
    rows.backgroundNotification.helpText = @"A notification when someone unsends a message while you are in another app. It works for as long as iOS keeps Instagram running.";
    // Runs after the preference is written.
    rows.backgroundNotification.action = ^{
        if ([SPKUtils getBoolPref:@"msgs_unsent_background_notification"])
            SPKPresenceRequestNotificationAuthorization();
    };
    for (SPKSetting *row in @[ rows.logDeleted, rows.logReactions, rows.skipExcluded, rows.backgroundNotification ]) {
        row.searchKeywords = @"what to save log deleted removed reactions respect seen chat list";
        row.hiddenProvider = ^BOOL {
            return ![SPKUtils getBoolPref:@"msgs_keep_deleted"];
        };
        row.requirementText = @"Turn on Unsent messages";
    }
    return rows;
}

static NSArray *SPKMessagesSettingsSections(void) {
    SPKSetting *hiddenChatsEntry = [SPKSetting navigationCellWithTitle:@"Hidden chats"
                                                              subtitle:nil
                                                                  icon:SPKSettingsIcon(@"messages_off")
                                                        viewController:[[SPKHiddenChatsSettingsViewController alloc] init]];
    hiddenChatsEntry.userInfo = @{@"accessoryText" : SPKHiddenChatsSettingsSummary()};
    hiddenChatsEntry.helpText = @"Takes chats out of the inbox until you long-press its title. They can also be muted and kept out of the badge and share sheet.";
    hiddenChatsEntry.searchKeywords = @"hide chats hidden inbox private lock";
    hiddenChatsEntry.searchSectionsProvider = ^NSArray * {
        return SPKHiddenChatsSettingsSections();
    };

    SPKSetting *fakeLocation = [SPKSetting navigationCellWithTitle:@"Fake location"
                                                          subtitle:nil
                                                              icon:SPKSettingsIcon(@"location")
                                                    viewController:[[SPKFakeLocationSettingsViewController alloc] init]];
    fakeLocation.userInfo = @{@"accessoryText" : SPKFakeLocationSettingsSummary()};
    fakeLocation.helpText = @"Friends see a place you choose on the friends map instead of where you are. Instagram's other location features use it too.";
    fakeLocation.searchKeywords = @"spoof gps position place map";
    fakeLocation.searchSectionsProvider = ^NSArray * {
        return SPKFakeLocationSettingsSections();
    };

    SPKSetting *lastActiveFormat = SPKSettingApplySelectedMenuIcon([SPKSetting menuCellWithTitle:@"Exact last-active time"
                                                                                            icon:SPKSettingsIcon(@"clock")
                                                                                            menu:SPKLastActiveFormatMenu()],
                                                                   SPKSettingsIcon(@"clock"));
    lastActiveFormat.helpText = @"Shows when the other person was last active as a time instead of \"2h ago\".";
    lastActiveFormat.searchKeywords = @"last active presence status smart date time exact";

    SPKSetting *downloadVoice = SPKAudioGatedSwitch(@"Download voice messages", SPKSettingsIcon(@"audio_download"), @"msgs_download_audio_messages");
    downloadVoice.helpText = @"Adds Audio actions to the long-press menu of voice messages.";
    downloadVoice.searchKeywords = @"voice message audio save";

    SPKSetting *uploadAudio = [SPKSetting switchCellWithTitle:@"Send audio files"
                                                         icon:SPKSettingsIcon(@"audio_upload")
                                                  defaultsKey:@"msgs_upload_audio_messages"];
    uploadAudio.helpText = @"Send an audio file from your device as a voice message. Turning this on reveals Trim audio before sending.";
    uploadAudio.searchKeywords = @"upload audio composer plus menu voice video send";
    uploadAudio.reloadsTableOnSwitchChange = YES;

    SPKSetting *trimAudio = [SPKSetting switchCellWithTitle:@"Trim audio before sending"
                                                       icon:SPKSettingsIcon(@"trim")
                                                defaultsKey:@"msgs_audio_upload_trim"];
    trimAudio.helpText = @"Adds a Trim & send option so you can cut the file before it goes out.";
    trimAudio.searchKeywords = @"cut editor length";
    trimAudio.hiddenProvider = ^BOOL {
        return ![SPKUtils getBoolPref:@"msgs_upload_audio_messages"];
    };
    trimAudio.requirementText = @"Turn on Send audio files";

    SPKSetting *uploadGalleryPhoto = [SPKSetting switchCellWithTitle:@"Send from PrimeGram Gallery"
                                                                icon:SPKSettingsIcon(@"photo")
                                                         defaultsKey:@"msgs_upload_gallery_media"];
    uploadGalleryPhoto.helpText = @"Adds Upload photo to the + menu of a chat, to send media from your PrimeGram Gallery.";
    uploadGalleryPhoto.searchKeywords = @"send photo from gallery composer plus menu picture send upload";

    SPKSetting *sendFiles = [SPKSetting switchCellWithTitle:@"Send files"
                                                       icon:SPKSettingsIcon(@"document")
                                                defaultsKey:@"msgs_send_files"];
    sendFiles.helpText = @"Adds Upload file to the + menu of a chat, to send a document from the Files app. Up to 25 MB, Instagram's own limit.";
    sendFiles.searchKeywords = @"send document pdf upload composer plus menu";

    SPKSetting *sendHD = [SPKSetting switchCellWithTitle:@"Always send in HD"
                                                    icon:SPKSettingsIcon(@"hd")
                                             defaultsKey:@"msgs_send_hd"];
    sendHD.helpText = @"Turns on Instagram's HD button each time you pick photos and videos for a chat. You can still turn it off there.";
    sendHD.searchKeywords = @"quality high resolution photo video send";

    SPKSetting *sendSilently = [SPKSetting switchCellWithTitle:@"Send silently"
                                                          icon:SPKSettingsIcon(@"notification_off")
                                                   defaultsKey:@"msgs_send_silently"];
    sendSilently.helpText = @"Your messages arrive without a notification on the other person's phone.";
    sendSilently.searchKeywords = @"silent message without notification quiet";

    SPKSetting *saveGifs = [SPKSetting switchCellWithTitle:@"Save GIFs and stickers"
                                                      icon:SPKSettingsIcon(@"sticker")
                                               defaultsKey:@"msgs_save_gifs"];
    saveGifs.helpText = @"Adds a Save row to the long-press menu of GIFs and animated stickers. They go to Photos.";
    saveGifs.searchKeywords = @"download gif sticker giphy save";

    SPKSetting *gifTitle = [SPKSetting switchCellWithTitle:@"Show GIF title"
                                                      icon:SPKSettingsIcon(@"gif")
                                               defaultsKey:@"msgs_gif_title"];
    gifTitle.helpText = @"Shows a GIF's name and channel in its message menu; tap to copy the name. Each lookup asks giphy.com about that GIF.";
    gifTitle.searchKeywords = @"gif name title channel giphy copy";

    SPKSetting *disableAutoAdvance = [SPKSetting switchCellWithTitle:@"Stay on current message"
                                                                icon:SPKSettingsIcon(@"autoplay_off")
                                                         defaultsKey:@"msgs_stop_visual_auto_advance"];
    disableAutoAdvance.helpText = @"Keeps a vanishing photo open instead of jumping to the next one on its own.";
    disableAutoAdvance.searchKeywords = @"stop next replay end";

    SPKSetting *disableViewOnce = [SPKSetting switchCellWithTitle:@"Replay view-once media"
                                                             icon:SPKSettingsIcon(@"view_once")
                                                      defaultsKey:@"msgs_disable_view_once"];
    disableViewOnce.helpText = @"Photos and videos sent to view once can be opened again.";
    disableViewOnce.searchKeywords = @"disable view-once limitations replay view twice limit";

    SPKSetting *vanishSwipe = SPKVisibleSwitchSetting(@"Vanish mode swipe", @"arrow_up", @"msgs_disable_vanish_swipe_up", @"disable vanish mode swipe swipe-up gesture");
    vanishSwipe.helpText = @"Off stops the swipe up in a chat that turns on vanish mode.";

    // Counted once per page appearance, like the other list counts — never from an
    // accessoryTextProvider, which would re-read the log JSON on every cell pass.
    NSString *ownerPK = SPKAccountManager.currentAccountPK;
    NSUInteger deletedLogCount = ownerPK.length > 0 ? [SPKDeletedMessagesStorage allMessagesForOwnerPK:ownerPK].count : 0;
    SPKSetting *viewDeletedLog = [SPKSetting navigationCellWithTitle:@"Deleted messages"
                                                            subtitle:nil
                                                                icon:SPKSettingsIcon(@"trash")
                                                      viewController:[SPKDeletedMessagesViewController new]];
    viewDeletedLog.hiddenProvider = ^BOOL {
        return ![SPKUtils getBoolPref:@"msgs_keep_deleted"];
    };
    viewDeletedLog.requirementText = @"Turn on Unsent messages";
    viewDeletedLog.searchKeywords = @"saved messages log";
    viewDeletedLog.userInfo = @{@"accessoryText" : [NSString stringWithFormat:@"%lu", (unsigned long)deletedLogCount]};

    SPKSetting *masterActionButton = [SPKSetting switchCellWithTitle:@"Show action button"
                                                                icon:SPKSettingsIcon(@"action")
                                                         defaultsKey:kSPKMessagesActionButtonEnabledKey];
    masterActionButton.helpText = @"Tap runs the default action. Long-press opens the full action menu.";

    // Extends the action button to permanent chat media opened full screen.
    SPKSetting *chatMediaActionButton = [SPKSetting switchCellWithTitle:@"Also show on chat media"
                                                                  icon:SPKSettingsIcon(@"photo")
                                                           defaultsKey:kSPKMessagesActionButtonChatMediaKey];
    chatMediaActionButton.helpText = @"Also covers camera-roll photos and videos opened full screen in a chat, where it replaces Instagram's Save button.";

    SPKSetting *actionButton = SPKActionButtonRowSetting(kSPKMessagesActionButtonEnabledKey, @[
        masterActionButton,
        chatMediaActionButton,
        SPKActionButtonDefaultActionNavigationSetting(SPKActionButtonSourceDirect),
        SPKActionButtonConfigurationNavigationSetting(SPKActionButtonSourceDirect, @"Messages", SPKActionButtonSupportedActionsForSource(SPKActionButtonSourceDirect), SPKActionButtonDefaultSectionsForSource(SPKActionButtonSourceDirect)),
    ]);

    SPKSetting *confirmations = SPKToggleMenuRowSetting(@"Confirmations", @"circle_check", @[
        [SPKToggleMenuItem itemWithTitle:@"Inbox refresh"
                                iconName:@"arrow_cw"
                             defaultsKey:@"msgs_confirm_refresh"],
        [SPKToggleMenuItem itemWithTitle:@"Audio call"
                                iconName:@"call"
                             defaultsKey:kSPKMessagesAudioCallConfirmKey],
        [SPKToggleMenuItem itemWithTitle:@"Video call"
                                iconName:@"video"
                             defaultsKey:kSPKMessagesVideoCallConfirmKey],
        [SPKToggleMenuItem itemWithTitle:@"Double tap"
                                iconName:@"heart"
                             defaultsKey:@"msgs_confirm_double_tap"],
        [SPKToggleMenuItem itemWithTitle:@"Reactions"
                                iconName:@"reactions"
                             defaultsKey:@"msgs_confirm_reaction"],
        [SPKToggleMenuItem itemWithTitle:@"Send reel to chat"
                                iconName:@"reels"
                             defaultsKey:@"msgs_confirm_reel_send_to_thread"],
        [SPKToggleMenuItem itemWithTitle:@"Voice messages"
                                iconName:@"voice"
                             defaultsKey:@"msgs_confirm_voice_msg"],
        [SPKToggleMenuItem itemWithTitle:@"Vanish mode"
                                iconName:@"vanish"
                             defaultsKey:@"msgs_confirm_vanish_mode"],
        [SPKToggleMenuItem itemWithTitle:@"Theme change"
                                iconName:@"palette"
                             defaultsKey:@"msgs_confirm_theme_change"],
    ]);

    SPKMessagesPictureRows *shown = SPKMessagesPictureSettings();
    return @[
        SPKTopicPictureSection(@[
            shown.notesTray, shown.noteText, shown.downloadNotesAudio, shown.friendsMap, shown.reelsBlend, shown.audioCall, shown.videoCall, shown.flagButton,
            shown.mutedIcon, shown.keepUnsent, shown.logDeleted, shown.logReactions, shown.skipExcluded, shown.backgroundNotification
        ],
                               @[ shown.suggestedChats ],
                               ^SPKSettingsPictureView * {
                                   return [[SPKMessagesPicture alloc] initWithRows:shown];
                               }),
        SPKTopicSection(@"Inbox", @[ hiddenChatsEntry, fakeLocation ], nil),
        SPKTopicSection(@"Chat", @[ lastActiveFormat, downloadVoice, uploadAudio, trimAudio, uploadGalleryPhoto, sendFiles, sendHD, sendSilently, gifTitle, saveGifs, vanishSwipe, viewDeletedLog ], nil),
        SPKTopicSection(@"Disappearing", @[ disableViewOnce, disableAutoAdvance ], nil),
        SPKTopicSection(@"", @[ actionButton, confirmations ], nil),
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
