#import "SPKNotificationCenter.h"
#import "../../AssetUtils.h"
#import "../../Settings/SPKPreferences.h"
#import "../../Utils.h"
#import "../AutoSave/SPKAutoSaveFilter.h"
#import "../Instants/SPKInstantsAutoSave.h"
#import "../Messages/SPKDirectAutoSave.h"
#import "../Messages/SPKDirectHiddenChats.h"
#import "../Messages/SPKDirectSeenContext.h"
#import "../Stories/SPKStoryAutoSave.h"
#import "../Stories/SPKStoryContext.h"

// The list opened by a tap on such a message. nil when there is none, or when it is already
// open.
static UIViewController *SPKAutoSaveListViewControllerForRuleIdentifier(NSString *identifier) {
    if (identifier.length == 0 || SPKAutoSaveFilterListUIVisible())
        return nil;
    if ([identifier isEqualToString:kSPKNotificationStoryAutoSaveUserRule])
        return SPKStoryAutoSaveListViewController();
    if ([identifier isEqualToString:kSPKNotificationDirectAutoSaveThreadRule])
        return SPKDirectAutoSaveListViewController();
    if ([identifier isEqualToString:kSPKNotificationInstantsAutoSaveUserRule])
        return SPKInstantsAutoSaveListViewController();
    return nil;
}

#define SPK_NOTIF_CONST(name, value) NSString *const name = @value
SPK_NOTIF_CONST(kSPKNotificationDownloadLibrary, "download_library");
SPK_NOTIF_CONST(kSPKNotificationDownloadShare, "download_share");
SPK_NOTIF_CONST(kSPKNotificationCopyDownloadLink, "copy_download_link");
SPK_NOTIF_CONST(kSPKNotificationCopyMedia, "copy_media");
SPK_NOTIF_CONST(kSPKNotificationDownloadGallery, "download_gallery");
SPK_NOTIF_CONST(kSPKNotificationDownloadAllLibrary, "download_all_library");
SPK_NOTIF_CONST(kSPKNotificationDownloadAllShare, "download_all_share");
SPK_NOTIF_CONST(kSPKNotificationDownloadAllGallery, "download_all_gallery");
SPK_NOTIF_CONST(kSPKNotificationDownloadAllClipboard, "download_all_clipboard");
SPK_NOTIF_CONST(kSPKNotificationDownloadAllLinks, "download_all_links");
SPK_NOTIF_CONST(kSPKNotificationExpand, "expand");
SPK_NOTIF_CONST(kSPKNotificationViewThumbnail, "view_thumbnail");
SPK_NOTIF_CONST(kSPKNotificationCopyCaption, "copy_caption");
SPK_NOTIF_CONST(kSPKNotificationCopyLink, "copy_link");
SPK_NOTIF_CONST(kSPKNotificationOpenTopicSettings, "open_topic_settings");
SPK_NOTIF_CONST(kSPKNotificationRepost, "repost");

SPK_NOTIF_CONST(kSPKNotificationDownloadAudio, "download_audio");
SPK_NOTIF_CONST(kSPKNotificationDownloadAudioShare, "download_audio_share");
SPK_NOTIF_CONST(kSPKNotificationDownloadAudioGallery, "download_audio_gallery");
SPK_NOTIF_CONST(kSPKNotificationPlayAudio, "play_audio");
SPK_NOTIF_CONST(kSPKNotificationCopyAudioURL, "copy_audio_url");

SPK_NOTIF_CONST(kSPKNotificationStoryMarkSeen, "story_mark_seen");
SPK_NOTIF_CONST(kSPKNotificationStorySeenUserRule, "toggle_story_seen_user_rule");
SPK_NOTIF_CONST(kSPKNotificationStoryMentionsSheet, "story_mentions_sheet");
SPK_NOTIF_CONST(kSPKNotificationStoryAutoSave, "story_auto_save");
SPK_NOTIF_CONST(kSPKNotificationStoryAutoSaveUserRule, "toggle_story_auto_save_user_rule");
SPK_NOTIF_CONST(kSPKNotificationAutoSaveSummary, "auto_save_summary");
SPK_NOTIF_CONST(kSPKNotificationAutoSavePending, "auto_save_pending");
SPK_NOTIF_CONST(kSPKNotificationDirectVisualMarkSeen, "direct_visual_mark_seen");
SPK_NOTIF_CONST(kSPKNotificationThreadMessagesMarkSeen, "thread_messages_mark_seen");
SPK_NOTIF_CONST(kSPKNotificationDirectSeenReceiptBlocked, "direct_seen_receipt_blocked");
SPK_NOTIF_CONST(kSPKNotificationDirectThreadSeenRule, "direct_thread_seen_rule");
SPK_NOTIF_CONST(kSPKNotificationDirectHiddenChat, "direct_hidden_chat");
SPK_NOTIF_CONST(kSPKNotificationDirectAutoSave, "direct_auto_save");
SPK_NOTIF_CONST(kSPKNotificationDirectAutoSaveThreadRule, "toggle_direct_auto_save_thread_rule");
SPK_NOTIF_CONST(kSPKNotificationUnsentMessage, "unsent_message");
SPK_NOTIF_CONST(kSPKNotificationUnsentReaction, "unsent_reaction");
SPK_NOTIF_CONST(kSPKNotificationPresenceOnline, "presence_online");
SPK_NOTIF_CONST(kSPKNotificationPresenceOffline, "presence_offline");
SPK_NOTIF_CONST(kSPKNotificationPresenceTyping, "presence_typing");
SPK_NOTIF_CONST(kSPKNotificationPresenceRead, "presence_read");
SPK_NOTIF_CONST(kSPKNotificationPresenceUserRule, "presence_user_rule");
SPK_NOTIF_CONST(kSPKNotificationInstantsCaptureBlocked, "instants_capture_blocked");
SPK_NOTIF_CONST(kSPKNotificationInstantsUpload, "instants_upload");
SPK_NOTIF_CONST(kSPKNotificationInstantsAutoSave, "instants_auto_save");
SPK_NOTIF_CONST(kSPKNotificationInstantsAutoSaveUserRule, "toggle_instants_auto_save_user_rule");
SPK_NOTIF_CONST(kSPKNotificationInstantsMarkSeen, "instants_mark_seen");

