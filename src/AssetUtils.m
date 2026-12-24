#import "AssetUtils.h"

#import <math.h>
#import <objc/message.h>
#import <objc/runtime.h>

static NSString *const kSPKAssetFallbackSystemName = @"questionmark.square.dashed";

const CGFloat kSPKMenuIconPointSize = 22.0;
const CGFloat kSPKInstagramMenuIconPointSize = 24.0;

static UIImage *SPKAssetScaleImage(UIImage *image, CGFloat maxPointSize) {
    if (!image || maxPointSize <= 0) {
        return image;
    }

    CGFloat maxDimension = MAX(image.size.width, image.size.height);
    if (maxDimension <= maxPointSize + 0.01) {
        return image;
    }

    CGFloat ratio = maxPointSize / maxDimension;
    CGSize newSize = CGSizeMake(round(image.size.width * ratio), round(image.size.height * ratio));
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat defaultFormat];
    format.scale = image.scale;

    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:newSize format:format];
    UIImage *scaled = [renderer imageWithActions:^(UIGraphicsImageRendererContext *_Nonnull context) {
        [image drawInRect:CGRectMake(0, 0, newSize.width, newSize.height)];
    }];

    if (image.renderingMode != UIImageRenderingModeAutomatic) {
        scaled = [scaled imageWithRenderingMode:image.renderingMode];
    }

    return scaled;
}

static NSArray<NSNumber *> *SPKAssetCandidateSizes(CGFloat pointSize) {
    NSInteger rounded = (NSInteger)lround(MAX(pointSize, 0.0));
    NSMutableOrderedSet<NSNumber *> *sizes = [NSMutableOrderedSet orderedSet];
    if (rounded > 0) {
        [sizes addObject:@(rounded)];
    }
    for (NSNumber *value in @[ @24, @22, @20, @18, @16, @14, @12, @10, @32 ]) {
        [sizes addObject:value];
    }
    return sizes.array;
}

static NSString *SPKAssetNormalizeInternalName(NSString *name) {
    NSString *normalized = [[name ?: @"" stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
    while ([normalized containsString:@"__"]) {
        normalized = [normalized stringByReplacingOccurrencesOfString:@"__" withString:@"_"];
    }
    return normalized;
}

// Where Instagram keeps its icons, most of them in its shared framework.
static NSArray<NSBundle *> *SPKAssetBundles(void) {
    static NSArray<NSBundle *> *bundles;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSBundle *app = NSBundle.mainBundle;
        NSBundle *framework = [NSBundle bundleWithPath:[app.bundlePath stringByAppendingPathComponent:@"Frameworks/FBSharedFramework.framework"]];
        bundles = framework ? @[ framework, app ] : @[ app ];
    });
    return bundles;
}

