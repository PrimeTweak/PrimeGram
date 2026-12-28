#import "SPKCommentsSettingsProvider.h"

#import "../../Utils.h"
#import "../SPKTopicSettingsSupport.h"
#import "SPKCommentsPicture.h"

// Posts and reels share the same comments.
@implementation SPKCommentsSettingsProvider

+ (SPKSetting *)swipeSetting {
    BOOL (^hiddenWhileOff)(void) = ^BOOL {
        return ![SPKUtils getBoolPref:@"general_comments_swipe_close"];
    };
    SPKSetting *direction = [SPKSetting menuCellWithTitle:@"Swipe direction" icon:SPKSettingsIcon(@"left_right") menu:SPKSwipeCloseCommentsDirectionMenu()];
    direction.helpText = @"Chooses which way to swipe: left, right or both.";
    direction.requirementText = @"Turn on Swipe to close";
    direction.hiddenProvider = hiddenWhileOff;

    SPKSetting *closeFully = SPKSwitchSetting(@"Close in one swipe", @"arrow_down", @"general_comments_swipe_close_fully");
    closeFully.helpText = @"Closes the comments completely, without stopping halfway.";
    SPKSettingApplyState(closeFully, @"Closes completely", @"Stops at half height first");
    closeFully.searchKeywords = @"expanded full height half sheet dismiss";
    closeFully.requirementText = @"Turn on Swipe to close";
    closeFully.hiddenProvider = hiddenWhileOff;

    SPKSetting *swipeToClose = SPKSwitchSetting(@"Swipe to close", @"left_right", @"general_comments_swipe_close");
    swipeToClose.helpText = @"Closes the comments when you swipe sideways.";
    swipeToClose.searchKeywords = @"comments gesture horizontal dismiss";
    SPKSettingApplyState(swipeToClose, @"Swipe sideways to leave", nil);
    return SPKSettingApplyPanel(swipeToClose, @[ direction, closeFully ], NO, ^NSArray * {
        return @[ SPKTopicSection(@"", @[ direction, closeFully ], nil) ];
    });
}

+ (SPKSetting *)toolsSetting {
    SPKSetting *copyText = SPKSwitchSetting(@"Copy text", @"copy", @"general_comments_copy_text");
    copyText.helpText = @"Adds Copy to the menu of a comment.";
    copyText.searchKeywords = @"clipboard comment menu copy comment";

    SPKSetting *mediaActions = SPKSwitchSetting(@"GIF and photo actions", @"action", @"general_comments_media_actions");
    mediaActions.helpText = @"Adds options to save, share or copy the GIFs and photos in comments.";
    mediaActions.searchKeywords = @"media actions comment gif photos share gallery link";

    SPKSetting *gifTitle = SPKSwitchSetting(@"GIF title", @"gif", @"general_comments_gif_title");
    gifTitle.helpText = @"Shows the name of a GIF in its menu. Tap the name to copy it. It is looked up on giphy.com.";
    gifTitle.searchKeywords = @"show gif name title channel giphy copy";

    SPKSetting *galleryUpload = SPKSwitchSetting(@"Attach from Gallery", @"sparkle_gallery", @"general_comments_gallery_upload");
    galleryUpload.helpText = @"Opens PrimeGram's Gallery when you hold the photo button beside the comment box.";
    galleryUpload.holdPlace = @"The photo button beside the comment box";
    galleryUpload.searchKeywords = @"attach photo to comments composer primegram gallery upload";

    return SPKGroupSetting(@"Comment tools", @"comment", SPKGroupWordingTools, @[ copyText, mediaActions, gifTitle, galleryUpload ]);
}

+ (SPKSetting *)rootSetting {
    SPKSetting *commentSort = [SPKSetting switchCellWithTitle:@"Sort button"
                                                         icon:SPKSettingsIcon(@"sort")
                                                  defaultsKey:@"feed_comments_sort_menu"
                                              requiresRestart:YES];
    commentSort.helpText = @"Adds a button that shows the newest or the oldest comments first.";
    commentSort.searchKeywords = @"sort comments comment sort order chronological newest oldest top recent date";

    SPKSetting *commentSortMode = [SPKSetting menuCellWithTitle:@"Comment order"
                                                           icon:SPKSettingsIcon(@"clock")
                                                           menu:SPKCommentSortModeMenu()];
    commentSortMode.helpText = @"Chooses the order comments open in.";
    commentSortMode.searchKeywords = @"comment order newest oldest chronological date";
    commentSortMode.requirementText = @"Turn on Sort button";
    commentSortMode.hiddenProvider = ^BOOL {
        return ![SPKUtils getBoolPref:@"feed_comments_sort_menu"];
    };

    SPKSetting *shopping = SPKVisibleSwitchSetting(@"Shopping carousel", @"shopping_bag", @"general_comments_hide_shopping", @"hide comment commerce carousel shop shopping");
    shopping.helpText = @"Shows the products Instagram adds among the comments.";

    SPKSetting *giftsButton = SPKVisibleSwitchSetting(@"Gifts button", @"gift", @"general_comments_hide_gifts_button", @"hide gift composer shortcut");
    giftsButton.helpText = @"Shows the gift button in the comment box.";

    SPKSetting *emojiBar = SPKVisibleSwitchSetting(@"Emoji bar", @"reactions", @"general_comments_hide_emoji_bar", @"hide emoji reactions composer quick");
    emojiBar.helpText = @"Shows the quick emojis above the comment box.";

    SPKSetting *confirmations = SPKConfirmationsSetting(@[
        SPKSwitchSetting(@"Post comment", @"comment", @"feed_confirm_post_comment"),
        SPKSwitchSetting(@"Like", @"heart", @"general_comments_confirm_like")
    ]);

    SPKCommentsPictureRows *shown = [SPKCommentsPictureRows new];
    shown.sortButton = commentSort;
    shown.commentOrder = commentSortMode;
    shown.shopping = shopping;
    shown.emojiBar = emojiBar;
    shown.giftsButton = giftsButton;

    return SPKTopicNavigationSetting(@"Comments", @"comment", 24.0, @[
        SPKTopicPictureSection(@[ commentSort, commentSortMode, shopping, giftsButton, emojiBar ], @[],
                               ^SPKSettingsPictureView * {
                                   return [[SPKCommentsPicture alloc] initWithRows:shown];
                               }),
        SPKTopicSection(@"", @[ [self swipeSetting], [self toolsSetting], confirmations ], nil),
    ]);
}

@end