SPK_NOTIF_CONST(kSPKNotificationProfileCopyInfo, "profile_copy_info");
SPK_NOTIF_CONST(kSPKNotificationProfileAnalyzerComplete, "profile_analyzer_complete");
SPK_NOTIF_CONST(kSPKNotificationProfileStorySeenUserRule, "toggle_profile_story_seen_user_rule");
SPK_NOTIF_CONST(kSPKNotificationProfileMessagesSeenUserRule, "toggle_profile_messages_seen_user_rule");

SPK_NOTIF_CONST(kSPKNotificationMediaPreviewSavePhotos, "media_preview_save_photos");
SPK_NOTIF_CONST(kSPKNotificationMediaPreviewSaveGallery, "media_preview_save_gallery");
SPK_NOTIF_CONST(kSPKNotificationMediaPreviewShare, "media_preview_share");
SPK_NOTIF_CONST(kSPKNotificationMediaPreviewCopy, "media_preview_copy");
SPK_NOTIF_CONST(kSPKNotificationMediaPreviewDeleteGallery, "media_preview_delete_gallery");
SPK_NOTIF_CONST(kSPKNotificationTrim, "trim_save");
SPK_NOTIF_CONST(kSPKNotificationPhotoEdit, "edit_save");

SPK_NOTIF_CONST(kSPKNotificationGalleryOpenOriginal, "gallery_open_original");
SPK_NOTIF_CONST(kSPKNotificationGalleryOpenProfile, "gallery_open_profile");
SPK_NOTIF_CONST(kSPKNotificationGalleryDeleteFile, "gallery_delete_file");
SPK_NOTIF_CONST(kSPKNotificationGalleryDeleteSelected, "gallery_delete_selected");
SPK_NOTIF_CONST(kSPKNotificationGalleryBulkDelete, "gallery_bulk_delete");
SPK_NOTIF_CONST(kSPKNotificationGalleryImport, "gallery_import");

SPK_NOTIF_CONST(kSPKNotificationSettingChange, "setting_change");
SPK_NOTIF_CONST(kSPKNotificationAppIcon, "app_icon");
SPK_NOTIF_CONST(kSPKNotificationSettingsExport, "settings_export");
SPK_NOTIF_CONST(kSPKNotificationSettingsImport, "settings_import");
SPK_NOTIF_CONST(kSPKNotificationSettingsClearCache, "settings_clear_cache");
SPK_NOTIF_CONST(kSPKNotificationCopyDescription, "copy_description");
SPK_NOTIF_CONST(kSPKNotificationCopyNoteText, "copy_note_text");
SPK_NOTIF_CONST(kSPKNotificationStoryMentionsCopyUsername, "story_mentions_copy_username");
SPK_NOTIF_CONST(kSPKNotificationFakeLocation, "fake_location");
SPK_NOTIF_CONST(kSPKNotificationShareLongPressCopyLink, "share_long_press_copy_link");
SPK_NOTIF_CONST(kSPKNotificationShareSheetPin, "share_sheet_pin");
SPK_NOTIF_CONST(kSPKNotificationClipboardUsername, "clipboard_username");
SPK_NOTIF_CONST(kSPKNotificationCopyComment, "copy_comment");
SPK_NOTIF_CONST(kSPKNotificationCommentSortUnavailable, "comment_sort_unavailable");
SPK_NOTIF_CONST(kSPKNotificationCopyGIFLink, "copy_gif_link");
SPK_NOTIF_CONST(kSPKNotificationCopyGIFTitle, "copy_gif_title");
SPK_NOTIF_CONST(kSPKNotificationMediaEncodingLogs, "media_encoding_logs");
SPK_NOTIF_CONST(kSPKNotificationFlexUnavailable, "flex_unavailable");
#undef SPK_NOTIF_CONST

NSString *const kSPKNotificationPillDurationKey = @"notifs_pill_duration";
// The vibration of messages only.
NSString *const kSPKNotificationHapticsEnabledKey = @"notifs_haptics";
NSString *const kSPKNotificationProgressSubtitleStyleKey = @"notifs_progress_subtitle_style";
NSString *const kSPKNotificationPillPositionKey = @"notifs_pill_position";

static CGFloat const kSPKNotificationStackSpacing = 8.0;
static CGFloat const kSPKNotificationTopMargin = 8.0;
// Where Instagram shows its own, above its tab bar.
static CGFloat const kSPKNotificationBottomMargin = 57.0;
static NSTimeInterval const kSPKNotificationDefaultPillDuration = 1.5;
static NSTimeInterval const kSPKNotificationMinPillDuration = 0.5;
static NSTimeInterval const kSPKNotificationMaxPillDuration = 5.0;
// Enough time to reach a button.
static NSTimeInterval const kSPKNotificationMinButtonDuration = 3.0;
// What a banner keeps when another one waits.
static NSTimeInterval const kSPKNotificationMinWaitedDuration = 0.8;
// Above the keyboard or a sheet.
static CGFloat const kSPKNotificationObstacleMargin = 12.0;
static CGFloat const kSPKNotificationMinRoomAboveSheet = 90.0;

