#import "SPKCore.h"

#import "../Shared/Navigation/SPKTabConfiguration.h"
#import "../Shared/Navigation/SPKTabHold.h"
#import "../Shared/UI/SPKNotificationCenter.h"
#import "../Tweak.h"
#import "../Utils.h"
#import "SPKStartupHooks.h"

static NSDictionary *SPKBootstrapDefaults(void) {
    return @{
        @"tools_flex_app_launch" : @(NO),
        @"tools_flex_app_start" : @(NO),
        @"tools_flex_instagram" : @(NO),
        @"interface_disable_liquid_glass" : @(NO),
        // Read in %ctor, before any account session exists. Empty font = the default face.
        @"interface_custom_font" : @"",
        @"interface_oled_dark_mode" : @(NO),
        @"interface_oled_black_glass" : @(NO),
        @"reels_hide_viewer_comment_bar" : @(NO),
        @"stories_hide_recent_highlights" : @(NO),
        @"stories_hide_suggested_accounts" : @(NO),
        @"general_no_recent_searches" : @(NO),
        @"interface_liquid_glass_tabbar_mode" : @"default",
        @"interface_scroll_edge_style" : @"soft",
        @"interface_nav_order" : @"default",
        @"interface_custom_tab_order" : @[ @"feed", @"clips", @"direct", @"search", @"profile" ],
        @"interface_saved_tab_carrier" : @"none",
        @"interface_swipe_tabs" : @"default",
        @"interface_launch_tab" : @"default",
        @"interface_hide_feed_tab" : @(NO),
        @"interface_hide_reels_tab" : @(NO),
        @"interface_hide_msgs_tab" : @(NO),
        @"interface_hide_explore_tab" : @(NO),
        @"interface_hide_create_tab" : @(NO),
        @"interface_hide_profile_tab" : @(NO),
        @"interface_hide_tab_bar_in_messages_only" : @(NO),
        @"interface_hold_feed_tab" : @"instagram",
        @"interface_hold_reels_tab" : @"instagram",
        @"interface_hold_msgs_tab" : @"gallery",
        @"interface_hold_create_tab" : @"gallery",
        @"interface_hold_explore_tab" : @"link",
        @"interface_hold_profile_tab" : @"instagram",
        @"interface_open_clipboard_username" : @(NO),
        @"tools_shortcut_haptics" : @(YES),
        @"tools_open_settings_on_launch" : @(NO),
        @"tools_disable_all" : @(NO),
#if SPK_DEV
#endif
        @"app_safe_startup" : @(NO),
        // Ads are kept out from the first load, so these are read before the rest is registered.
        @"general_hide_ads_stories" : @(YES),
        @"general_hide_ads_feed" : @(YES),
        @"general_hide_ads_reels" : @(YES),
        @"general_hide_ads_explore" : @(YES),
        @"feed_mode" : @"default",
    };
}

