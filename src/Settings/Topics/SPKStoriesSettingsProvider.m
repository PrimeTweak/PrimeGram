#import "SPKStoriesSettingsProvider.h"

#import "../../Features/Stories/StoryAudioToggle.h"
#import "../../Shared/ActionButton/SPKActionButtonConfiguration.h"
#import "../../Utils.h"
#import "../SPKToggleMenu.h"
#import "../SPKTopicSettingsSupport.h"

static NSString *const kSPKStoriesActionButtonEnabledKey = @"stories_action_btn";

@implementation SPKStoriesSettingsProvider

+ (SPKSetting *)rootSetting {
    SPKSetting *stayOnStory = [SPKSetting switchCellWithTitle:@"Stay on current story"
                                                         icon:SPKSettingsIcon(@"autoplay_off")
                                                  defaultsKey:@"stories_stop_auto_advance"];
    stayOnStory.helpText = @"Stops stories from moving to the next one on their own.";
    stayOnStory.searchKeywords = @"stop next skip auto advance";

    SPKSetting *playbackControls = [SPKSetting switchCellWithTitle:@"Playback controls"
                                                              icon:SPKSettingsIcon(@"playback")
                                                       defaultsKey:@"stories_playback_controls"];
    playbackControls.helpText = @"Adds a button to video stories for speed, seeking and pause controls. Turning this on reveals Keep speed for.";
    playbackControls.searchKeywords = @"speed seek pause playback rate faster slower";
    playbackControls.reloadsTableOnSwitchChange = YES;

    SPKSetting *keepSpeed = [SPKSetting menuCellWithTitle:@"Keep speed for"
                                                     icon:SPKSettingsIcon(@"clock")
                                                     menu:SPKPlaybackSpeedScopeMenu(@"stories_playback_speed_scope")];
    keepSpeed.defaultsKey = @"stories_playback_speed_scope";
    keepSpeed.helpText = @"Whether a picked speed applies to that story, until you close stories, or to every story. The playback panel can change it too.";
    keepSpeed.hiddenProvider = ^BOOL {
        return ![SPKUtils getBoolPref:@"stories_playback_controls"];
    };
    keepSpeed.requirementText = @"Turn on Playback controls";

    SPKSetting *muteButton = [SPKSetting switchCellWithTitle:@"Mute button"
                                                        icon:SPKSettingsIcon(@"volume")
                                                 defaultsKey:@"stories_audio_toggle"];
    muteButton.switchChangeHandler = ^(BOOL isOn) {
        SPKPreferenceSetObject(@(isOn), @"stories_audio_toggle");
        [[NSNotificationCenter defaultCenter] postNotificationName:SPKStoryAudioTogglePreferenceDidChangeNotification object:nil];
    };
    muteButton.helpText = @"Adds a speaker button above the bottom story bar to mute or unmute stories.";
    muteButton.searchKeywords = @"story audio button sound mute unmute speaker volume";

    SPKSetting *mentionsButton = [SPKSetting switchCellWithTitle:@"Mentions button"
                                                            icon:SPKSettingsIcon(@"mention")
                                                     defaultsKey:@"stories_mentions_btn"];
    mentionsButton.helpText = @"Adds a button above the story bar that lists every mentioned account. Turning this on reveals Show mention count.";
    mentionsButton.searchKeywords = @"show story mentions tagged accounts";
    mentionsButton.reloadsTableOnSwitchChange = YES;

    SPKSetting *mentionCount = [SPKSetting switchCellWithTitle:@"Show mention count"
                                                          icon:SPKSettingsIcon(@"users")
                                                   defaultsKey:@"stories_mentions_count_badge"];
    mentionCount.helpText = @"Shows the number of mentioned accounts on the mentions button.";
    mentionCount.hiddenProvider = ^BOOL {
        return ![SPKUtils getBoolPref:@"stories_mentions_btn"];
    };
    mentionCount.requirementText = @"Turn on Mentions button";

    SPKSetting *pollVotes = [SPKSetting switchCellWithTitle:@"Show poll vote counts"
                                                       icon:SPKSettingsIcon(@"poll")
                                                defaultsKey:@"stories_poll_vote_counts"];
    pollVotes.helpText = @"Shows how many votes each poll option has.";

    SPKSetting *hideHighlights = [SPKSetting switchCellWithTitle:@"Hide highlights in tray"
                                                            icon:SPKSettingsIcon(@"highlights")
                                                     defaultsKey:@"stories_hide_recent_highlights"];
    hideHighlights.helpText = @"Drops resurfaced highlights from the tray, from tapping forward and from swiping sideways.";
    hideHighlights.searchKeywords = @"highlights recent resurfaced tray hide";

    SPKSetting *hideSuggestionCards = [SPKSetting switchCellWithTitle:@"Hide suggestion cards"
                                                                 icon:SPKSettingsIcon(@"arrow_up_right")
                                                          defaultsKey:@"stories_hide_join_trending"];
    hideSuggestionCards.helpText = @"Removes the \"Recommended for you\", suggested account and \"Add Yours\" cards Instagram slips into stories.";
    hideSuggestionCards.searchKeywords = @"hide trending prompts join add yours recommended";

    SPKSetting *hideAudioUnavailable = [SPKSetting switchCellWithTitle:@"Hide audio unavailable message"
                                                                  icon:SPKSettingsIcon(@"error")
                                                           defaultsKey:@"stories_hide_audio_unavailable_toast"];
    hideAudioUnavailable.helpText = @"Hides Instagram's message when a story's audio can't be played in your region.";
    hideAudioUnavailable.searchKeywords = @"audio unavailable toast region music sound";

    SPKSetting *searchViewerList = [SPKSetting switchCellWithTitle:@"Search viewer list"
                                                              icon:SPKSettingsIcon(@"search")
                                                       defaultsKey:@"stories_search_viewer_list"];
    searchViewerList.helpText = @"Adds a search button to your story's viewer list, to search, filter and star viewers.";

    SPKSetting *hidePlusButton = [SPKSetting switchCellWithTitle:@"Hide Instagram Plus button"
                                                            icon:SPKSettingsIcon(@"aura")
                                                     defaultsKey:@"stories_hide_ig_plus_button"];
    hidePlusButton.helpText = @"Removes the Instagram Plus button from your story's viewer list.";

    SPKSetting *videoSticker = [SPKSetting switchCellWithTitle:@"Allow videos in photo sticker"
                                                          icon:SPKSettingsIcon(@"video")
                                                   defaultsKey:@"stories_allow_video_sticker"];
    videoSticker.helpText = @"Lets the photo sticker pick a video from your library, not just a still.";

    SPKSetting *gallerySticker = [SPKSetting switchCellWithTitle:@"PrimeGram Gallery in stickers"
                                                            icon:SPKSettingsIcon(@"sparkle_gallery")
                                                     defaultsKey:@"stories_gallery_upload_sticker"];
    gallerySticker.helpText = @"Adds a Gallery button to the photo sticker picker.";
    gallerySticker.searchKeywords = @"show gallery upload button sticker";

    SPKSetting *colorPicker = [SPKSetting switchCellWithTitle:@"Full color picker"
                                                         icon:SPKSettingsIcon(@"eyedropper")
                                                  defaultsKey:@"stories_detailed_color_picker"];
    colorPicker.helpText = @"Long-press the eyedropper to open the full color picker instead of the swatches.";
    colorPicker.searchKeywords = @"use detailed color picker colour eyedropper";

    SPKSetting *actionButton = SPKActionButtonRowSetting(kSPKStoriesActionButtonEnabledKey, @[
        [SPKSetting switchCellWithTitle:@"Show action button"
                                   icon:SPKSettingsIcon(@"action")
                            defaultsKey:kSPKStoriesActionButtonEnabledKey],
        SPKActionButtonDefaultActionNavigationSetting(SPKActionButtonSourceStories),
        SPKActionButtonConfigurationNavigationSetting(SPKActionButtonSourceStories, @"Stories", SPKActionButtonSupportedActionsForSource(SPKActionButtonSourceStories), SPKActionButtonDefaultSectionsForSource(SPKActionButtonSourceStories)),
    ]);

    SPKSetting *confirmations = SPKToggleMenuRowSetting(@"Confirmations", @"circle_check", @[
        [SPKToggleMenuItem itemWithTitle:@"Like"
                                iconName:@"heart"
                             defaultsKey:@"stories_confirm_like"],
        [SPKToggleMenuItem itemWithTitle:@"Quick reaction"
                                iconName:@"reactions"
                             defaultsKey:@"stories_confirm_quick_reaction"],
        [SPKToggleMenuItem itemWithTitle:@"Sticker tap"
                                iconName:@"sticker"
                             defaultsKey:@"stories_confirm_sticker"],
        [SPKToggleMenuItem itemWithTitle:@"Mark seen"
                                iconName:@"eye"
                             defaultsKey:@"stories_confirm_mark_seen"],
    ]);

    return SPKTopicNavigationSetting(@"Stories", @"story", 24.0, @[
        SPKTopicSection(@"While viewing", @[ stayOnStory, playbackControls, keepSpeed, muteButton, mentionsButton, mentionCount, pollVotes ], nil),
        SPKTopicSection(@"Layout", @[ hideHighlights, hideSuggestionCards, hideAudioUnavailable ], nil),
        SPKTopicSection(@"Your story", @[ searchViewerList, hidePlusButton ], nil),
        SPKTopicSection(@"Creation", @[ videoSticker, gallerySticker, colorPicker ], nil),
        SPKTopicSection(@"", @[ actionButton, confirmations ], nil),
    ]);
}

@end