// Where the keyboard is, known from the start.
static CGRect sSPKNotificationKeyboardScreenFrame = {{INFINITY, INFINITY}, {0, 0}};

@interface SPKNotificationSlot : NSObject
@property (nonatomic, strong) SPKNotificationPillView *pill;
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, strong) NSTimer *timer;
@property (nonatomic, assign) CFTimeInterval shownAt;
// The same message is not shown twice.
@property (nonatomic, copy) NSString *contentKey;
// The banner of some work, even once it is over.
@property (nonatomic, assign) BOOL followsWork;
@end

@implementation SPKNotificationSlot

// Starts again when the message is shown again.
- (void)restartDismissTimer {
    self.shownAt = CACurrentMediaTime();
    [self dismissAfter:SPKNotificationPillDuration() atLeast:kSPKNotificationMinButtonDuration];
}

// Another message waits for the place.
- (void)makeRoom {
    NSTimeInterval left = kSPKNotificationMinWaitedDuration - (CACurrentMediaTime() - self.shownAt);
    [self dismissAfter:MAX(0.0, left) atLeast:0.0];
}

// The button may come after the message, so it is looked for at the end.
- (void)dismissAfter:(NSTimeInterval)delay atLeast:(NSTimeInterval)buttonDuration {
    [self.timer invalidate];
    __weak typeof(self) weakSelf = self;
    self.timer = [NSTimer scheduledTimerWithTimeInterval:delay
                                                 repeats:NO
                                                   block:^(__unused NSTimer *timer) {
                                                       SPKNotificationSlot *slot = weakSelf;
                                                       NSTimeInterval left = buttonDuration - (CACurrentMediaTime() - slot.shownAt);
                                                       if (slot.pill.hasButton && left > 0.05)
                                                           [slot dismissAfter:left atLeast:0.0];
                                                       else
                                                           [slot.pill dismiss];
                                                   }];
}

- (void)cancelDismissTimer {
    [self.timer invalidate];
    self.timer = nil;
}

@end

@interface SPKNotificationOverlayRootViewController : UIViewController
@end

@implementation SPKNotificationOverlayRootViewController
- (void)loadView {
    UIView *view = [[UIView alloc] initWithFrame:UIScreen.mainScreen.bounds];
    view.backgroundColor = UIColor.clearColor;
    self.view = view;
}
@end

@interface SPKNotificationPassthroughWindow : UIWindow
@end

@implementation SPKNotificationPassthroughWindow
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    if (hit == self || hit == self.rootViewController.view)
        return nil;
    return hit;
}
// It must not take the keyboard, or what a tap opens would close with it.
- (BOOL)canBecomeKeyWindow {
    return NO;
}
@end