static NSDictionary *SPKFeatureDefaults(void) {
    NSMutableDictionary *defaults = [@{
        @"general_copy_text" : @(NO),
        @"general_shown_before_invisible" : @[],
        @"stories_detailed_color_picker" : @(NO),
        @"msgs_disable_screenshot_detection" : @(YES),
#if SPK_DEV
        @"tools_hide_testflight_popup" : @(YES),
#endif
        @"tools_fix_duplicate_notifications" : @(NO),
        @"general_hold_send_copy_link" : @(YES),
        @"stories_mark_seen_on_like" : @(NO),
        @"stories_mark_seen_on_reply" : @(NO),
        @"stories_advance_on_like_seen" : @(NO),
        @"stories_advance_on_reply_seen" : @(NO),
        @"msgs_confirm_refresh" : @(NO),
        @"msgs_hide_audio_call_btn" : @(NO),
        @"msgs_hide_video_call_btn" : @(NO),
        @"msgs_hide_flag_btn" : @(NO),
        @"msgs_advance_visual_on_seen" : @(NO),
        @"msgs_stop_visual_auto_advance" : @(NO),
        @"feed_confirm_post_like" : @(NO),
        @"feed_confirm_double_tap_like" : @(NO),
        @"general_comments_confirm_like" : @(NO),
        @"msgs_confirm_double_tap" : @(NO),
        @"msgs_confirm_reaction" : @(NO),
        @"msgs_confirm_reel_send_to_thread" : @(NO),
        @"stories_confirm_like" : @(NO),
        @"reels_confirm_like" : @(NO),
        @"msgs_confirm_voice_msg" : @(NO),
        @"general_confirm_create_group" : @(NO),
        @"general_confirm_send" : @(NO),
        @"general_share_sheet_pins" : @(NO),
        @"general_share_sheet_pinned" : @[],
        @"general_confirm_open_link" : @(NO),
        @"profile_full_res_photo" : @(NO),
        @"msgs_keep_deleted" : @(NO),
        @"msgs_deleted_log" : @(NO),
        @"msgs_deleted_log_reactions" : @(NO),
        @"msgs_deleted_log_respect_seen_list" : @(NO),
        @"profile_photo_zoom" : @(NO),
        @"profile_exact_follower_count" : @(NO),
        @"profile_follow_indicator" : @(NO),
        // The two follow indicator keys have no default here: FollowIndicator.x reads the older
        // on/off key when they are missing.
        @"profile_analyzer_track_visits" : @(NO),
        @"profile_analyzer_auto_refresh_hours" : @(0),
        // Destinations the header button can open. Without these it has none,
        // and hides itself.
        @"feed_action_btn" : @(YES),
        @"feed_action_btn_default_action" : @"none",
        @"general_action_btn_default_menu_icon" : @"action",
        @"action_button_sparkle_menu" : @(YES),
        @"reels_action_btn" : @(YES),
        @"reels_action_btn_default_action" : @"none",
        @"stories_action_btn" : @(YES),
        @"stories_action_btn_default_action" : @"none",
        @"stories_audio_toggle" : @(NO),
        @"msgs_action_btn" : @(YES),
        @"msgs_action_btn_chat_media" : @(NO),
        @"msgs_action_btn_default_action" : @"none",
        @"profile_action_btn" : @(YES),
        @"profile_action_btn_default_action" : @"none",
        @"feed_long_press_expand" : @(NO),
        @"feed_expanded_vid_start_muted" : @(NO),
        @"general_preview_show_metadata" : @(YES),
        @"general_action_btn_show_date" : @(NO),
        @"gallery_preview_show_metadata" : @(YES),
        @"stories_allow_video_sticker" : @(NO),
        @"stories_gallery_upload_sticker" : @(NO),
        @"stories_hide_join_trending" : @(NO),
        @"stories_mentions_btn" : @(NO),
        @"stories_unlock_preview" : @(NO),
        @"stories_hide_ig_plus_button" : @(NO),
        @"stories_search_viewer_list" : @(NO),
        @"stories_starred_viewers" : @[],
        @"stories_auto_save" : @(NO),
        @"stories_auto_save_filter_mode" : @"all",
        @"msgs_auto_save" : @(NO),
        @"msgs_unlock_preview" : @(NO),
        @"msgs_hidden_chats" : @(NO),
        @"msgs_hidden_chats_list" : @[],
        @"msgs_hidden_chats_reveal_reset" : @"leave_inbox",
        @"msgs_hidden_chats_mute_notifications" : @(YES),
        @"msgs_hidden_chats_exclude_badge" : @(YES),
        @"msgs_hidden_chats_hide_in_share_sheet" : @(YES),
        @"msgs_auto_save_filter_mode" : @"all",
        @"instants_auto_save" : @(NO),
        @"instants_auto_save_filter_mode" : @"all",
        @"downloads_autosave_destination" : @"gallery",
        @"downloads_autosave_video_quality" : @"high_ignore_dash",
        @"downloads_autosave_photo_quality" : @"high",
        @"downloads_autosave_keep_history" : @(NO),
        @"feed_disable_appicon_gesture" : @(NO),
        @"reels_tap_control" : @"default",
        @"instants_disable_creation" : @(NO),
        @"instants_confirm_capture" : @(NO),
        @"instants_disable_camera_control" : @(NO),
        @"instants_skip_camera_after_viewing" : @(NO),
        @"instants_action_btn" : @(YES),
        @"instants_action_btn_default_action" : @"none",
        @"instants_allow_screenshot" : @(NO),
        @"instants_confirm_reaction" : @(NO),
        @"instants_hide_inbox_entry" : @(YES),
        @"instants_camera_btn" : @(YES),
        @"msgs_disable_vanish_swipe_up" : @(NO),
        @"msgs_hide_vanish_screenshot" : @(NO),
        @"reels_disable_auto_unmute" : @(NO),
        @"reels_hold_to_pause" : @(NO),
        @"reels_doom_scroll_limit" : @(1),
        @"feed_disable_bg_refresh" : @(NO),
        @"feed_save_on_like" : @(NO),
        @"general_cache_auto_clear" : @"never",
        @"downloads_enhanced_media_resolution" : @(YES),
        @"downloads_fetch_4k_images" : @(NO),
        @"downloads_detect_duplicates" : @(YES),
        @"downloads_max_concurrent" : @(2),
        @"downloads_history_limit" : @(100),
        @"downloads_photos_album_enabled" : @(NO),
        @"downloads_photos_album" : @"PrimeGram",
        @"general_hide_ads_feed" : @(YES),
        @"general_hide_ads_stories" : @(YES),
        @"general_hide_ads_reels" : @(YES),
        @"general_hide_ads_explore" : @(YES),
        @"general_comments_swipe_close_direction" : @"both",
        @"general_comments_swipe_close_fully" : @(YES),
        @"general_comments_copy_text" : @(YES),
        @"general_comments_media_actions" : @(YES),
        @"general_comments_hide_shopping" : @(NO),
        @"general_comments_hide_gifts_button" : @(NO),
        @"general_comments_hide_emoji_bar" : @(NO),
        @"general_comments_gallery_upload" : @(NO),
        @"feed_comments_sort_menu" : @(NO),
        @"feed_comments_sort_mode" : @"default",
        @"general_hide_reels_shopping_cta" : @(NO),
        @"general_hide_meta_ai_msgs" : @(NO),
        @"general_hide_meta_ai_explore" : @(NO),
        @"general_hide_meta_ai_comments" : @(NO),
        @"general_hide_meta_ai_creation" : @(NO),
        @"general_hide_meta_ai_global" : @(NO),
        @"general_hide_muse_share_sheet" : @(NO),
        @"general_hide_muse_profile_button" : @(NO),
        @"general_hide_suggested_users_feed" : @(NO),
        @"general_hide_suggested_users_reels" : @(NO),
        @"general_hide_suggested_users_msgs" : @(NO),
        @"general_hide_suggested_users_search" : @(NO),
        @"general_hide_suggested_users_profile" : @(NO),
        @"general_hide_suggested_users_activity" : @(NO),
        @"general_hide_suggested_users_follow_lists" : @(NO),
        @"general_hide_suggested_users_subscriptions" : @(NO),
        @"reels_hide_like_count" : @(NO),
        @"reels_hide_comment_count" : @(NO),
        @"reels_hide_repost_count" : @(NO),
        @"reels_hide_reshare_count" : @(NO),
        @"reels_hide_save_count" : @(NO),
        @"downloads_video_quality" : @"always_ask",
        @"downloads_photo_quality" : @"high",
        @"downloads_adv_encoding" : @(NO),
        @"downloads_encoding_speed" : @"medium",
        @"downloads_encoding_vid_codec" : @"libx264",
        @"downloads_encoding_preset" : @"medium",
        @"downloads_encoding_h264_profile" : @"high",
        @"downloads_encoding_h264_level" : @"auto",
        @"downloads_encoding_crf" : @"",
        @"downloads_encoding_vid_bitrate_kbps" : @"",
        @"downloads_encoding_max_resolution" : @"original",
        @"downloads_encoding_audio_bitrate_kbps" : @"128",
        @"downloads_encoding_audio_channels" : @"original",
        @"downloads_audio_enabled" : @(YES),
        @"downloads_audio_page_button" : @(YES),
        @"downloads_audio_page_default_action" : @"none",
        @"msgs_download_audio_messages" : @(NO),
        @"msgs_download_notes_audio" : @(NO),
        @"msgs_copy_note_text" : @(YES),
        @"msgs_fake_location" : @(NO),
        @"msgs_fake_location_map_button" : @(NO),
        @"msgs_upload_audio_messages" : @(NO),
        @"msgs_audio_upload_trim" : @(NO),
        @"msgs_upload_gallery_media" : @(NO),
        @"msgs_gif_title" : @(NO),
        @"msgs_send_files" : @(NO),
        @"msgs_send_hd" : @(NO),
        @"msgs_send_silently" : @(NO),
        @"msgs_save_gifs" : @(NO),
        @"msgs_hide_muted_icon" : @(NO),
        @"msgs_unsent_background_notification" : @(NO),
        @"msgs_presence_notifications" : @(NO),
        @"msgs_presence_notify_online" : @(YES),
        @"msgs_presence_notify_offline" : @(NO),
        @"msgs_presence_notify_typing" : @(NO),
        @"msgs_presence_notify_read" : @(YES),
        @"msgs_presence_background_notification" : @(YES),
        @"msgs_presence_accurate_status" : @(NO),
        @"msgs_presence_refresh_interval" : @(20),
        @"feed_disable_home_refresh" : @(NO),
        @"reels_disable_tab_refresh" : @(NO),
        @"reels_auto_scroll_default" : @"default",
        @"stories_stop_auto_advance" : @(NO),
        @"stories_advance_on_manual_seen" : @(NO),
        @"msgs_seen_on_send" : @(NO),
        @"msgs_seen_on_reply" : @(NO),
        @"msgs_seen_on_reaction" : @(NO),
        @"msgs_seen_on_typing" : @(NO),
        @"msgs_seen_button_position" : @"top",
        @"msgs_last_active_format" : @"off",
        @"feed_confirm_repost" : @(NO),
        @"reels_confirm_repost" : @(NO),
        @"feed_hide_repost_btn" : @(NO),
        @"reels_hide_repost_btn" : @(NO),
        @"reels_hide_visual_search_btn" : @(NO),
        @"stories_poll_vote_counts" : @(NO),
        @"stories_exact_time" : @(NO),
        @"gallery_show_favorites_top" : @(NO),
        @"gallery_flat_browsing" : @(NO),
        @"gallery_hidden_sources" : @[],
        @"gallery_filter_current_account" : @(NO),
        @"general_per_account_settings" : @(NO),
        @"trim_gallery_prompt_replace" : @(YES),
        @"general_strip_share_link_tracking" : @(YES),
        @"general_hide_create_group" : @(NO),
        @"interface_hide_ui_on_capture" : @(NO),
        @"interface_swipe_up_accounts" : @(NO),
        @"notifs_ig_hide_sender" : @(NO),
        @"notifs_ig_hide_text" : @(NO),
        @"notifs_ig_mute_sound" : @(NO),
        @"feed_disable_autoplay" : @(NO),
        @"reels_stop_looping" : @(NO),
        @"reels_show_repost_date" : @(NO),
        @"stories_hide_audio_unavailable_toast" : @(NO),
        @"stories_mentions_count_badge" : @(YES),
        @"interface_explore_square_grid" : @(NO),
        @"profile_square_grid" : @(NO),
        @"general_comments_gif_title" : @(NO),
        @"stories_manual_seen_mode" : @"off",
        @"stories_manual_seen_keep_local" : @(NO),
        @"stories_confirm_mark_seen" : @(NO),
        @"reels_playback_controls" : @(NO),
        @"reels_playback_saved_speed" : @(1.0),
        @"reels_playback_speed_scope" : @"session",
        @"stories_playback_controls" : @(NO),
        @"stories_playback_saved_speed" : @(1.0),
        @"stories_playback_speed_scope" : @"session",
        @"instants_manual_seen" : @(NO),
        @"instants_advance_on_manual_seen" : @(NO),
        @"instants_hide_in_inbox" : @(NO),
        @"general_tappable_text_links" : @(NO),
        @"general_link_opening_mode" : @"default",
        @"general_preview_live_text" : @(YES),
        @"general_preview_allow_pip" : @(NO),
        @"downloads_background" : @(YES),
        @"downloads_background_notification" : @(NO),
    } mutableCopy];

    [defaults addEntriesFromDictionary:SPKNotificationDefaultPreferences()];

    return defaults;
}