// The Instagram icons behind each short name, best first.
static NSDictionary<NSString *, NSArray<NSString *> *> *SPKAssetIconNames(void) {
    static NSDictionary<NSString *, NSArray<NSString *> *> *names;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        names = @{
            @"action" : @[ @"ig_icon_stars_outline_24", @"ig_icon_flash_outline_24", @"ig_icon_flash_outline_20" ],
            @"ads" : @[ @"ig_icon_ads_outline_24" ],
            @"app" : @[ @"ig_icon_app_instagram_pano_outline_24", @"ig_icon_app_instagram_outline_24" ],
            @"arrow_up" : @[ @"ig_icon_arrow_up_outline_24" ],
            @"arrow_up_right" : @[ @"ig_icon_arrow_up_right_outline_24" ],
            @"arrow_down" : @[ @"ig_icon_arrow_down_outline_24" ],
            @"arrow_left" : @[ @"ig_icon_arrow_left_outline_24" ],
            @"arrow_right" : @[ @"ig_icon_arrow_right_outline_24" ],
            @"arrow_cw" : @[ @"ig_icon_arrow_cw_outline_24" ],
            @"arrow_ccw" : @[ @"ig_icon_arrow_ccw_outline_24" ],
            @"audio" : @[ @"ig_icon_audio_wave_outline_24" ],
            @"audio_filled" : @[ @"ig_icon_audio_wave_filled_16" ],
            @"audio_download" : @[ @"ig_icon_music_import_outline_24" ],
            @"audio_page" : @[ @"ig_icon_audio_page_prism_outline_24" ],
            @"audio_upload" : @[ @"ig_icon_audio_extract_outline_24" ],
            @"aura" : @[ @"ig_icon_aura_outline_24", @"ig_icon_circle_add_outline_24" ],
            @"autoplay_off" : @[ @"ig_icon_auto_play_off_outline_24" ],
            @"autoscroll" : @[ @"ig_icon_auto_scroll_outline_24" ],
            @"backspace" : @[ @"ig_icon_backspace_outline_24" ],
            @"beaker" : @[ @"ig_icon_beaker_outline_24" ],
            @"blend" : @[ @"ig_icon_blend_outline_24" ],
            @"calendar" : @[ @"ig_icon_calendar_outline_24" ],
            @"call" : @[ @"ig_icon_call_outline_24" ],
            @"caption" : @[ @"ig_icon_community_notes_outline_24" ],
            @"carousel" : @[ @"ig_icon_carousel_prism_outline_24", @"ig_icon_carousel_outline_24" ],
            @"carousel_filled" : @[ @"ig_icon_carousel_prism_filled_12", @"ig_icon_carousel_filled_12" ],
            @"check" : @[ @"ig_icon_check_outline_24" ],
            @"chevron_left" : @[ @"ig_icon_chevron_left_outline_24" ],
            @"chevron_right" : @[ @"ig_icon_chevron_right_filled_16", @"ig_icon_chevron_right_outline_16", @"ig_icon_chevron_right_filled_12", @"ig_icon_chevron_right_outline_12", @"ig_icon_chevron_right_filled_24", @"ig_icon_chevron_right_outline_24", @"ig_icon_chevron_right_outline_8", @"ig_icon_chevron_right_filled_2", @"ig_icon_chevron_right_outline_2", @"ig_icon_chevron_right_outline_44" ],
            @"chest" : @[ @"ig_icon_chest_outline_24" ],
            @"circle" : @[ @"ig_icon_circle_outline_24" ],
            @"circle_off" : @[ @"ig_icon_circle_block_pano_outline_24", @"ig_icon_circle_block_outline_24" ],
            @"circle_check" : @[ @"ig_icon_circle_check_outline_24" ],
            @"circle_check_filled" : @[ @"ig_icon_circle_check_filled_24" ],
            @"circle_xmark" : @[ @"ig_icon_circle_x_pano_outline_24", @"ig_icon_circle_x_outline_24" ],
            @"clock" : @[ @"ig_icon_clock_pano_outline_24", @"ig_icon_clock_outline_24" ],
            @"clock_filled" : @[ @"ig_icon_clock_filled_24" ],
            @"close" : @[ @"ig_icon_x_pano_outline_24", @"ig_icon_x_outline_24" ],
            @"cloud" : @[ @"ig_icon_app_icloud_outline_24" ],
            @"comment" : @[ @"ig_icon_comment_pano_outline_24", @"ig_icon_comment_outline_24" ],
            @"comment_filled" : @[ @"ig_icon_comment_filled_24" ],
            @"compass" : @[ @"ig_icon_compass_outline_24" ],
            @"copy" : @[ @"ig_icon_copy_prism_outline_24", @"ig_icon_copy_outline_24" ],
            @"copy_filled" : @[ @"ig_icon_copy_prism_filled_24", @"ig_icon_copy_filled_24" ],
            @"crop" : @[ @"ig_icon_crop_outline_24" ],
            @"document" : @[ @"ig_icon_document_prism_outline_24" ],
            @"download" : @[ @"ig_icon_download_outline_24" ],
            @"download_filled" : @[ @"ig_icon_download_filled_24" ],
            @"download_off" : @[ @"ig_icon_download_off_outline_24" ],
            @"download_reels" : @[ @"ig_icon_download_outline_44" ],
            @"duplicate" : @[ @"ig_icon_photo_dump_outline_24" ],
            @"edit" : @[ @"ig_icon_edit_outline_24" ],
            @"empty" : @[ @"ig_icon_circle_x_outline_96" ],
            @"error" : @[ @"ig_icon_error_outline_24" ],
            @"error_empty" : @[ @"ig_icon_error_outline_96" ],
            @"error_filled" : @[ @"ig_icon_error_filled_24" ],
            @"exit" : @[ @"ig_icon_exit_prism_outline_24" ],
            @"expand" : @[ @"ig_icon_fit_outline_24" ],
            @"explore_grid" : @[ @"ig_icon_photo_grid_outline_24" ],
            @"external_link" : @[ @"ig_icon_external_link_outline_24" ],
            @"eye" : @[ @"ig_icon_eye_outline_24" ],
            @"eye_off" : @[ @"ig_icon_eye_off_outline_24" ],
            @"eyedropper" : @[ @"ig_icon_eyedropper_outline_24" ],
            @"face_happy" : @[ @"ig_icon_face2_outline_24" ],
            @"face_sad" : @[ @"ig_icon_face4_outline_24" ],
            @"flag" : @[ @"ig_icon_flag_outline_24" ],
            @"feed" : @[ @"ig_icon_feeds_outline_24", @"ig_icon_photo_list_outline_24" ],
            @"feed_filled" : @[ @"ig_icon_feeds_filled_24" ],
            @"filter" : @[ @"ig_icon_align_center_outline_24", @"ig_icon_sliders_pano_outline_24", @"ig_icon_sliders_outline_24" ],
            @"folder" : @[ @"ig_icon_folder_prism_outline_24", @"ig_icon_folder_outline_24" ],
            @"folder_move" : @[ @"ig_icon_folder_arrow_right_prism_outline_24" ],
            @"gif" : @[ @"ig_icon_gif_outline_24" ],
            @"gif_filled" : @[ @"ig_icon_gif_filled_24" ],
            @"gift" : @[ @"ig_icon_gift_box_prism_outline_24" ],
            @"grid" : @[ @"ig_icon_collections_outline_24" ],
            @"grid_square" : @[ @"ig_icon_photo_grid_outline_24" ],
            @"group" : @[ @"ig_icon_group_outline_24" ],
            @"haptics" : @[ @"ig_icon_audio_crunchy_outline_24" ],
            @"hashtag" : @[ @"ig_icon_hashtag_outline_24" ],
            @"hd" : @[ @"ig_icon_hd_outline_24" ],
            @"hd_check_filled" : @[ @"ig_icon_hd_check_filled_24" ],
            @"heart" : @[ @"ig_icon_heart_pano_outline_24", @"ig_icon_heart_outline_24" ],
            @"heart_filled" : @[ @"ig_icon_heart_filled_24" ],
            @"highlights" : @[ @"ig_icon_story_highlight_pano_outline_24" ],
            @"history" : @[ @"ig_icon_history_pano_outline_24", @"ig_icon_history_outline_24" ],
            @"home" : @[ @"ig_icon_home_pano_prism_outline_24", @"ig_icon_home_prism_outline_24", @"ig_icon_home_outline_24" ],
            @"info" : @[ @"ig_icon_info_pano_outline_24", @"ig_icon_info_outline_24" ],
            @"info_filled" : @[ @"ig_icon_info_filled_16" ],
            @"interface" : @[ @"ig_icon_device_phone_prism_outline_24", @"ig_icon_device_phone_pano_outline_24" ],
            @"instants" : @[ @"ig_icon_app_instants_outline_24" ],
            @"instants_burst" : @[ @"ig_icon_app_instants_burst_filled_24" ],
            @"key" : @[ @"ig_icon_key_outline_24" ],
            @"keyboard" : @[ @"ig_icon_keyboard_prism_outline_24" ],
            @"left_right" : @[ @"ig_icon_replace_outline_24", @"ig_icon_replace_2_outline_24" ],
            @"link" : @[ @"ig_icon_link_outline_24" ],
            @"link_reels" : @[ @"ig_icon_link_outline_44" ],
            @"list" : @[ @"ig_icon_edit_list_outline_24" ],
            @"location" : @[ @"ig_icon_location_outline_24" ],
            @"location_add" : @[ @"ig_icon_location_add_outline_24", @"ig_icon_location_outline_24" ],
            @"location_filled" : @[ @"ig_icon_location_filled_24" ],
            @"lock" : @[ @"ig_icon_lock_prism_outline_24", @"ig_icon_lock_outline_24" ],
            @"lock_filled" : @[ @"ig_icon_lock_prism_filled_24", @"ig_icon_lock_filled_24" ],
            @"logs" : @[ @"ig_icon_document_lined_prism_outline_24" ],
            @"loop" : @[ @"ig_icon_boomerang_outline_24" ],
            @"map" : @[ @"ig_icon_map_outline_24", @"ig_icon_location_map_outline_24" ],
            @"map_pin" : @[ @"ig_icon_location_map_pano_outline_24", @"ig_icon_location_map_outline_24" ],
            @"media" : @[ @"ig_icon_collage_prism_outline_24", @"ig_icon_media_prism_outline_24", @"ig_icon_media_outline_24" ],
            @"media_empty" : @[ @"ig_icon_media_outline_96" ],
            @"mention" : @[ @"ig_icon_story_mention_pano_outline_24" ],
            @"message" : @[ @"ig_icon_app_whatsapp_chat_prism_outline_24" ],
            @"messages" : @[ @"ig_icon_direct_prism_outline_24", @"ig_icon_direct_outline_24" ],
            @"messages_empty" : @[ @"ig_icon_channels_outline_96" ],
            @"messages_filled" : @[ @"ig_icon_direct_prism_filled_24", @"ig_icon_direct_filled_24" ],
            @"messages_off" : @[ @"ig_icon_direct_off_prism_outline_24" ],
            @"mirror" : @[ @"ig_icon_mirror_outline_24" ],
            @"music_reels" : @[ @"ig_icon_music_outline_44" ],
            @"meta_ai" : @[ @"ig_icon_meta_ai_orbit_7_segment_outline_24", @"ig_icon_meta_gen_ai_outline_24" ],
            @"moon" : @[ @"ig_icon_moon_outline_24" ],
            @"moon_filled" : @[ @"ig_icon_moon_filled_24" ],
            @"muse" : @[ @"ig_icon_app_muse_symbol_outline_24", @"ig_icon_hatch_symbol_outline_24" ],
            @"more" : @[ @"ig_icon_more_horizontal_outline_24" ],
            @"notes" : @[ @"ig_icon_content_note_outline_24", @"ig_icon_content_note_add_outline_24" ],
            @"notification" : @[ @"ig_icon_alert_pano_outline_24", @"ig_icon_alert_outline_24" ],
            @"notification_off" : @[ @"ig_icon_alert_off_pano_outline_24", @"ig_icon_alert_off_outline_24" ],
            @"palette" : @[ @"ig_icon_palette_outline_24" ],
            @"parallel" : @[ @"ig_icon_pause_filled_24" ],
            @"pause" : @[ @"ig_icon_pause_filled_24" ],
            @"photo" : @[ @"ig_icon_photo_outline_24" ],
            @"photo_filled" : @[ @"ig_icon_photo_filled_24" ],
            @"photo_reels" : @[ @"ig_icon_photo_outline_44" ],
            @"photo_gallery" : @[ @"ig_icon_photo_gallery_outline_24" ],
            @"pin" : @[ @"ig_icon_pin_outline_24" ],
            @"pin_filled" : @[ @"ig_icon_pin_filled_24" ],
            @"pin_off" : @[ @"ig_icon_unpin_outline_24" ],
            @"pinch" : @[ @"ig_icon_fill_outline_24" ],
            @"play" : @[ @"ig_icon_play_prism_outline_24", @"ig_icon_play_outline_24" ],
            @"play_filled" : @[ @"ig_icon_play_prism_filled_24", @"ig_icon_play_filled_24" ],
            @"play_filled_32" : @[ @"ig_icon_play_prism_filled_32", @"ig_icon_play_filled_32" ],
            @"playback" : @[ @"ig_icon_speed_outline_24" ],
            @"plus" : @[ @"ig_icon_add_pano_outline_24", @"ig_icon_add_outline_24" ],
            @"poll" : @[ @"ig_icon_poll_outline_24" ],
            @"profile_analyzer" : @[ @"ig_icon_trending_up_bars_outline_24", @"ig_icon_reach_outline_24" ],
            @"promote_empty" : @[ @"ig_icon_promote_outline_96" ],
            @"reactions" : @[ @"ig_icon_reactions_outline_24" ],
            @"reels" : @[ @"ig_icon_reels_pano_prism_outline_24", @"ig_icon_reels_prism_outline_24", @"ig_icon_reels_pano_outline_24", @"ig_icon_reels_outline_24" ],
            @"reels_filled" : @[ @"ig_icon_reels_pano_prism_filled_24", @"ig_icon_reels_filled_24" ],
            // Instagram's tall reels glyph, used only while Instagram itself shows it.
            @"reels_tall" : @[ @"ig_icon_reels_tall_ufi_outline_24" ],
            @"reels_tall_filled" : @[ @"ig_icon_reels_tall_ufi_filled_24" ],
            @"reply" : @[ @"ig_icon_reply_outline_24" ],
            @"repost" : @[ @"ig_icon_reshare_pano_outline_24", @"ig_icon_reshare_outline_24" ],
            @"repost_reels" : @[ @"reshare-unshadowed_outline_44" ],
            @"rotate_right" : @[ @"ig_icon_arrow_bottom_right_bend_outline_24" ],
            @"save" : @[ @"ig_icon_save_prism_outline_24", @"ig_icon_save_pano_outline_24", @"ig_icon_save_outline_24" ],
            @"save_filled" : @[ @"ig_icon_save_prism_filled_24", @"ig_icon_save_pano_filled_24" ],
            @"search" : @[ @"ig_icon_search_pano_outline_24", @"ig_icon_search_outline_24" ],
            @"settings" : @[ @"ig_icon_settings_pano_outline_24", @"ig_icon_settings_outline_24" ],
            @"settings_menu": @[ @"ig_icon_menu_outline_24" ],
            @"settings_reels" : @[ @"ig_icon_settings_outline_44" ],
            @"share" : @[ @"ig_icon_share_pano_outline_24" ],
            @"share_reels" : @[ @"ig_icon_share_outline_44" ],
            @"shares" : @[ @"ig_icon_direct_prism_outline_16" ],
            @"shares_filled" : @[ @"ig_icon_direct_prism_filled_16" ],
            @"shopping_bag" : @[ @"ig_icon_shopping_bag_pano_outline_24" ],
            @"size_large" : @[ @"ig_icon_fit_outline_24" ],
            @"size_small" : @[ @"ig_icon_fill_outline_24" ],
            @"slider" : @[ @"ig_icon_sliders_pano_outline_24", @"ig_icon_sliders_outline_24" ],
            @"sort" : @[ @"ig_icon_sort_pano_outline_24" ],
            @"subtract" : @[ @"ig_icon_subtract_outline_24" ],
            @"sparkle_gallery" : @[ @"ig_icon_effect_page_prism_outline_24" ],
            @"sticker" : @[ @"ig_icon_sticker_prism_outline_24", @"ig_icon_sticker_pano_outline_24" ],
            @"sticker_filled" : @[ @"ig_icon_sticker_prism_filled_24", @"ig_icon_sticker_pano_filled_24" ],
            @"story" : @[ @"ig_icon_story_pano_outline_24", @"ig_icon_story_outline_24" ],
            @"story_filled" : @[ @"ig_icon_story_pano_filled_24" ],
            @"story_preview": @[ @"eye-off_Outline_24" ],
            @"star" : @[ @"ig_icon_star_pano_outline_24", @"ig_icon_star_outline_24" ],
            @"star_filled" : @[ @"ig_icon_star_pano_filled_24" ],
            @"tag" : @[ @"ig_icon_tag_pano_outline_24", @"ig_icon_tag_up_outline_24" ],
            @"text" : @[ @"ig_icon_text_outline_24" ],
            @"threads" : @[ @"ig_icon_app_threads_pano_outline_24", @"ig_icon_app_threads_outline_24" ],
            @"toolbox" : @[ @"ig_icon_toolbox_outline_24" ],
            @"trash" : @[ @"ig_icon_delete_outline_24" ],
            @"trim" : @[ @"ig_icon_app_edits_outline_24", @"ig_icon_edit_outline_24" ],
            @"trash_filled" : @[ @"ig_icon_delete_filled_24" ],
            @"trending" : @[ @"ig_icon_trending_up_outline_24" ],
            @"undo_circle" : @[ @"ig_icon_undo_circle_outline_24" ],
            @"undo_filled" : @[ @"ig_icon_undo_filled_16" ],
            @"unlock" : @[ @"ig_icon_unlock_prism_outline_24" ],
            @"unlock_filled" : @[ @"ig_icon_unlock_prism_filled_24" ],
            @"user" : @[ @"ig_icon_user_prism_outline_24", @"ig_icon_user_outline_24" ],
            @"user_check" : @[ @"ig_icon_user_following_prism_outline_24", @"ig_icon_user_following_outline_24" ],
            @"user_circle" : @[ @"ig_icon_user_circle_pano_prism_outline_24", @"ig_icon_user_circle_prism_outline_24", @"ig_icon_user_circle_pano_outline_24", @"ig_icon_user_circle_outline_24" ],
            @"user_circle_filled" : @[ @"ig_icon_user_circle_prism_filled_24", @"ig_icon_user_circle_filled_24" ],
            @"user_follow" : @[ @"ig_icon_user_follow_prism_outline_24", @"ig_icon_user_follow_outline_24" ],
            @"user_following" : @[ @"ig_icon_user_following_prism_outline_24", @"ig_icon_user_following_outline_24" ],
            @"user_request" : @[ @"ig_icon_user_requested_prism_outline_24", @"ig_icon_user_requested_outline_24" ],
            @"user_unfollow" : @[ @"ig_icon_user_unfollow_prism_outline_24", @"ig_icon_user_unfollow_outline_24" ],
            @"username" : @[ @"ig_icon_user_nickname_prism_outline_24", @"ig_icon_user_nickname_outline_24" ],
            @"users_empty": @[ @"ig_icon_users_prism_outline_96", @"ig_icon_users_outline_96" ],
            @"users" : @[ @"ig_icon_users_prism_outline_24" ],
            @"vanish" : @[ @"ig_icon_clock_dotted_outline_24" ],
            @"verified" : @[ @"ig_icon_verified_filled_12", @"ig_icon_verified_filled_16" ],
            @"video" : @[ @"ig_icon_video_chat_pano_outline_24", @"ig_icon_video_chat_outline_24" ],
            @"video_play" : @[ @"video-play-small", @"ig_icon_play_prism_outline_24", @"ig_icon_play_outline_24" ],
            @"video_pause" : @[ @"video-pause", @"ig_icon_pause_filled_24" ],
            @"video_filled" : @[ @"ig_icon_video_chat_pano_filled_24" ],
            @"view_once" : @[ @"ig_icon_view_once_pano_outline_24", @"ig_icon_view_once_outline_24" ],
            @"view_twice" : @[ @"ig_icon_view_twice_outline_24" ],
            @"visual_search" : @[ @"ig_icon_visual_search_pano_outline_24" ],
            @"voice" : @[ @"ig_icon_microphone_pano_outline_24", @"ig_icon_microphone_outline_24" ],
            @"voice_filled" : @[ @"ig_icon_microphone_filled_24" ],
            @"volume" : @[ @"ig_icon_volume_pano_outline_24", @"ig_icon_volume_outline_24" ],
            @"volume_none" : @[ @"ig_icon_volume_none_pano_outline_24" ],
            @"volume_off" : @[ @"ig_icon_volume_off_pano_outline_24", @"ig_icon_volume_off_outline_24" ],
            @"warning" : @[ @"ig_icon_warning_pano_outline_24", @"ig_icon_warning_outline_24" ],
            @"warning_filled" : @[ @"ig_icon_warning_pano_filled_24", @"ig_icon_warning_filled_24" ],
            @"web" : @[ @"globe_Outline_24", @"globe_outline_24" ],
            @"xmark" : @[ @"ig_icon_x_pano_outline_24" ],
            @"zoom" : @[ @"ig_icon_fullscreen_outline_24" ]
        };
    });
    return names;
}