NSArray<NSDictionary *> *SPKNotificationPreferenceSections(void) {
    return @[
        @{@"title" : @"Action Buttons",
          @"items" : @[
              kSPKNotificationDownloadLibrary,
              kSPKNotificationDownloadShare,
              kSPKNotificationCopyDownloadLink,
              kSPKNotificationCopyMedia,
              kSPKNotificationDownloadGallery,
              kSPKNotificationDownloadAllLibrary,
              kSPKNotificationDownloadAllShare,
              kSPKNotificationDownloadAllGallery,
              kSPKNotificationDownloadAllClipboard,
              kSPKNotificationDownloadAllLinks,
              kSPKNotificationExpand,
              kSPKNotificationViewThumbnail,
              kSPKNotificationCopyCaption,
              kSPKNotificationCopyLink,
              kSPKNotificationOpenTopicSettings,
              kSPKNotificationRepost,
              kSPKNotificationDownloadAudio,
              kSPKNotificationDownloadAudioShare,
              kSPKNotificationDownloadAudioGallery,
              kSPKNotificationPlayAudio,
              kSPKNotificationCopyAudioURL,
          ]},
        // The messages of auto-save, together.
        @{@"title" : @"Auto-Save",
          @"items" : @[
              kSPKNotificationStoryAutoSave,
              kSPKNotificationDirectAutoSave,
              kSPKNotificationInstantsAutoSave,
              kSPKNotificationAutoSavePending,
              kSPKNotificationAutoSaveSummary,
              kSPKNotificationStoryAutoSaveUserRule,
              kSPKNotificationDirectAutoSaveThreadRule,
              kSPKNotificationInstantsAutoSaveUserRule,
          ]},
        @{@"title" : @"Stories",
          @"items" : @[
              kSPKNotificationStoryMarkSeen,
              kSPKNotificationStorySeenUserRule,
              kSPKNotificationStoryMentionsSheet,
          ]},
        @{@"title" : @"Messages",
          @"items" : @[
              kSPKNotificationDirectVisualMarkSeen,
              kSPKNotificationThreadMessagesMarkSeen,
              kSPKNotificationDirectSeenReceiptBlocked,
              kSPKNotificationDirectThreadSeenRule,
              kSPKNotificationDirectHiddenChat,
              kSPKNotificationUnsentMessage,
              kSPKNotificationUnsentReaction,
              kSPKNotificationPresenceOnline,
              kSPKNotificationPresenceOffline,
              kSPKNotificationPresenceTyping,
              kSPKNotificationPresenceRead,
              kSPKNotificationPresenceUserRule,
              kSPKNotificationFakeLocation,
          ]},
        @{@"title" : @"Instants",
          @"items" : @[
              kSPKNotificationInstantsCaptureBlocked,
              kSPKNotificationInstantsUpload,
              kSPKNotificationInstantsMarkSeen,
          ]},
        @{@"title" : @"Profile",
          @"items" : @[
              kSPKNotificationProfileCopyInfo,
              kSPKNotificationProfileAnalyzerComplete,
              kSPKNotificationProfileStorySeenUserRule,
              kSPKNotificationProfileMessagesSeenUserRule,
          ]},
        @{@"title" : @"Comments",
          @"items" : @[
              kSPKNotificationCopyComment,
              kSPKNotificationCopyGIFLink,
              kSPKNotificationCopyGIFTitle,
              kSPKNotificationCommentSortUnavailable,
          ]},
        @{@"title" : @"Media",
          @"items" : @[
              kSPKNotificationMediaPreviewSavePhotos,
              kSPKNotificationMediaPreviewSaveGallery,
              kSPKNotificationMediaPreviewShare,
              kSPKNotificationMediaPreviewCopy,
              kSPKNotificationMediaPreviewDeleteGallery,
              kSPKNotificationTrim,
              kSPKNotificationPhotoEdit,
              kSPKNotificationMediaEncodingLogs,
          ]},
        @{@"title" : @"Gallery",
          @"items" : @[
              kSPKNotificationGalleryOpenOriginal,
              kSPKNotificationGalleryOpenProfile,
              kSPKNotificationGalleryDeleteFile,
              kSPKNotificationGalleryDeleteSelected,
              kSPKNotificationGalleryBulkDelete,
              kSPKNotificationGalleryImport,
          ]},
        @{@"title" : @"Settings & Tools",
          @"items" : @[
              kSPKNotificationSettingsExport,
              kSPKNotificationSettingsImport,
              kSPKNotificationSettingsClearCache,
              kSPKNotificationAppIcon,
              kSPKNotificationCopyDescription,
              kSPKNotificationCopyNoteText,
              kSPKNotificationStoryMentionsCopyUsername,
              kSPKNotificationShareLongPressCopyLink,
              kSPKNotificationShareSheetPin,
              kSPKNotificationClipboardUsername,
              kSPKNotificationFlexUnavailable,
          ]},
        // Its switch is on a row of its own.
        @{@"title" : @"Setting changes",
          @"items" : @[ kSPKNotificationSettingChange ],
          @"alone" : @YES},
    ];
}

NSDictionary<NSString *, id> *SPKNotificationDefaultPreferences(void) {
    NSMutableDictionary *defaults = [@{
        kSPKNotificationPillDurationKey : @(kSPKNotificationDefaultPillDuration),
        kSPKNotificationProgressSubtitleStyleKey : @"both",
        kSPKNotificationPillPositionKey : @"bottom",
        kSPKNotificationHapticsEnabledKey : @YES,
    } mutableCopy];

    for (NSDictionary *section in SPKNotificationPreferenceSections())
        defaults[SPKPrefNotificationSectionKey(SPKNotificationSectionIdentifier(section[@"title"]))] = @YES;
    return defaults;
}

// A name that never changes.
NSString *SPKNotificationSectionIdentifier(NSString *title) {
    NSMutableString *slug = [NSMutableString string];
    for (NSUInteger i = 0; i < title.length; i++) {
        unichar c = [title characterAtIndex:i];
        if ((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9'))
            [slug appendFormat:@"%C", c];
        else if (c >= 'A' && c <= 'Z')
            [slug appendFormat:@"%C", (unichar)(c + 32)];
        else if (slug.length > 0 && ![slug hasSuffix:@"_"])
            [slug appendString:@"_"];
    }
    while ([slug hasSuffix:@"_"])
        [slug deleteCharactersInRange:NSMakeRange(slug.length - 1, 1)];
    return [slug copy];
}

// The group of a message, or nil.
static NSString *SPKNotificationSectionForIdentifier(NSString *identifier) {
    static NSDictionary<NSString *, NSString *> *map;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSMutableDictionary<NSString *, NSString *> *building = [NSMutableDictionary dictionary];
        for (NSDictionary *section in SPKNotificationPreferenceSections()) {
            NSString *sectionIdentifier = SPKNotificationSectionIdentifier(section[@"title"]);
            for (NSString *item in section[@"items"])
                building[item] = sectionIdentifier;
        }
        map = [building copy];
    });
    return map[identifier ?: @""];
}

// One switch for the group. A message without a group always shows.
BOOL SPKNotificationIsEnabled(NSString *identifier) {
    NSString *section = SPKNotificationSectionForIdentifier(identifier);
    return !section || [SPKUtils getBoolPref:SPKPrefNotificationSectionKey(section)];
}

NSTimeInterval SPKNotificationPillDuration(void) {
    // For this account.
    NSTimeInterval duration = [SPKUtils getDoublePref:kSPKNotificationPillDurationKey];
    if (duration <= 0.0)
        duration = kSPKNotificationDefaultPillDuration;
    return MIN(kSPKNotificationMaxPillDuration, MAX(kSPKNotificationMinPillDuration, duration));
}

BOOL SPKNotificationShowsAtBottom(void) {
    return ![[SPKUtils getStringPref:kSPKNotificationPillPositionKey] isEqualToString:@"top"];
}

