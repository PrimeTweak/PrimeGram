#import "SPKStoriesSettingsProvider.h"

#import "../../Features/Stories/StoryAudioToggle.h"
#import "../../Shared/ActionButton/SPKActionButtonConfiguration.h"
#import "../../Utils.h"
#import "../SPKTopicSettingsSupport.h"
#import "SPKStoriesPicture.h"

static NSString *const kSPKStoriesActionButtonEnabledKey = @"stories_action_btn";

@implementation SPKStoriesSettingsProvider

// The rows of the picture.
+ (SPKStoriesPictureRows *)pictureRows {
    SPKStoriesPictureRows *rows = [SPKStoriesPictureRows new];
    rows.playbackControls = SPKSwitchSetting(@"Playback controls", @"playback", @"stories_playback_controls");
    rows.playbackControls.helpText = @"Adds a button to video stories for speed, seeking and pause.";
    rows.playbackControls.searchKeywords = @"speed seek pause playback rate faster slower";

    rows.keepSpeed = [SPKSetting menuCellWithTitle:@"Keep speed for" icon:SPKSettingsIcon(@"clock") menu:SPKPlaybackSpeedScopeMenu(@"stories_playback_speed_scope")];
    rows.keepSpeed.helpText = @"Chooses how long a new speed lasts: this video, until you close stories, or always.";
    rows.keepSpeed.defaultsKey = @"stories_playback_speed_scope";
    rows.keepSpeed.hiddenProvider = ^BOOL {
        return ![SPKUtils getBoolPref:@"stories_playback_controls"];
    };
    rows.keepSpeed.requirementText = @"Turn on Playback controls";

    rows.muteButton = SPKSwitchSetting(@"Mute button", @"volume", @"stories_audio_toggle");
    rows.muteButton.helpText = @"Adds a speaker button above the bottom bar of a story.";
    rows.muteButton.switchChangeHandler = ^(BOOL isOn) {
        SPKPreferenceSetObject(@(isOn), @"stories_audio_toggle");
        [[NSNotificationCenter defaultCenter] postNotificationName:SPKStoryAudioTogglePreferenceDidChangeNotification object:nil];
    };
    rows.muteButton.searchKeywords = @"story audio button sound mute unmute speaker volume";

    rows.mentionsButton = SPKSwitchSetting(@"Mentions button", @"mention", @"stories_mentions_btn");
    rows.mentionsButton.helpText = @"Adds a button that lists the accounts mentioned in a story.";
    rows.mentionsButton.searchKeywords = @"show story mentions tagged accounts";

    rows.mentionCount = SPKSwitchSetting(@"Mention count", @"hashtag", @"stories_mentions_count_badge");
    rows.mentionCount.helpText = @"Shows on the mentions button how many people are mentioned.";
    rows.mentionCount.searchKeywords = @"show mention count number";
    rows.mentionCount.hiddenProvider = ^BOOL {
        return ![SPKUtils getBoolPref:@"stories_mentions_btn"];
    };
    rows.mentionCount.requirementText = @"Turn on Mentions button";

    rows.pollVotes = SPKSwitchSetting(@"Poll votes", @"poll", @"stories_poll_vote_counts");
    rows.pollVotes.helpText = @"Shows how many votes each answer of a poll has.";
    rows.pollVotes.searchKeywords = @"show poll vote counts";

    rows.exactTime = SPKSwitchSetting(@"Exact story time", @"clock", @"stories_exact_time");
    rows.exactTime.helpText = @"Shows how long ago a story was posted, to the minute: \"3h 12m\" instead of \"3h\". Highlights show their date.";
    rows.exactTime.searchKeywords = @"story time minutes posted date age";

    rows.actionButton = SPKActionButtonSwitchSetting(kSPKStoriesActionButtonEnabledKey);
    return rows;
}