/// Moves the older switch for Instants uploads to the camera button that replaced it, for each
/// account.
static void SPKCoreMigrateInstantsCameraButtonPreference(void) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    static NSString *const migratedKey = @"instants_camera_btn_migrated";
    if ([defaults boolForKey:migratedKey])
        return;

    NSString *legacyKey = @"instants_upload_from_gallery";
    NSString *newKey = @"instants_camera_btn";
    for (NSString *key in [defaults dictionaryRepresentation].allKeys) {
        if (![key isEqualToString:legacyKey] && ![key hasSuffix:[@"_" stringByAppendingString:legacyKey]])
            continue;
        id value = [defaults objectForKey:key];
        if (value != nil) {
            NSString *target = [[key substringToIndex:key.length - legacyKey.length] stringByAppendingString:newKey];
            if ([defaults objectForKey:target] == nil)
                [defaults setObject:value forKey:target];
        }
        [defaults removeObjectForKey:key];
    }

    [defaults setBool:YES forKey:migratedKey];
}

// Instagram's own promotions have their own switch. An account that hid suggested threads
// starts with it on.
static void SPKCoreMigrateMetaPromotionsPreference(void) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    static NSString *const migratedKey = @"feed_hide_meta_promotions_migrated";
    if ([defaults boolForKey:migratedKey])
        return;

    NSString *legacyKey = @"feed_hide_suggested_threads";
    NSString *newKey = @"feed_hide_meta_promotions";
    for (NSString *key in [defaults dictionaryRepresentation].allKeys) {
        if (![key isEqualToString:legacyKey] && ![key hasSuffix:[@"_" stringByAppendingString:legacyKey]])
            continue;
        if ([defaults boolForKey:key])
            [defaults setBool:YES forKey:[[key substringToIndex:key.length - legacyKey.length] stringByAppendingString:newKey]];
    }

    [defaults setBool:YES forKey:migratedKey];
}