UIImage *SPKNotificationIconNamed(NSString *name) {
    if (name.length == 0)
        return nil;
    return [SPKAssetUtils instagramIconNamed:name
                                   pointSize:kSPKNotificationIconSize
                               renderingMode:UIImageRenderingModeAlwaysTemplate];
}

// Two options turn it off: one for the whole tweak, one for the banners.
static void SPKNotificationPlayHaptic(SPKNotificationTone tone) {
    if ([SPKUtils getBoolPref:@"general_disable_haptics"] || ![SPKUtils getBoolPref:kSPKNotificationHapticsEnabledKey])
        return;
    if (tone == SPKNotificationToneInfo)
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    else
        [[UINotificationFeedbackGenerator new] notificationOccurred:tone == SPKNotificationToneError ? UINotificationFeedbackTypeError
                                                                                                     : UINotificationFeedbackTypeSuccess];
}

@interface SPKNotificationCenter ()
@property (nonatomic, strong) NSMutableArray<SPKNotificationSlot *> *visible;
@property (nonatomic, strong) NSMutableArray<SPKNotificationSlot *> *queue;
@property (nonatomic, strong) SPKNotificationPassthroughWindow *overlayWindow;
@property (nonatomic, strong) SPKNotificationOverlayRootViewController *overlayRoot;
// Where the banners are.
@property (nonatomic, weak) UIView *host;
// The message shown before a download.
@property (nonatomic, weak) SPKNotificationPillView *transientProgressPill;
@end

// YES when the settings are open, so no message offers to open them.
static BOOL SPKNotifTreeHasClass(UIViewController *vc, Class cls, NSMutableSet *seen) {
    if (!vc || [seen containsObject:vc])
        return NO;
    [seen addObject:vc];
    if ([vc isKindOfClass:cls])
        return YES;
    if (SPKNotifTreeHasClass(vc.presentedViewController, cls, seen))
        return YES;
    if ([vc isKindOfClass:UINavigationController.class]) {
        for (UIViewController *child in ((UINavigationController *)vc).viewControllers) {
            if (SPKNotifTreeHasClass(child, cls, seen))
                return YES;
        }
    }
    for (UIViewController *child in vc.childViewControllers) {
        if (SPKNotifTreeHasClass(child, cls, seen))
            return YES;
    }
    return NO;
}

static BOOL SPKSettingsAreOpen(void) {
    Class cls = NSClassFromString(@"SPKSettingsViewController");
    if (!cls)
        return NO;
    NSMutableSet *seen = [NSMutableSet set];
    for (UIWindow *window in UIApplication.sharedApplication.windows) {
        if (window.hidden)
            continue;
        if (SPKNotifTreeHasClass(window.rootViewController, cls, seen))
            return YES;
    }
    return NO;
}

@implementation SPKNotificationCenter

+ (void)load {
    [NSNotificationCenter.defaultCenter addObserverForName:UIKeyboardWillChangeFrameNotification
                                                    object:nil
                                                     queue:NSOperationQueue.mainQueue
                                                usingBlock:^(NSNotification *note) {
                                                    [self spk_keyboardWillChange:note hiding:NO];
                                                }];
    [NSNotificationCenter.defaultCenter addObserverForName:UIKeyboardWillHideNotification
                                                    object:nil
                                                     queue:NSOperationQueue.mainQueue
                                                usingBlock:^(NSNotification *note) {
                                                    [self spk_keyboardWillChange:note hiding:YES];
                                                }];
}

+ (void)spk_keyboardWillChange:(NSNotification *)note hiding:(BOOL)hiding {
    NSValue *endFrame = note.userInfo[UIKeyboardFrameEndUserInfoKey];
    sSPKNotificationKeyboardScreenFrame = (hiding || !endFrame) ? CGRectNull : endFrame.CGRectValue;
    SPKNotificationCenter *center = [self spk_existingCenter];
    if (center.visible.count == 0)
        return;
    NSTimeInterval duration = [note.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    UIViewAnimationCurve curve = (UIViewAnimationCurve)[note.userInfo[UIKeyboardAnimationCurveUserInfoKey] integerValue];
    [center relayout];
    [UIView animateWithDuration:duration > 0.0 ? duration : 0.25
                          delay:0
                        options:(UIViewAnimationOptions)curve << 16 | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
                         [center.host layoutIfNeeded];
                     }
                     completion:nil];
}

static SPKNotificationCenter *sSPKNotificationSharedCenter;

+ (instancetype)spk_existingCenter {
    return sSPKNotificationSharedCenter;
}

+ (instancetype)shared {
    static SPKNotificationCenter *center;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        center = [SPKNotificationCenter new];
        sSPKNotificationSharedCenter = center;
    });
    return center;
}

- (instancetype)init {
    self = [super init];
    if (!self)
        return nil;
    _visible = [NSMutableArray array];
    _queue = [NSMutableArray array];
    return self;
}

- (UIWindow *)primaryWindow {
    UIViewController *topController = topMostController();
    if (topController.view.window && !topController.view.window.hidden)
        return topController.view.window;
    if (UIApplication.sharedApplication.keyWindow && !UIApplication.sharedApplication.keyWindow.hidden)
        return UIApplication.sharedApplication.keyWindow;
    for (UIWindow *window in UIApplication.sharedApplication.windows.reverseObjectEnumerator) {
        if (!window.hidden && window.alpha > 0.01 && window.windowLevel <= UIWindowLevelAlert)
            return window;
    }
    return UIApplication.sharedApplication.windows.firstObject;
}