// What Instagram adds around stories.
+ (SPKSetting *)extrasSetting {
    SPKSetting *highlights = SPKVisibleSwitchSetting(@"Recent highlights", @"highlights", @"stories_hide_recent_highlights", @"hide highlights recent resurfaced tray");
    highlights.helpText = @"Shows the old highlights Instagram brings back among new stories.";

    SPKSetting *suggestionCards = SPKVisibleSwitchSetting(@"Suggestion cards", @"carousel", @"stories_hide_join_trending", @"hide suggestion cards trending prompts join add yours recommended");
    suggestionCards.helpText = @"Shows the \"Recommended for you\" and \"Add Yours\" cards between stories.";

    SPKSetting *audioMessage = SPKVisibleSwitchSetting(@"Audio unavailable", @"volume_none", @"stories_hide_audio_unavailable_toast", @"hide audio unavailable toast region music sound");
    audioMessage.helpText = @"Shows the message that says the sound of a story isn't available.";

    SPKSetting *plusButton = SPKVisibleSwitchSetting(@"Instagram Plus button", @"aura", @"stories_hide_ig_plus_button", @"hide instagram plus button");
    plusButton.helpText = @"Shows the Instagram Plus button in the viewer list of your story.";

    SPKSetting *extras = SPKGroupSetting(@"Story extras", @"star", SPKGroupWordingThings, @[ highlights, suggestionCards, audioMessage, plusButton ]);
    extras.helpText = @"Shows what Instagram adds around stories.";
    return extras;
}

+ (SPKSetting *)creationSetting {
    SPKSetting *videoSticker = SPKSwitchSetting(@"Videos in photo sticker", @"video", @"stories_allow_video_sticker");
    videoSticker.helpText = @"Lets you add videos with the photo sticker, not only photos.";

    SPKSetting *gallerySticker = SPKSwitchSetting(@"Gallery in photo sticker", @"sparkle_gallery", @"stories_gallery_upload_sticker");
    gallerySticker.helpText = @"Adds a button to the photo sticker that opens PrimeGram's Gallery.";
    gallerySticker.searchKeywords = @"show gallery upload button sticker primegram";

    SPKSetting *colorPicker = SPKSwitchSetting(@"Full color picker", @"palette", @"stories_detailed_color_picker");
    colorPicker.helpText = @"Opens a picker with every color when you hold the eyedropper.";
    colorPicker.holdPlace = @"The eyedropper of a story";
    colorPicker.searchKeywords = @"use detailed color picker colour eyedropper";

    return SPKGroupSetting(@"Creation tools", @"edit", SPKGroupWordingTools, @[ videoSticker, gallerySticker, colorPicker ]);
}

+ (SPKSetting *)rootSetting {
    SPKSetting *stayOnStory = SPKSwitchSetting(@"Stay on current story", @"autoplay_off", @"stories_stop_auto_advance");
    stayOnStory.helpText = @"Keeps a story on screen when it ends, instead of moving to the next one.";
    stayOnStory.searchKeywords = @"stop next skip auto advance";
    SPKSettingApplyState(stayOnStory, @"Never moves on by itself", @"Moves on when it ends");

    SPKSetting *searchViewerList = SPKSwitchSetting(@"Search viewer list", @"search", @"stories_search_viewer_list");
    searchViewerList.helpText = @"Adds a search, filters and stars to the list of people who watched your story.";
    SPKSettingApplyState(searchViewerList, @"Search, filter and star viewers", nil);

    SPKSetting *confirmations = SPKConfirmationsSetting(@[
        SPKSwitchSetting(@"Like", @"heart", @"stories_confirm_like"),
        SPKSwitchSetting(@"Quick reactions", @"reactions", @"stories_confirm_quick_reaction"),
        SPKSwitchSetting(@"Tap a sticker", @"sticker", @"stories_confirm_sticker"),
        SPKSwitchSetting(@"Mark as seen", @"eye", @"stories_confirm_mark_seen")
    ]);

    SPKStoriesPictureRows *shown = [self pictureRows];
    return SPKTopicNavigationSetting(@"Stories", @"story", 24.0, @[
        SPKTopicPictureSection(@[ shown.playbackControls, shown.keepSpeed, shown.muteButton, shown.mentionsButton, shown.mentionCount, shown.pollVotes, shown.exactTime, shown.actionButton ], @[],
                               ^SPKSettingsPictureView * {
                                   return [[SPKStoriesPicture alloc] initWithRows:shown];
                               }),
        SPKTopicSection(@"Viewing", @[ stayOnStory, [self extrasSetting] ], nil),
        SPKTopicSection(@"Your story", @[ searchViewerList, [self creationSetting] ], nil),
        SPKTopicSection(@"", @[ SPKActionButtonRowSetting(SPKActionButtonSourceStories), confirmations ], nil),
    ]);
}

@end