// Some accounts have a taller reels icon in Instagram. The tweak's icons follow the same choice.
static BOOL SPKAssetInstagramShowsTallReelsIcon(void) {
    SEL shared = @selector(sharedConfig);
    SEL tall = @selector(isReelsTallIconEnabled);
    Class configClass = objc_getClass("IGDSLauncherConfig");
    if (![configClass respondsToSelector:shared] || ![configClass instancesRespondToSelector:tall])
        return NO;
    id config = ((id (*)(id, SEL))objc_msgSend)(configClass, shared);
    return config && ((BOOL (*)(id, SEL))objc_msgSend)(config, tall);
}

// The name used once the reels icon has been chosen.
static NSString *SPKAssetEffectiveInternalName(NSString *normalizedName) {
    BOOL outline = [normalizedName isEqualToString:@"reels"];
    if (!outline && ![normalizedName isEqualToString:@"reels_filled"]) {
        return normalizedName;
    }
    if (!SPKAssetInstagramShowsTallReelsIcon()) {
        return normalizedName;
    }
    return outline ? @"reels_tall" : @"reels_tall_filled";
}

// Icon names to try for a name that is not in the list above.
static NSArray<NSString *> *SPKAssetHeuristicCandidates(NSString *name, CGFloat pointSize) {
    NSString *normalized = SPKAssetNormalizeInternalName(name);
    if (normalized.length == 0) {
        return @[];
    }

    if ([normalized hasPrefix:@"ig_icon_"]) {
        return @[ normalized ];
    }

    NSString *baseName = normalized;
    NSString *variant = nil;
    if ([baseName hasSuffix:@"_filled"]) {
        baseName = [baseName substringToIndex:baseName.length - @"_filled".length];
        variant = @"filled";
    } else if ([baseName hasSuffix:@"_outline"]) {
        baseName = [baseName substringToIndex:baseName.length - @"_outline".length];
        variant = @"outline";
    }

    NSMutableOrderedSet<NSString *> *candidates = [NSMutableOrderedSet orderedSet];
    [candidates addObject:normalized];
    [candidates addObject:[NSString stringWithFormat:@"ig_icon_%@", normalized]];

    for (NSNumber *sizeValue in SPKAssetCandidateSizes(pointSize)) {
        NSInteger size = sizeValue.integerValue;
        if (variant.length > 0) {
            [candidates addObject:[NSString stringWithFormat:@"ig_icon_%@_%@_%ld", baseName, variant, (long)size]];
            [candidates addObject:[NSString stringWithFormat:@"ig_icon_%@_%ld", baseName, (long)size]];
        } else {
            [candidates addObject:[NSString stringWithFormat:@"ig_icon_%@_%ld", baseName, (long)size]];
            [candidates addObject:[NSString stringWithFormat:@"ig_icon_%@_outline_%ld", baseName, (long)size]];
            [candidates addObject:[NSString stringWithFormat:@"ig_icon_%@_filled_%ld", baseName, (long)size]];
        }
    }

    return candidates.array;
}