- (UIWindowScene *)windowScene {
    UIWindow *window = [self primaryWindow];
    if ([window.windowScene isKindOfClass:UIWindowScene.class])
        return window.windowScene;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if ([scene isKindOfClass:UIWindowScene.class] && scene.activationState == UISceneActivationStateForegroundActive) {
            return (UIWindowScene *)scene;
        }
    }
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if ([scene isKindOfClass:UIWindowScene.class])
            return (UIWindowScene *)scene;
    }
    return nil;
}

- (UIView *)hostView {
    UIWindowScene *scene = [self windowScene];
    if (!scene)
        return [self primaryWindow] ?: topMostController().view;
    if (!self.overlayWindow || self.overlayWindow.windowScene != scene) {
        self.overlayRoot = [SPKNotificationOverlayRootViewController new];
        self.overlayWindow = [[SPKNotificationPassthroughWindow alloc] initWithWindowScene:scene];
        self.overlayWindow.rootViewController = self.overlayRoot;
        self.overlayWindow.backgroundColor = UIColor.clearColor;
        self.overlayWindow.opaque = NO;
        self.overlayWindow.windowLevel = UIWindowLevelAlert + 100.0;
        self.overlayWindow.frame = scene.coordinateSpace.bounds;
    }
    self.overlayRoot.view.frame = self.overlayWindow.bounds;
    self.overlayWindow.hidden = NO;
    return self.overlayRoot.view;
}

- (void)cleanupIfEmpty {
    if (self.visible.count > 0 || self.queue.count > 0)
        return;
    self.overlayWindow.hidden = YES;
    self.overlayWindow.rootViewController = nil;
    self.overlayWindow = nil;
    self.overlayRoot = nil;
}

- (void)onMain:(dispatch_block_t)block {
    if (!block)
        return;
    if (NSThread.isMainThread)
        block();
    else
        dispatch_async(dispatch_get_main_queue(), block);
}

// The keyboard, when it is open.
- (CGRect)keyboardFrame {
    UIScreen *screen = self.host.window.screen;
    if (!screen || CGRectIsNull(sSPKNotificationKeyboardScreenFrame) || CGRectIsEmpty(sSPKNotificationKeyboardScreenFrame))
        return CGRectNull;
    CGRect frame = [self.host convertRect:sSPKNotificationKeyboardScreenFrame fromCoordinateSpace:screen.coordinateSpace];
    return CGRectGetWidth(frame) < CGRectGetWidth(self.host.bounds) - 1.0 ? CGRectNull : frame;
}

// A sheet that leaves enough room above it.
- (CGRect)sheetFrame {
    UIViewController *top = topMostController();
    if (!top.presentingViewController || top.isBeingDismissed)
        return CGRectNull;
    UIView *sheet = top.sheetPresentationController.presentedView;
    UIScreen *screen = self.host.window.screen;
    if (!sheet.window || !screen)
        return CGRectNull;
    CGRect frame = [self.host convertRect:[sheet convertRect:sheet.bounds toCoordinateSpace:screen.coordinateSpace]
                      fromCoordinateSpace:screen.coordinateSpace];
    CGFloat room = CGRectGetMinY(frame) - self.host.safeAreaInsets.top;
    return room < kSPKNotificationMinRoomAboveSheet ? CGRectNull : frame;
}

// How far above the safe area the keyboard or a sheet goes. Instagram's own messages avoid
// them too.
- (CGFloat)obstacleHeight {
    CGFloat safeBottom = CGRectGetMaxY(self.host.bounds) - self.host.safeAreaInsets.bottom;
    CGFloat top = safeBottom;
    for (NSValue *frame in @[ @([self keyboardFrame]), @([self sheetFrame]) ]) {
        if (!CGRectIsNull(frame.CGRectValue))
            top = MIN(top, CGRectGetMinY(frame.CGRectValue));
    }
    return safeBottom - top;
}

- (void)relayout {
    BOOL atBottom = SPKNotificationShowsAtBottom();
    CGFloat obstacle = atBottom ? [self obstacleHeight] : 0.0;
    CGFloat offset = atBottom ? MAX(kSPKNotificationBottomMargin, obstacle > 0.0 ? obstacle + kSPKNotificationObstacleMargin : 0.0)
                              : kSPKNotificationTopMargin;
    UIEdgeInsets safeArea = self.host.window.safeAreaInsets;
    for (SPKNotificationSlot *slot in self.visible) {
        SPKNotificationPillView *pill = slot.pill;
        pill.edgeInset = !atBottom ? safeArea.top : obstacle > 0.0 ? -obstacle : safeArea.bottom;
        if (pill.isDismissing)
            continue;
        pill.positionConstraint.constant = atBottom ? -offset : offset;
        offset += pill.contentHeight + kSPKNotificationStackSpacing;
    }
}

// The same movement as Instagram's own messages.
- (void)relayoutAnimated {
    [self relayout];
    [UIView animateWithDuration:kSPKNotificationMotionDuration
                          delay:0.0
         usingSpringWithDamping:kSPKNotificationMotionDamping
          initialSpringVelocity:0.0
                        options:UIViewAnimationOptionAllowUserInteraction
                     animations:^{
                         for (SPKNotificationSlot *slot in self.visible) {
                             if (!slot.pill.isDismissing)
                                 slot.pill.alpha = 1.0;
                         }
                         [self.host layoutIfNeeded];
                     }
                     completion:nil];
}