// Story views has three values: a switch that was on becomes the eye button.
static void SPKCoreMigrateStoryManualSeenMode(void) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    static NSString *const migratedKey = @"stories_manual_seen_mode_migrated";
    if ([defaults boolForKey:migratedKey])
        return;

    NSString *legacyKey = @"stories_manual_seen";
    NSString *newKey = @"stories_manual_seen_mode";
    for (NSString *key in [defaults dictionaryRepresentation].allKeys) {
        if (![key isEqualToString:legacyKey] && ![key hasSuffix:[@"_" stringByAppendingString:legacyKey]])
            continue;
        id value = [defaults objectForKey:key];
        if ([value respondsToSelector:@selector(boolValue)]) {
            NSString *target = [[key substringToIndex:key.length - legacyKey.length] stringByAppendingString:newKey];
            [defaults setObject:([value boolValue] ? @"tap" : @"off") forKey:target];
        }
        [defaults removeObjectForKey:key];
    }

    [defaults setBool:YES forKey:migratedKey];
}

// Start Reels muted applies to every account: on for one account turns it on for all.
static void SPKCoreMigrateReelsStartMutedGlobal(void) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    static NSString *const migratedKey = @"reels_disable_auto_unmute_global_migrated";
    if ([defaults boolForKey:migratedKey])
        return;

    NSString *key = @"reels_disable_auto_unmute";
    for (NSString *candidate in [defaults dictionaryRepresentation].allKeys) {
        if (![candidate hasPrefix:@"u_"] || ![candidate hasSuffix:[@"_" stringByAppendingString:key]])
            continue;
        if ([defaults boolForKey:candidate])
            [defaults setBool:YES forKey:key];
        [defaults removeObjectForKey:candidate];
    }

    [defaults setBool:YES forKey:migratedKey];
}

