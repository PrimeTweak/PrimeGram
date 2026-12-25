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
SPK_NOTIF_CONST(kSPKNotificationDownloadQueueFinished, "download_queue_finished");
SPK_NOTIF_CONST(kSPKNotificationQueuedDownloadFailed, "queued_download_failed");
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

SPK_NOTIF_CONST(kSPKNotificationGalleryOpenOriginal, "gallery_open_original");
SPK_NOTIF_CONST(kSPKNotificationGalleryOpenProfile, "gallery_open_profile");
SPK_NOTIF_CONST(kSPKNotificationGalleryDeleteFile, "gallery_delete_file");
SPK_NOTIF_CONST(kSPKNotificationGalleryDeleteSelected, "gallery_delete_selected");
SPK_NOTIF_CONST(kSPKNotificationGalleryBulkDelete, "gallery_bulk_delete");
SPK_NOTIF_CONST(kSPKNotificationGalleryImport, "gallery_import");

SPK_NOTIF_CONST(kSPKNotificationSettingChange, "setting_change");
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
NSString *const kSPKNotificationPillGlowEnabledKey = @"notifs_pill_glow";
// The vibration of messages only.
NSString *const kSPKNotificationHapticsEnabledKey = @"notifs_haptics";
NSString *const kSPKNotificationPillLiquidGlassEnabledKey = @"notifs_pill_liquid_glass";
NSString *const kSPKNotificationProgressSubtitleStyleKey = @"notifs_progress_subtitle_style";
NSString *const kSPKNotificationPillPositionKey = @"notifs_pill_position";
NSString *const kSPKNotificationStyleKey = @"notifs_style";

static CGFloat const kSPKNotificationStackSpacing = 8.0;
static CGFloat const kSPKNotificationTopMargin = 8.0;
// Above Instagram's tab bar.
static CGFloat const kSPKNotificationBottomMargin = 60.0;
// Where Instagram shows its own.
static CGFloat const kSPKNotificationInstagramBottomMargin = 57.0;
static NSTimeInterval const kSPKNotificationInsertDuration = 0.55;
static NSTimeInterval const kSPKNotificationInstagramFadeInDuration = 0.15;
static NSTimeInterval const kSPKNotificationDefaultPillDuration = 1.5;
static NSTimeInterval const kSPKNotificationMinPillDuration = 0.5;
static NSTimeInterval const kSPKNotificationMaxPillDuration = 5.0;
static NSUInteger const kSPKNotificationMaxQueuedToasts = 3;
// Closer when the keyboard is open.
static CGFloat const kSPKNotificationKeyboardMargin = 12.0;

// Where the keyboard is, known from the start.
static CGRect sSPKNotificationKeyboardScreenFrame = {{INFINITY, INFINITY}, {0, 0}};

@interface SPKNotificationSlot : NSObject
@property (nonatomic, strong) SPKNotificationPillView *pill;
@property (nonatomic, strong) NSLayoutConstraint *topConstraint;
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, assign) BOOL progress;
@property (nonatomic, strong) NSTimer *timer;
// The same message is not shown twice.
@property (nonatomic, copy) NSString *contentKey;
@end

@implementation SPKNotificationSlot