- (void)insertSlot:(SPKNotificationSlot *)slot {
    UIView *host = [self hostView];
    self.host = host;
    SPKNotificationPillView *pill = slot.pill;
    [host insertSubview:pill atIndex:0];
    pill.positionConstraint = SPKNotificationShowsAtBottom()
                                  ? [pill.bottomAnchor constraintEqualToAnchor:host.safeAreaLayoutGuide.bottomAnchor]
                                  : [pill.topAnchor constraintEqualToAnchor:host.safeAreaLayoutGuide.topAnchor];
    [NSLayoutConstraint activateConstraints:@[
        pill.positionConstraint,
        [pill.centerXAnchor constraintEqualToAnchor:host.centerXAnchor],
    ]];
    [self.visible addObject:slot];

    __weak typeof(self) weakSelf = self;
    __weak SPKNotificationSlot *weakSlot = slot;
    pill.onDidDismiss = ^{
        __strong typeof(weakSelf) self = weakSelf;
        SPKNotificationSlot *strongSlot = weakSlot;
        if (!self || !strongSlot)
            return;
        [strongSlot cancelDismissTimer];
        [self.visible removeObject:strongSlot];
        [self showNextMessage];
        [self relayoutAnimated];
        [self cleanupIfEmpty];
    };

    [self relayout];
    pill.positionConstraint.constant = pill.hiddenOffset;
    pill.alpha = pill.hiddenAlpha;
    [UIView performWithoutAnimation:^{
        [host layoutIfNeeded];
    }];
    [self relayoutAnimated];
    if (!pill.running)
        [slot restartDismissTimer];
}

// One message at a time. A download in progress stays beside it.
- (void)showNextMessage {
    BOOL waiting = NO;
    for (SPKNotificationSlot *slot in self.visible) {
        if (slot.pill.running)
            continue;
        if (!slot.pill.isDismissing && self.queue.count > 0)
            [slot makeRoom];
        waiting = YES;
    }
    if (waiting || self.queue.count == 0)
        return;
    SPKNotificationSlot *next = self.queue.firstObject;
    [self.queue removeObjectAtIndex:0];
    [self insertSlot:next];
}

- (void)showMessagePill:(SPKNotificationPillView *)pill identifier:(NSString *)identifier contentKey:(NSString *)contentKey {
    SPKNotificationSlot *slot = [SPKNotificationSlot new];
    slot.pill = pill;
    slot.identifier = identifier;
    slot.contentKey = contentKey;
    [self.queue addObject:slot];
    [self showNextMessage];
}

- (void)updatePosition {
    if (self.visible.count > 0)
        [self relayoutAnimated];
}

- (void)showPill:(SPKNotificationPillView *)pill {
    [self showMessagePill:pill identifier:nil contentKey:nil];
}

// Opens the list a message is about, or nil when there is none.
static void (^SPKNotificationListOpener(NSString *identifier))(void) {
    NSString *key = identifier;
    UIViewController * (^list)(void) = nil;
    if ([identifier isEqualToString:kSPKNotificationStorySeenUserRule] || [identifier isEqualToString:kSPKNotificationProfileStorySeenUserRule]) {
        key = @"story_manual_seen";
        list = ^{
            return SPKStoryManualSeenListViewController();
        };
    } else if ([identifier isEqualToString:kSPKNotificationDirectThreadSeenRule] || [identifier isEqualToString:kSPKNotificationProfileMessagesSeenUserRule]) {
        key = @"direct_manual_seen";
        list = ^{
            return SPKDirectManualSeenListViewController();
        };
    } else if ([identifier isEqualToString:kSPKNotificationDirectHiddenChat]) {
        key = @"direct_hidden_chats";
        list = ^{
            return SPKDirectHiddenChatsListViewController();
        };
    } else if (SPKAutoSaveListViewControllerForRuleIdentifier(identifier)) {
        // Found at the tap, since the mode can have changed.
        list = ^{
            return SPKAutoSaveListViewControllerForRuleIdentifier(identifier);
        };
    }
    if (!list)
        return nil;
    return ^{
        UIViewController *controller = list();
        if (controller)
            [SPKUtils presentViewControllerInSheet:controller revealKey:[@"list." stringByAppendingString:key]];
    };
}

- (void)notifyIdentifier:(NSString *)identifier
                   title:(NSString *)title
                subtitle:(NSString *)subtitle
                    icon:(NSString *)icon
                 picture:(UIImage *)picture
                    tone:(SPKNotificationTone)tone
                  action:(NSString *)action
                 handler:(void (^)(void))handler {
    if (!SPKNotificationIsEnabled(identifier))
        return;
    [self onMain:^{
        SPKNotificationPlayHaptic(tone);
        // The same message stays longer instead of showing twice.
        NSString *contentKey = [NSString stringWithFormat:@"%@\x1f%@\x1f%@", identifier, title, subtitle];
        for (SPKNotificationSlot *slot in self.visible) {
            if (![slot.contentKey isEqualToString:contentKey] || slot.pill.isDismissing)
                continue;
            [slot restartDismissTimer];
            [slot.pill animatePulse];
            if (handler)
                [slot.pill setActionTitle:action handler:handler];
            return;
        }
        for (SPKNotificationSlot *slot in self.queue) {
            if ([slot.contentKey isEqualToString:contentKey])
                return;
        }

        SPKNotificationPillView *pill = [SPKNotificationPillView messagePillWithTitle:title subtitle:subtitle icon:SPKNotificationIconNamed(icon)];
        if (picture)
            [pill setPicture:picture round:YES];
        // Nothing to open from the settings, or after an error.
        BOOL opensList = !SPKSettingsAreOpen() &&
                         (tone != SPKNotificationToneError || [identifier isEqualToString:kSPKNotificationDirectHiddenChat]);
        if (handler)
            [pill setActionTitle:action handler:handler];
        else if (opensList)
            [pill setActionTitle:@"Open" handler:SPKNotificationListOpener(identifier)];
        [self showMessagePill:pill identifier:identifier contentKey:contentKey];
    }];
}