static UIImage *SPKAssetApplyRenderingMode(UIImage *image, UIImageRenderingMode renderingMode) {
    if (!image || renderingMode == UIImageRenderingModeAutomatic) {
        return image;
    }
    return [image imageWithRenderingMode:renderingMode];
}

static UIImage *SPKAssetFallbackImage(CGFloat pointSize, UIImageRenderingMode renderingMode) {
    UIImageConfiguration *configuration = nil;
    if (pointSize > 0) {
        configuration = [UIImageSymbolConfiguration configurationWithPointSize:pointSize];
    }

    UIImage *image = configuration
                         ? [UIImage systemImageNamed:kSPKAssetFallbackSystemName withConfiguration:configuration]
                         : [UIImage systemImageNamed:kSPKAssetFallbackSystemName];
    return SPKAssetApplyRenderingMode(image, renderingMode);
}

static UIImage *SPKAssetSystemSymbolImage(NSString *name, CGFloat pointSize, UIImageSymbolWeight weight, UIImageRenderingMode renderingMode) {
    if (name.length == 0) {
        return nil;
    }

    UIImageConfiguration *configuration = nil;
    if (pointSize > 0) {
        configuration = [UIImageSymbolConfiguration configurationWithPointSize:pointSize weight:weight];
    } else if (weight != UIImageSymbolWeightUnspecified) {
        configuration = [UIImageSymbolConfiguration configurationWithWeight:weight];
    }

    UIImage *image = configuration
                         ? [UIImage systemImageNamed:name withConfiguration:configuration]
                         : [UIImage systemImageNamed:name];
    return SPKAssetApplyRenderingMode(image, renderingMode);
}