// The scroll edge style is a menu: the older Progressive blur switch becomes the soft blur, or
// Instagram's own style when it was off.
static void SPKCoreMigrateScrollEdgeStyle(void) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSString *legacyKey = @"interface_progressive_blur";
    id value = [defaults objectForKey:legacyKey];
    if (!value)
        return;
    if ([value respondsToSelector:@selector(boolValue)])
        [defaults setObject:([value boolValue] ? @"soft" : @"off") forKey:@"interface_scroll_edge_style"];
    [defaults removeObjectForKey:legacyKey];
}

void SPKCoreRegisterBootstrapDefaults(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        [[NSUserDefaults standardUserDefaults] registerDefaults:SPKBootstrapDefaults()];
        SPKCoreMigrateScrollEdgeStyle();
        SPKMigrateTabConfigurationIfNeeded();
        SPKMigrateTabHoldIfNeeded();
    });
}

void SPKCoreRegisterDefaults(void) {
    SPKCoreRegisterBootstrapDefaults();

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        [[NSUserDefaults standardUserDefaults] registerDefaults:SPKFeatureDefaults()];
        SPKCoreMigrateInstantsCameraButtonPreference();
        SPKCoreMigrateMetaPromotionsPreference();
        SPKCoreMigrateStoryManualSeenMode();
        SPKCoreMigrateReelsStartMutedGlobal();
    });
}

