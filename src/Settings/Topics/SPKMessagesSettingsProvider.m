#import "SPKMessagesSettingsProvider.h"

#import "../../Features/Messages/DeletedMessagesLog/SPKDeletedMessagesStorage.h"
#import "../../Features/Messages/DeletedMessagesLog/SPKDeletedMessagesViewController.h"
#import "../../Shared/Account/SPKAccountManager.h"
#import "../../Shared/ActionButton/SPKActionButtonConfiguration.h"
#import "../../Shared/Gallery/SPKGalleryLockViewController.h"
#import "../../Shared/Location/SPKFakeLocationSettingsViewController.h"
#import "../../Shared/Messages/SPKDirectHiddenChats.h"
#import "../../Shared/Messages/SPKDirectHiddenChatsLockManager.h"
#import "../../Shared/UI/SPKDialog.h"
#import "../../Utils.h"
#import "../SPKSettingsViewController.h"
#import "../SPKToggleMenu.h"
#import "../SPKTopicSettingsSupport.h"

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

    SPKSetting *hideNotesTray = [SPKSetting switchCellWithTitle:@"Hide Notes tray"
                                                           icon:SPKSettingsIcon(@"notes")
                                                    defaultsKey:@"msgs_hide_notes_tray"];

    SPKSetting *copyNoteText = [SPKSetting switchCellWithTitle:@"Copy note text"
                                                          icon:SPKSettingsIcon(@"copy")
                                                   defaultsKey:@"msgs_copy_note_text"];
    copyNoteText.helpText = @"Long-press a note in the tray — the option appears when the note has text.";

    SPKSetting *downloadNotesAudio = SPKAudioGatedSwitch(@"Download Notes audio", SPKSettingsIcon(@"audio"), @"msgs_download_notes_audio");
    downloadNotesAudio.helpText = @"Long-press a note in the tray — the option appears when the note has audio.";

    SPKSetting *hideFriendsMap = [SPKSetting switchCellWithTitle:@"Hide friends map"
                                                            icon:SPKSettingsIcon(@"map")
                                                     defaultsKey:@"msgs_hide_friends_map"];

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

    SPKSetting *hideChatElements = SPKToggleMenuRowSetting(@"Hide chat elements", @"eye_off", @[
        [SPKToggleMenuItem itemWithTitle:@"Reels blend"
                                iconName:@"blend"
                             defaultsKey:@"msgs_hide_reels_blend"],
        [SPKToggleMenuItem itemWithTitle:@"Audio call"
                                iconName:@"call"
                             defaultsKey:@"msgs_hide_audio_call_btn"],
        [SPKToggleMenuItem itemWithTitle:@"Video call"
                                iconName:@"video"
                             defaultsKey:@"msgs_hide_video_call_btn"],
        [SPKToggleMenuItem itemWithTitle:@"Flag button"
                                iconName:@"flag"
                             defaultsKey:@"msgs_hide_flag_btn"],
    ]);
    hideChatElements.searchKeywords = @"hide reels blend audio video call flag button";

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

    SPKSetting *disableVanishSwipe = [SPKSetting switchCellWithTitle:@"Disable vanish mode swipe"
                                                                icon:SPKSettingsIcon(@"arrow_up")
                                                         defaultsKey:@"msgs_disable_vanish_swipe_up"];
    disableVanishSwipe.helpText = @"Stops the swipe up in a chat that turns on vanish mode.";
    disableVanishSwipe.searchKeywords = @"disable vanish swipe-up gesture vanish mode";

    SPKSetting *keepDeleted = [SPKSetting switchCellWithTitle:@"Keep unsent messages"
                                                         icon:SPKSettingsIcon(@"undo_circle")
                                                  defaultsKey:@"msgs_keep_deleted"];
    keepDeleted.helpText = @"Unsent messages stay in the chat with an undo marker until the inbox reloads. Turning this on reveals What to save and Deleted messages.";
    keepDeleted.searchKeywords = @"keep deleted messages unsend";
    keepDeleted.reloadsTableOnSwitchChange = YES;

    SPKSetting *whatToSave = SPKToggleMenuRowSetting(@"What to save", @"save", @[
        [SPKToggleMenuItem itemWithTitle:@"Log deleted messages"
                                iconName:@"logs"
                             defaultsKey:@"msgs_deleted_log"],
        [SPKToggleMenuItem itemWithTitle:@"Log removed reactions"
                                iconName:@"reactions"
                             defaultsKey:@"msgs_deleted_log_reactions"],
        [SPKToggleMenuItem itemWithTitle:@"Skip excluded chats"
                                iconName:@"eye"
                             defaultsKey:@"msgs_deleted_log_respect_seen_list"],
    ]);
    whatToSave.helpText = @"Saves each message before it disappears, including view-once media, until you clear the log. "
                          @"Skip excluded chats leaves the chats on your seen list out of the log and its notifications.";
    whatToSave.searchKeywords = @"log deleted removed reactions seen chat list respect seen chat list";
    whatToSave.hiddenProvider = ^BOOL {
        return ![SPKUtils getBoolPref:@"msgs_keep_deleted"];
    };
    whatToSave.requirementText = @"Turn on Keep unsent messages";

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
    viewDeletedLog.requirementText = @"Turn on Keep unsent messages";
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

    return @[
        SPKTopicSection(@"Inbox", @[ hiddenChatsEntry, hideNotesTray, copyNoteText, downloadNotesAudio, hideFriendsMap, fakeLocation ], nil),
        SPKTopicSection(@"Chat screen", @[ hideChatElements, lastActiveFormat ], nil),
        SPKTopicSection(@"Audio & media", @[ downloadVoice, uploadAudio, trimAudio, uploadGalleryPhoto, gifTitle ], nil),
        SPKTopicSection(@"Disappearing & deleted", @[ disableAutoAdvance, disableViewOnce, disableVanishSwipe, keepDeleted, whatToSave, viewDeletedLog ], nil),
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