// The first Instagram icon that exists for a name, at its own size.
static UIImage *SPKAssetFindIcon(NSString *normalizedName, CGFloat pointSize, NSString **foundName) {
    NSArray<NSString *> *candidates = [SPKAssetIconNames()[normalizedName] ?: @[] arrayByAddingObjectsFromArray:SPKAssetHeuristicCandidates(normalizedName, pointSize)];
    for (NSBundle *bundle in SPKAssetBundles()) {
        for (NSString *candidate in candidates) {
            UIImage *image = [UIImage imageNamed:candidate inBundle:bundle compatibleWithTraitCollection:nil];
            if (image) {
                if (foundName)
                    *foundName = candidate;
                return image;
            }
        }
    }
    return nil;
}

// Finding and resizing an icon is slow and lists ask for the same ones while scrolling, so
// results are kept, including the names that match no icon.
static NSCache<NSString *, id> *SPKAssetIconCache(void) {
    static NSCache<NSString *, id> *cache;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        cache = [[NSCache alloc] init];
        cache.countLimit = 512;
    });
    return cache;
}

static UIImage *SPKAssetLookupInstagramIcon(NSString *name, CGFloat pointSize, UIImageRenderingMode renderingMode) {
    NSString *normalizedName = SPKAssetEffectiveInternalName(SPKAssetNormalizeInternalName(name));
    if (normalizedName.length == 0)
        return nil;

    NSString *cacheKey = [NSString stringWithFormat:@"%@|%.2f|%ld", normalizedName, pointSize, (long)renderingMode];
    id image = [SPKAssetIconCache() objectForKey:cacheKey];
    if (!image) {
        UIImage *icon = SPKAssetFindIcon(normalizedName, pointSize, NULL);
        image = SPKAssetApplyRenderingMode(SPKAssetScaleImage(icon, pointSize), renderingMode) ?: (id)[NSNull null];
        [SPKAssetIconCache() setObject:image forKey:cacheKey];
    }
    return image == [NSNull null] ? nil : image;
}