// Changes can come fast, so they all use the same banner.
- (void)notifySettingChange:(NSString *)title subtitle:(NSString *)subtitle icon:(UIImage *)icon {
    if (!SPKNotificationIsEnabled(kSPKNotificationSettingChange))
        return;
    SPKNotificationPlayHaptic(SPKNotificationToneInfo);
    for (SPKNotificationSlot *slot in [self.visible arrayByAddingObjectsFromArray:self.queue]) {
        if (![slot.identifier isEqualToString:kSPKNotificationSettingChange] || slot.pill.isDismissing)
            continue;
        [slot.pill showMessageWithTitle:title subtitle:subtitle icon:icon];
        if ([self.visible containsObject:slot]) {
            [slot restartDismissTimer];
            [self relayoutAnimated];
        }
        return;
    }
    [self showMessagePill:[SPKNotificationPillView messagePillWithTitle:title subtitle:subtitle icon:icon]
               identifier:kSPKNotificationSettingChange
               contentKey:nil];
}

- (SPKNotificationPillView *)beginProgressForIdentifier:(NSString *)identifier
                                                  title:(NSString *)title
                                               onCancel:(void (^)(void))onCancel {
    if (!SPKNotificationIsEnabled(identifier))
        return nil;
    return [self beginUnmanagedProgressWithTitle:title onCancel:onCancel];
}

- (SPKNotificationPillView *)beginUnmanagedProgressWithTitle:(NSString *)title
                                                    onCancel:(void (^)(void))onCancel {
    return [self beginUnmanagedProgressWithTitle:title onCancel:onCancel transient:NO];
}

- (SPKNotificationPillView *)beginTransientProgressWithTitle:(NSString *)title
                                                    onCancel:(void (^)(void))onCancel {
    return [self beginUnmanagedProgressWithTitle:title onCancel:onCancel transient:YES];
}

- (void)dismissTransientProgressPill {
    [self onMain:^{
        [self.transientProgressPill dismiss];
        self.transientProgressPill = nil;
    }];
}

- (SPKNotificationPillView *)beginUnmanagedProgressWithTitle:(NSString *)title
                                                    onCancel:(void (^)(void))onCancel
                                                   transient:(BOOL)transient {
    __block SPKNotificationPillView *pill = nil;
    dispatch_block_t create = ^{
        for (SPKNotificationSlot *slot in self.visible) {
            if (!slot.followsWork || slot.pill.isDismissing)
                continue;
            // The same banner follows the next work.
            pill = slot.pill;
            [pill updateProgressTitle:title subtitle:nil];
            if (onCancel)
                pill.onCancel = onCancel;
            pill.cancellable = YES;
            self.transientProgressPill = nil;
            return;
        }
        pill = [SPKNotificationPillView progressPill];
        [pill updateProgressTitle:title subtitle:nil];
        pill.onCancel = onCancel;
        // No percentage for this.
        if (transient)
            [pill setProgressIndeterminate:YES];
        self.transientProgressPill = transient ? pill : nil;

        SPKNotificationSlot *slot = [SPKNotificationSlot new];
        slot.pill = pill;
        slot.followsWork = YES;
        __weak typeof(self) weakSelf = self;
        __weak SPKNotificationSlot *weakSlot = slot;
        pill.onTonePresented = ^(SPKNotificationTone tone) {
            SPKNotificationPlayHaptic(tone);
            // The result is now the message: an older one leaves.
            for (SPKNotificationSlot *other in weakSelf.visible) {
                if (other != weakSlot && !other.pill.running && !other.pill.isDismissing)
                    [other makeRoom];
            }
            [weakSlot restartDismissTimer];
            [weakSelf relayoutAnimated];
        };
        pill.onReturnedToProgress = ^{
            [weakSlot cancelDismissTimer];
        };
        [self insertSlot:slot];
    };
    if (NSThread.isMainThread)
        create();
    else
        dispatch_sync(dispatch_get_main_queue(), create);
    return pill;
}

@end

void SPKNotify(NSString *identifier, NSString *title, NSString *subtitle, NSString *icon, SPKNotificationTone tone) {
    SPKNotifyWithAction(identifier, title, subtitle, icon, nil, tone, nil, nil);
}

void SPKNotifyWithAction(NSString *identifier,
                         NSString *title,
                         NSString *subtitle,
                         NSString *icon,
                         UIImage *picture,
                         SPKNotificationTone tone,
                         NSString *action,
                         void (^handler)(void)) {
    [[SPKNotificationCenter shared] notifyIdentifier:identifier title:title subtitle:subtitle icon:icon picture:picture tone:tone action:action handler:handler];
}

void SPKNotifySettingChange(NSString *title, NSString *subtitle, UIImage *icon) {
    [[SPKNotificationCenter shared] notifySettingChange:title subtitle:subtitle icon:icon];
}

SPKNotificationPillView *SPKNotifyProgress(NSString *identifier, NSString *title, void (^onCancel)(void)) {
    return [[SPKNotificationCenter shared] beginProgressForIdentifier:identifier title:title onCancel:onCancel];
}