// Every default value the tweak registers. Used when turning PrimeGram off sends each option
// back to its default.
NSDictionary<NSString *, id> *SPKCoreRegisteredDefaults(void) {
    static NSDictionary<NSString *, id> *snapshot;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSMutableDictionary *merged = [NSMutableDictionary dictionary];
        [merged addEntriesFromDictionary:SPKBootstrapDefaults()];
        [merged addEntriesFromDictionary:SPKFeatureDefaults()];
        snapshot = [merged copy];
    });
    return snapshot;
}

void SPKCoreInstallLaunchCriticalHooks(void) {
    SPKCoreRegisterBootstrapDefaults();
    SPKInstallLaunchCriticalHooks();
}

void SPKCoreInstallSurfaceHooks(SPKSurface surface) {
    SPKCoreRegisterDefaults();

    switch (surface) {
    case SPKSurfaceGeneralUI:
        SPKInstallGeneralUIHooksIfNeeded();
        break;
    case SPKSurfaceFeed:
        SPKInstallFeedSurfaceHooksIfNeeded();
        break;
    case SPKSurfaceStories:
        SPKInstallStorySurfaceHooksIfNeeded();
        break;
    case SPKSurfaceReels:
        SPKInstallReelsSurfaceHooksIfNeeded();
        break;
    case SPKSurfaceMessages:
        SPKInstallMessagesSurfaceHooksIfNeeded();
        break;
    case SPKSurfaceProfile:
        SPKInstallProfileSurfaceHooksIfNeeded();
        break;
    }
}

void SPKCoreShowSettingsIfNeeded(UIWindow *window) {
    SPKCoreRegisterDefaults();
    [SPKUtils showSettingsVC:window];
}

BOOL SPKCoreOnboardingPending(void) {
    // The key is written once, at the end of the welcome screen, and never cleared.
    return [[NSUserDefaults standardUserDefaults] objectForKey:@"app_first_run"] == nil;
}

BOOL SPKCoreWhatsNewPending(void) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    // A brand-new user sees onboarding, not What's New (onboarding stamps both).
    if ([defaults objectForKey:@"app_first_run"] == nil)
        return NO;
    // No value means the sheet has never been shown, so it is still pending.
    id lastSeen = [defaults objectForKey:@"app_last_whatsnew_version"];
    return ![lastSeen isKindOfClass:[NSString class]] || ![lastSeen isEqualToString:SPKVersionString];
}