@implementation SPKAssetUtils

+ (UIImage *)instagramIconNamed:(NSString *)name {
    return [self instagramIconNamed:name pointSize:0 renderingMode:UIImageRenderingModeAlwaysTemplate];
}

+ (UIImage *)instagramIconNamed:(NSString *)name pointSize:(CGFloat)pointSize {
    return [self instagramIconNamed:name pointSize:pointSize renderingMode:UIImageRenderingModeAlwaysTemplate];
}

+ (UIImage *)instagramIconNamed:(NSString *)name pointSize:(CGFloat)pointSize renderingMode:(UIImageRenderingMode)renderingMode {
    return SPKAssetLookupInstagramIcon(name, pointSize, renderingMode) ?: SPKAssetFallbackImage(pointSize, renderingMode);
}

+ (UIImage *)menuIconNamed:(NSString *)name {
    return [self menuIconNamed:name pointSize:kSPKMenuIconPointSize];
}

+ (UIImage *)menuIconNamed:(NSString *)name pointSize:(CGFloat)pointSize {
    // A size of 0 returns the icon untouched. iOS 16 menus show a redrawn icon as blank.
    UIImage *image = [self instagramIconNamed:name];
    return [self menuSizedIcon:image pointSize:pointSize];
}

+ (UIImage *)menuSizedIcon:(UIImage *)image {
    return [self menuSizedIcon:image pointSize:kSPKMenuIconPointSize];
}