// Starts again when the message is shown again.
- (void)restartDismissTimer {
    [self.timer invalidate];
    __weak typeof(self) weakSelf = self;
    self.timer = [NSTimer scheduledTimerWithTimeInterval:SPKNotificationPillDuration()
                                                 repeats:NO
                                                   block:^(__unused NSTimer *timer) {
                                                       SPKNotificationPillView *pill = weakSelf.pill;
                                                       if (pill.superview)
                                                           [pill dismiss];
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
        kSPKNotificationPillGlowEnabledKey : @YES,
        kSPKNotificationPillLiquidGlassEnabledKey : @NO,
        kSPKNotificationPillDurationKey : @(kSPKNotificationDefaultPillDuration),
        kSPKNotificationProgressSubtitleStyleKey : @"both",
        kSPKNotificationPillPositionKey : @"top",
        kSPKNotificationStyleKey : @"pill",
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

// One switch for the group.
BOOL SPKNotificationIsEnabled(NSString *identifier) {
    NSString *section = SPKNotificationSectionForIdentifier(identifier);
    return section && [SPKUtils getBoolPref:SPKPrefNotificationSectionKey(section)];
}

NSTimeInterval SPKNotificationPillDuration(void) {
    // For this account.
    NSTimeInterval duration = [SPKUtils getDoublePref:kSPKNotificationPillDurationKey];
    if (duration <= 0.0)
        duration = kSPKNotificationDefaultPillDuration;
    return MIN(kSPKNotificationMaxPillDuration, MAX(kSPKNotificationMinPillDuration, duration));
}

BOOL SPKNotificationUsesInstagramStyle(void) {
    return [[SPKUtils getStringPref:kSPKNotificationStyleKey] isEqualToString:@"instagram"];
}

UIImage *SPKNotificationIconNamed(NSString *iconResource, BOOL instagramStyle) {
    if (iconResource.length == 0)
        return nil;
    NSString *name = iconResource;
    if (instagramStyle) {
        NSString *base = [name hasSuffix:@"_filled"] ? [name substringToIndex:name.length - @"_filled".length] : name;
        NSString *outline = [base stringByAppendingString:@"_outline"];
        if ([SPKAssetUtils resolvedInstagramIconNameForName:outline].length > 0)
            name = outline;
        else if (base.length < name.length && [SPKAssetUtils resolvedInstagramIconNameForName:base].length > 0)
            name = base;
    }
    return [SPKAssetUtils instagramIconNamed:name
                                   pointSize:instagramStyle ? kSPKNotificationInstagramIconSize : 16.0
                               renderingMode:UIImageRenderingModeAlwaysTemplate];
}

void SPKNotificationTriggerHaptic(NSString *identifier, SPKNotificationTone tone) {
    if (!SPKNotificationSectionForIdentifier(identifier))
        return;
    // Two options: one for the whole tweak, one for messages.
    if ([SPKUtils getBoolPref:@"general_disable_haptics"])
        return;
    if (![SPKUtils getBoolPref:kSPKNotificationHapticsEnabledKey])
        return;
    if (!SPKNotificationIsEnabled(identifier))
        return;

    dispatch_block_t trigger = ^{
        switch (tone) {
        case SPKNotificationToneSuccess: {
            UINotificationFeedbackGenerator *haptic = [[UINotificationFeedbackGenerator alloc] init];
            [haptic notificationOccurred:UINotificationFeedbackTypeSuccess];
            break;
        }
        case SPKNotificationToneError: {
            UINotificationFeedbackGenerator *haptic = [[UINotificationFeedbackGenerator alloc] init];
            [haptic notificationOccurred:UINotificationFeedbackTypeError];
            break;
        }
        case SPKNotificationToneInfo:
        default: {
            UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
            [haptic impactOccurred];
            break;
        }
        }
    };

    if (NSThread.isMainThread)
        trigger();
    else
        dispatch_async(dispatch_get_main_queue(), trigger);
}

SPKNotificationTone SPKNotificationToneForIconResource(NSString *iconResource) {
    if ([iconResource isEqualToString:@"error_filled"] ||
        [iconResource isEqualToString:@"error_circle_filled"])
        return SPKNotificationToneError;
    if ([iconResource isEqualToString:@"circle_check_filled"] ||
        [iconResource isEqualToString:@"copy_filled"]) {
        return SPKNotificationToneSuccess;
    }
    return SPKNotificationToneInfo;
}

static NSString *SPKNotificationIconResourceForTone(NSString *iconResource, SPKNotificationTone tone) {
    switch (tone) {
    case SPKNotificationToneSuccess:
        return @"circle_check_filled";
    case SPKNotificationToneError:
        return @"error_filled";
    case SPKNotificationToneInfo:
    default:
        return iconResource.length ? iconResource : @"info_filled";
    }
}

@interface SPKNotificationCenter ()
@property (nonatomic, strong) NSMutableArray<SPKNotificationSlot *> *visible;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *queue;
@property (nonatomic, strong) SPKNotificationPassthroughWindow *overlayWindow;
@property (nonatomic, strong) SPKNotificationOverlayRootViewController *overlayRoot;
// The message shown before a download.
@property (nonatomic, weak) SPKNotificationPillView *transientProgressPill;
// The one that is closing.
@property (nonatomic, weak) SPKNotificationPillView *departingTransientPill;
- (void)notifyIdentifier:(NSString *)identifier
                   title:(NSString *)title
                subtitle:(NSString *)subtitle
            iconResource:(NSString *)iconResource
                    tone:(SPKNotificationTone)tone
           triggerHaptic:(BOOL)triggerHaptic
                   onTap:(void (^)(void))onTap;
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

static BOOL SPKManualSeenSettingsUIVisible(void) {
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
                         [center.overlayRoot.view layoutIfNeeded];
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

// The height of the keyboard.
- (CGFloat)keyboardLift {
    UIView *host = self.overlayRoot.view;
    UIScreen *screen = host.window.screen;
    if (!host.window || !screen || CGRectIsNull(sSPKNotificationKeyboardScreenFrame) || CGRectIsEmpty(sSPKNotificationKeyboardScreenFrame))
        return 0.0;
    CGRect keyboard = [host convertRect:sSPKNotificationKeyboardScreenFrame fromCoordinateSpace:screen.coordinateSpace];
    if (CGRectGetWidth(keyboard) < CGRectGetWidth(host.bounds) - 1.0 || CGRectGetMinY(keyboard) >= CGRectGetMaxY(host.bounds))
        return 0.0;
    CGFloat safeBottom = CGRectGetMaxY(host.bounds) - host.safeAreaInsets.bottom;
    return MAX(0.0, safeBottom - CGRectGetMinY(keyboard));
}

- (CGFloat)baseBottomMargin {
    return SPKNotificationUsesInstagramStyle() ? kSPKNotificationInstagramBottomMargin : kSPKNotificationBottomMargin;
}

// How much the messages moved up.
- (CGFloat)bottomStackLift {
    CGFloat lift = [self keyboardLift];
    return lift > 0.0 ? MAX(0.0, lift + kSPKNotificationKeyboardMargin - [self baseBottomMargin]) : 0.0;
}

- (CGFloat)offsetForIndex:(NSUInteger)index {
    BOOL isBottom = [[SPKUtils getStringPref:kSPKNotificationPillPositionKey] isEqualToString:@"bottom"];
    CGFloat offset = isBottom ? [self baseBottomMargin] : kSPKNotificationTopMargin;
    if (isBottom)
        offset += [self bottomStackLift];
    for (NSUInteger i = 0; i < index && i < self.visible.count; i++) {
        SPKNotificationPillView *pill = self.visible[i].pill;
        CGFloat height = CGRectGetHeight(pill.bounds);
        if (height < 1.0)
            height = 52.0;
        offset += height + kSPKNotificationStackSpacing;
    }
    return offset;
}

- (void)relayout {
    BOOL isBottom = [[SPKUtils getStringPref:kSPKNotificationPillPositionKey] isEqualToString:@"bottom"];
    CGFloat bottomLift = isBottom ? [self bottomStackLift] : 0.0;
    for (NSUInteger i = 0; i < self.visible.count; i++) {
        CGFloat offset = [self offsetForIndex:i];
        self.visible[i].topConstraint.constant = isBottom ? -offset : offset;
        self.visible[i].pill.presentationBottomLift = bottomLift;
    }
}

- (void)relayoutAnimated:(BOOL)animated {
    UIView *host = self.overlayRoot.view;
    [self relayout];
    void (^layout)(void) = ^{
        [host layoutIfNeeded];
    };
    if (animated) {
        [UIView animateWithDuration:0.32 delay:0 usingSpringWithDamping:0.82 initialSpringVelocity:0.5 options:UIViewAnimationOptionCurveEaseOut animations:layout completion:nil];
    } else {
        layout();
    }
}

- (void)insertPill:(SPKNotificationPillView *)pill identifier:(NSString *)identifier progress:(BOOL)progress {
    UIView *host = [self hostView];
    [host addSubview:pill];
    BOOL isBottom = [[SPKUtils getStringPref:kSPKNotificationPillPositionKey] isEqualToString:@"bottom"];
    NSLayoutConstraint *anchor;
    if (isBottom) {
        // It comes from behind the keyboard.
        CGFloat lift = [self bottomStackLift];
        anchor = [pill.bottomAnchor constraintEqualToAnchor:host.safeAreaLayoutGuide.bottomAnchor constant:90.0 - lift];
    } else {
        anchor = [pill.topAnchor constraintEqualToAnchor:host.safeAreaLayoutGuide.topAnchor constant:-90.0];
    }
    [pill setPresentationTopConstraint:anchor];
    [NSLayoutConstraint activateConstraints:@[
        anchor,
        [pill.centerXAnchor constraintEqualToAnchor:host.centerXAnchor],
    ]];

    SPKNotificationSlot *slot = [SPKNotificationSlot new];
    slot.pill = pill;
    slot.topConstraint = anchor;
    slot.identifier = identifier ?: @"";
    slot.progress = progress;
    [self.visible addObject:slot];

    __weak typeof(self) weakSelf = self;
    __weak SPKNotificationSlot *weakSlot = slot;
    pill.onDidDismiss = ^{
        __strong typeof(weakSelf) self = weakSelf;
        SPKNotificationSlot *strongSlot = weakSlot;
        if (!self || !strongSlot)
            return;
        [strongSlot.timer invalidate];
        [self.visible removeObject:strongSlot];
        [self relayoutAnimated:YES];
        [self drainQueue];
        [self cleanupIfEmpty];
    };

    [host layoutIfNeeded];
    pill.alpha = 0.0;
    CGFloat entranceY = isBottom ? 24.0 : -24.0;
    pill.transform = CGAffineTransformConcat(CGAffineTransformMakeTranslation(0.0, entranceY), CGAffineTransformMakeScale(0.88, 0.88));
    anchor.constant = isBottom ? -[self offsetForIndex:self.visible.count - 1] : [self offsetForIndex:self.visible.count - 1];
    // Fast, so the final color shows at once.
    if (pill.instagramSkin) {
        [UIView animateWithDuration:kSPKNotificationInstagramFadeInDuration
                              delay:0
                            options:UIViewAnimationOptionCurveEaseOut
                         animations:^{
                             pill.alpha = 1.0;
                         }
                         completion:nil];
    }
    [UIView animateWithDuration:kSPKNotificationInsertDuration
                          delay:0
         usingSpringWithDamping:0.78
          initialSpringVelocity:0.85
                        options:UIViewAnimationOptionCurveEaseOut
                     animations:^{
                         if (!pill.instagramSkin)
                             pill.alpha = 1.0;
                         pill.transform = CGAffineTransformIdentity;
                         [self relayoutAnimated:NO];
                     }
                     completion:nil];

    if (!progress)
        [slot restartDismissTimer];
}

- (SPKNotificationSlot *)slotForPill:(SPKNotificationPillView *)pill {
    for (SPKNotificationSlot *slot in self.visible) {
        if (slot.pill == pill)
            return slot;
    }
    return nil;
}

- (void)drainQueue {
    while (self.queue.count > 0) {
        NSUInteger visibleToasts = 0;
        for (SPKNotificationSlot *slot in self.visible) {
            if (!slot.progress)
                visibleToasts++;
        }
        if (visibleToasts >= kSPKNotificationMaxQueuedToasts)
            return;
        NSDictionary *next = self.queue.firstObject;
        [self.queue removeObjectAtIndex:0];
        [self notifyIdentifier:next[@"identifier"]
                         title:next[@"title"]
                      subtitle:next[@"subtitle"]
                  iconResource:next[@"icon"]
                          tone:[next[@"tone"] unsignedIntegerValue]
                 triggerHaptic:NO
                         onTap:next[@"onTap"]];
    }
}

- (void)notifyIdentifier:(NSString *)identifier
                   title:(NSString *)title
                subtitle:(NSString *)subtitle
            iconResource:(NSString *)iconResource
                    tone:(SPKNotificationTone)tone {
    [self notifyIdentifier:identifier title:title subtitle:subtitle iconResource:iconResource tone:tone triggerHaptic:YES onTap:nil];
}

- (void)notifyIdentifier:(NSString *)identifier
                   title:(NSString *)title
                subtitle:(NSString *)subtitle
            iconResource:(NSString *)iconResource
                    tone:(SPKNotificationTone)tone
           triggerHaptic:(BOOL)triggerHaptic
                   onTap:(void (^)(void))onTap {
    if (triggerHaptic) {
        SPKNotificationTriggerHaptic(identifier, tone);
    }
    if (!SPKNotificationIsEnabled(identifier))
        return;
    [self onMain:^{
        // The same message stays longer instead of showing twice.
        NSString *contentKey = [NSString stringWithFormat:@"%@\x1f%@\x1f%@\x1f%ld", identifier ?: @"", title ?: @"",
                                                          subtitle ?: @"", (long)tone];
        for (SPKNotificationSlot *slot in self.visible) {
            if (slot.progress || ![slot.contentKey isEqualToString:contentKey] || !slot.pill.superview || slot.pill.isDismissing)
                continue;
            [slot restartDismissTimer];
            [slot.pill animateIconPulse];
            if (onTap)
                slot.pill.onTapWhenCompleted = onTap;
            return;
        }
        for (NSDictionary *queued in self.queue) {
            if ([queued[@"contentKey"] isEqualToString:contentKey])
                return;
        }
        NSUInteger visibleToasts = 0;
        for (SPKNotificationSlot *slot in self.visible) {
            if (!slot.progress)
                visibleToasts++;
        }
        if (visibleToasts >= kSPKNotificationMaxQueuedToasts) {
            NSMutableDictionary *queued = [@{
                @"identifier" : identifier ?: @"",
                @"title" : title ?: @"",
                @"subtitle" : subtitle ?: @"",
                @"icon" : SPKNotificationIconResourceForTone(iconResource, tone) ?: @"",
                @"tone" : @(tone),
                @"contentKey" : contentKey,
            } mutableCopy];
            if (onTap)
                queued[@"onTap"] = [onTap copy];
            [self.queue addObject:queued];
            return;
        }
        // Already in the settings: nothing to open.
        BOOL suppressSeenListTap = SPKManualSeenSettingsUIVisible();
        // This message also opens its list.
        BOOL offersListTap = (tone == SPKNotificationToneSuccess ||
                              [identifier isEqualToString:kSPKNotificationDirectHiddenChat]) &&
                             !suppressSeenListTap;
        NSString *resolvedSubtitle = subtitle;
        if (offersListTap) {
            if ([identifier isEqualToString:kSPKNotificationStorySeenUserRule] ||
                [identifier isEqualToString:kSPKNotificationProfileStorySeenUserRule]) {
                BOOL manualSeenEnabled = SPKStoryManualSeenEnabled();
                resolvedSubtitle = [NSString stringWithFormat:@"Tap to open %@", manualSeenEnabled ? @"excluded list" : @"included list"];
            } else if ([identifier isEqualToString:kSPKNotificationDirectThreadSeenRule] ||
                       [identifier isEqualToString:kSPKNotificationProfileMessagesSeenUserRule]) {
                BOOL manualSeenEnabled = [SPKUtils getBoolPref:@"msgs_manual_seen"];
                resolvedSubtitle = [NSString stringWithFormat:@"Tap to open %@", manualSeenEnabled ? @"excluded list" : @"included list"];
            } else if ([identifier isEqualToString:kSPKNotificationDirectHiddenChat]) {
                // Its own text comes first.
                if (resolvedSubtitle.length == 0)
                    resolvedSubtitle = @"Tap to open hidden chats";
            } else if (SPKAutoSaveListViewControllerForRuleIdentifier(identifier)) {
                resolvedSubtitle = @"Tap to open auto-save list";
            }
        }

        NSString *resolvedIconResource = SPKNotificationIconResourceForTone(iconResource, tone);
        UIImage *icon = SPKNotificationIconNamed(resolvedIconResource, SPKNotificationUsesInstagramStyle());
        SPKNotificationPillView *pill = [SPKNotificationPillView toastPillWithTitle:title subtitle:resolvedSubtitle icon:icon tone:tone];

        if (offersListTap) {
            if ([identifier isEqualToString:kSPKNotificationStorySeenUserRule] ||
                [identifier isEqualToString:kSPKNotificationProfileStorySeenUserRule]) {
                pill.onTapWhenCompleted = ^{
                    [SPKUtils presentViewControllerInSheet:SPKStoryManualSeenListViewController() revealKey:@"list.story_manual_seen"];
                };
            } else if ([identifier isEqualToString:kSPKNotificationDirectThreadSeenRule] ||
                       [identifier isEqualToString:kSPKNotificationProfileMessagesSeenUserRule]) {
                pill.onTapWhenCompleted = ^{
                    [SPKUtils presentViewControllerInSheet:SPKDirectManualSeenListViewController() revealKey:@"list.direct_manual_seen"];
                };
            } else if ([identifier isEqualToString:kSPKNotificationDirectHiddenChat]) {
                pill.onTapWhenCompleted = ^{
                    [SPKUtils presentViewControllerInSheet:SPKDirectHiddenChatsListViewController() revealKey:@"list.direct_hidden_chats"];
                };
            } else if (SPKAutoSaveListViewControllerForRuleIdentifier(identifier)) {
                pill.onTapWhenCompleted = ^{
                    // Found at the tap, since the mode can have changed.
                    UIViewController *list = SPKAutoSaveListViewControllerForRuleIdentifier(identifier);
                    if (list)
                        [SPKUtils presentViewControllerInSheet:list revealKey:[@"list." stringByAppendingString:identifier]];
                };
            }
        }
        // A given action comes first.
        if (onTap)
            pill.onTapWhenCompleted = onTap;

        [self insertPill:pill identifier:identifier progress:NO];
        [self slotForPill:pill].contentKey = contentKey;
    }];
}

// Changes can come fast, so they all use the same banner.
- (void)notifySettingChange:(NSString *)title subtitle:(NSString *)subtitle icon:(UIImage *)icon {
    if (!SPKNotificationIsEnabled(kSPKNotificationSettingChange))
        return;
    SPKNotificationTriggerHaptic(kSPKNotificationSettingChange, SPKNotificationToneInfo);
    for (SPKNotificationSlot *slot in self.visible) {
        if (![slot.identifier isEqualToString:kSPKNotificationSettingChange] || !slot.pill.superview || slot.pill.isDismissing)
            continue;
        [slot.pill configureForToastModeWithTitle:title subtitle:subtitle icon:icon tone:SPKNotificationToneInfo];
        [slot restartDismissTimer];
        [self relayoutAnimated:YES];
        return;
    }
    SPKNotificationPillView *pill = [SPKNotificationPillView toastPillWithTitle:title subtitle:subtitle icon:icon tone:SPKNotificationToneInfo];
    [self insertPill:pill identifier:kSPKNotificationSettingChange progress:NO];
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
    dispatch_block_t dismiss = ^{
        SPKNotificationPillView *pill = self.transientProgressPill;
        self.transientProgressPill = nil;
        self.departingTransientPill = pill;
        if (pill && pill.superview)
            [pill dismiss];
    };
    if (NSThread.isMainThread)
        dismiss();
    else
        dispatch_async(dispatch_get_main_queue(), dismiss);
}

- (SPKNotificationPillView *)beginUnmanagedProgressWithTitle:(NSString *)title
                                                    onCancel:(void (^)(void))onCancel
                                                   transient:(BOOL)transient {
    __block SPKNotificationPillView *pill = nil;
    dispatch_block_t create = ^{
        for (SPKNotificationSlot *slot in self.visible) {
            // This one is closing: a new one is made.
            if (slot.pill && slot.pill == self.departingTransientPill)
                continue;
            if (slot.progress && slot.pill && slot.pill.superview && !slot.pill.isDismissing) {
                pill = slot.pill;
                // It shows progress again.
                [slot cancelDismissTimer];
                if (title.length > 0) {
                    [pill updateProgressTitle:title subtitle:nil];
                }
                if (onCancel) {
                    pill.onCancel = onCancel;
                }
                pill.cancellable = YES;
                // It now belongs to the download.
                self.transientProgressPill = nil;
                return;
            }
        }
        pill = [SPKNotificationPillView progressPill];
        [pill updateProgressTitle:title ?: @"Downloading..." subtitle:nil];
        pill.onCancel = onCancel;
        __weak SPKNotificationPillView *weakPillRef = pill;
        pill.onTonePresented = ^(SPKNotificationTone tone) {
            if (![SPKUtils getBoolPref:@"general_disable_haptics"]) {
                UINotificationFeedbackGenerator *haptic = [[UINotificationFeedbackGenerator alloc] init];
                if (tone == SPKNotificationToneError)
                    [haptic notificationOccurred:UINotificationFeedbackTypeError];
                else if (tone == SPKNotificationToneSuccess)
                    [haptic notificationOccurred:UINotificationFeedbackTypeSuccess];
                else
                    [haptic notificationOccurred:UINotificationFeedbackTypeWarning];
            }
            // Closes at the end.
            SPKNotificationPillView *p = weakPillRef;
            if (p)
                [[self slotForPill:p] restartDismissTimer];
        };
        pill.onReturnedToProgress = ^{
            SPKNotificationPillView *p = weakPillRef;
            if (p)
                [[self slotForPill:p] cancelDismissTimer];
        };
        self.transientProgressPill = transient ? pill : nil;
        // No percentage for this.
        if (transient)
            [pill setProgressIndeterminate:YES];
        [self insertPill:pill identifier:@"download_queue_aggregate" progress:YES];
    };
    if (NSThread.isMainThread)
        create();
    else
        dispatch_sync(dispatch_get_main_queue(), create);
    return pill;
}

@end

void SPKNotify(NSString *identifier,
               NSString *title,
               NSString *subtitle,
               NSString *iconResource,
               SPKNotificationTone tone) {
    [[SPKNotificationCenter shared] notifyIdentifier:identifier title:title subtitle:subtitle iconResource:iconResource tone:tone];
}

void SPKNotifyTappable(NSString *identifier,
                       NSString *title,
                       NSString *subtitle,
                       NSString *iconResource,
                       SPKNotificationTone tone,
                       void (^onTap)(void)) {
    [[SPKNotificationCenter shared] notifyIdentifier:identifier title:title subtitle:subtitle iconResource:iconResource tone:tone triggerHaptic:YES onTap:onTap];
}

void SPKNotifySettingChange(NSString *title, NSString *subtitle, UIImage *icon) {
    [[SPKNotificationCenter shared] notifySettingChange:title subtitle:subtitle icon:icon];
}

SPKNotificationPillView *SPKNotifyProgress(NSString *identifier, NSString *title, void (^onCancel)(void)) {
    return [[SPKNotificationCenter shared] beginProgressForIdentifier:identifier title:title onCancel:onCancel];
}