+ (UIImage *)menuSizedIcon:(UIImage *)image pointSize:(CGFloat)pointSize {
    if (!image || pointSize <= 0.0) {
        return image;
    }

    // Marks the same pixels as denser, which makes the icon smaller without redrawing it.
    CGFloat maxDimension = MAX(image.size.width, image.size.height);
    CGImageRef cgImage = image.CGImage;
    if (cgImage && maxDimension > pointSize + 0.01) {
        CGFloat rescaled = image.scale * (maxDimension / pointSize);
        image = [[UIImage imageWithCGImage:cgImage
                                     scale:rescaled
                               orientation:image.imageOrientation]
                    imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    }
    return image;
}

+ (NSString *)resolvedInstagramIconNameForName:(NSString *)name {
    NSString *normalizedName = SPKAssetEffectiveInternalName(SPKAssetNormalizeInternalName(name));
    if (normalizedName.length == 0)
        return nil;

    NSString *cacheKey = [@"name|" stringByAppendingString:normalizedName];
    id resolved = [SPKAssetIconCache() objectForKey:cacheKey];
    if (!resolved) {
        NSString *found = nil;
        SPKAssetFindIcon(normalizedName, 24.0, &found);
        resolved = found ?: (id)[NSNull null];
        [SPKAssetIconCache() setObject:resolved forKey:cacheKey];
    }
    return resolved == [NSNull null] ? nil : resolved;
}

+ (UIImage *)resolvedImageNamed:(NSString *)name
                      pointSize:(CGFloat)pointSize
                         weight:(UIImageSymbolWeight)weight
                         source:(SPKResolvedImageSource)source
                  renderingMode:(UIImageRenderingMode)renderingMode {
    return [self resolvedImageNamed:name
                 fallbackSystemName:nil
                          pointSize:pointSize
                             weight:weight
                             source:source
                      renderingMode:renderingMode];
}

+ (UIImage *)resolvedImageNamed:(NSString *)name
             fallbackSystemName:(NSString *)fallbackSystemName
                      pointSize:(CGFloat)pointSize
                         weight:(UIImageSymbolWeight)weight
                         source:(SPKResolvedImageSource)source
                  renderingMode:(UIImageRenderingMode)renderingMode {
    if (name.length == 0 && fallbackSystemName.length == 0) {
        return nil;
    }

    UIImage *image = nil;

    switch (source) {
    case SPKResolvedImageSourceInstagramIcon:
        image = SPKAssetLookupInstagramIcon(name, pointSize, renderingMode);
        if (!image && fallbackSystemName.length > 0) {
            image = SPKAssetSystemSymbolImage(fallbackSystemName, pointSize, weight, renderingMode);
        }
        break;
    case SPKResolvedImageSourceSystemSymbol:
        image = SPKAssetSystemSymbolImage(name, pointSize, weight, renderingMode);
        if (!image && fallbackSystemName.length > 0) {
            image = SPKAssetSystemSymbolImage(fallbackSystemName, pointSize, weight, renderingMode);
        }
        break;
    case SPKResolvedImageSourceAutomatic:
    default: {
        BOOL shouldTryInstagramFirst = [name hasPrefix:@"ig_icon_"] || SPKAssetIconNames()[SPKAssetNormalizeInternalName(name)] != nil;
        if (shouldTryInstagramFirst) {
            image = SPKAssetLookupInstagramIcon(name, pointSize, renderingMode);
        }
        if (!image) {
            image = SPKAssetSystemSymbolImage(name, pointSize, weight, renderingMode);
        }
        if (!image && !shouldTryInstagramFirst) {
            image = SPKAssetLookupInstagramIcon(name, pointSize, renderingMode);
        }
        if (!image && fallbackSystemName.length > 0) {
            image = SPKAssetSystemSymbolImage(fallbackSystemName, pointSize, weight, renderingMode);
        }
        break;
    }
    }

    if (image) {
        return image;
    }
    if (fallbackSystemName.length > 0) {
        return SPKAssetFallbackImage(pointSize, renderingMode);
    }
    return nil;
}

@end
