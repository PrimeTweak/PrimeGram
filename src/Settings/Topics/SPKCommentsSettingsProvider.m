#import "SPKCommentsSettingsProvider.h"

#import "../../Utils.h"
#import "../SPKToggleMenu.h"
#import "../SPKTopicSettingsSupport.h"
#import "SPKCommentsPicture.h"

// The comment thread is shared by posts and reels, so its settings get a page of their own.
@implementation SPKCommentsSettingsProvider

+ (SPKSetting *)rootSetting {
    SPKSetting *commentSort = [SPKSetting switchCellWithTitle:@"Sort button"
                                                         icon:SPKSettingsIcon(@"sort")
                                                  defaultsKey:@"feed_comments_sort_menu"
                                              requiresRestart:YES];
    commentSort.helpText = @"Reorders the thread by the date each comment was posted, and adds a button on the thread to switch order. Only loaded comments are reordered. While on, Comment order sets the order the thread opens in.";
    commentSort.searchKeywords = @"sort comments comment sort order chronological newest oldest top recent date";
    commentSort.reloadsTableOnSwitchChange = YES;

    SPKSetting *commentSortMode = [SPKSetting menuCellWithTitle:@"Comment order"
                                                           icon:SPKSettingsIcon(@"clock")
                                                           menu:SPKCommentSortModeMenu()];
    commentSortMode.helpText = @"Order the thread opens in. The button on the thread cycles through the same three.";
    commentSortMode.searchKeywords = @"comment order newest oldest chronological date";
    commentSortMode.requirementText = @"Turn on Sort button";
    commentSortMode.hiddenProvider = ^BOOL {
        return ![SPKUtils getBoolPref:@"feed_comments_sort_menu"];
    };

    SPKSetting *swipeCloseComments = [SPKSetting switchCellWithTitle:@"Swipe to close"
                                                                icon:SPKSettingsIcon(@"left_right")
                                                         defaultsKey:@"general_comments_swipe_close"];
    swipeCloseComments.helpText = @"Close comments with a sideways swipe. Turning this on reveals the direction and Close fully.";
    swipeCloseComments.searchKeywords = @"comments gesture horizontal dismiss";
    swipeCloseComments.reloadsTableOnSwitchChange = YES;

    SPKSetting *swipeDirection = SPKSettingApplySelectedMenuIcon([SPKSetting menuCellWithTitle:@"Swipe direction"
                                                                                          icon:SPKSettingsIcon(@"left_right")
                                                                                          menu:SPKSwipeCloseCommentsDirectionMenu()],
                                                                 SPKSettingsIcon(@"left_right"));
    swipeDirection.requirementText = @"Turn on Swipe to close";
    swipeDirection.hiddenProvider = ^BOOL {
        return ![SPKUtils getBoolPref:@"general_comments_swipe_close"];
    };

    SPKSetting *swipeCloseFully = [SPKSetting switchCellWithTitle:@"Close fully"
                                                             icon:SPKSettingsIcon(@"arrow_down")
                                                      defaultsKey:@"general_comments_swipe_close_fully"];
    swipeCloseFully.helpText = @"A swipe on expanded comments closes them completely instead of shrinking them to half height.";
    swipeCloseFully.searchKeywords = @"expanded full height half sheet dismiss";
    swipeCloseFully.requirementText = @"Turn on Swipe to close";
    swipeCloseFully.hiddenProvider = ^BOOL {
        return ![SPKUtils getBoolPref:@"general_comments_swipe_close"];
    };

    SPKSetting *copyComment = [SPKSetting switchCellWithTitle:@"Copy comment"
                                                         icon:SPKSettingsIcon(@"copy")
                                                  defaultsKey:@"general_comments_copy_text"];
    copyComment.searchKeywords = @"clipboard comment menu";

    SPKSetting *commentMediaActions = [SPKSetting switchCellWithTitle:@"GIF and photo actions"
                                                                 icon:SPKSettingsIcon(@"action")
                                                          defaultsKey:@"general_comments_media_actions"];
    commentMediaActions.helpText = @"Adds Photos, Share, Gallery and link actions to GIF and photo comments.";
    commentMediaActions.searchKeywords = @"media actions comment gif photos share gallery link";

    SPKSetting *commentGIFTitle = [SPKSetting switchCellWithTitle:@"Show GIF title"
                                                             icon:SPKSettingsIcon(@"gif")
                                                      defaultsKey:@"general_comments_gif_title"];
    commentGIFTitle.helpText = @"Shows a GIF comment's name and channel in its menu; tap to copy the name. Each lookup asks giphy.com about that GIF.";
    commentGIFTitle.searchKeywords = @"gif name title channel giphy copy";

    SPKSetting *commentGalleryUpload = [SPKSetting switchCellWithTitle:@"Attach from PrimeGram Gallery"
                                                                  icon:SPKSettingsIcon(@"photo")
                                                           defaultsKey:@"general_comments_gallery_upload"];
    commentGalleryUpload.helpText = @"Long-press the composer's photo button to attach from your PrimeGram Gallery.";
    commentGalleryUpload.searchKeywords = @"attach photo to comments composer primegram gallery upload";

    SPKSetting *shopping = SPKVisibleSwitchSetting(@"Shopping carousel", @"shopping_bag", @"general_comments_hide_shopping", @"hide comment commerce carousel shop shopping");
    shopping.helpText = @"Off removes commerce carousels from comment threads.";

    SPKSetting *giftsButton = SPKVisibleSwitchSetting(@"Gifts button", @"gift", @"general_comments_hide_gifts_button", @"hide gift composer shortcut");
    giftsButton.helpText = @"Off removes the gift shortcut from the composer.";

    SPKSetting *emojiBar = SPKVisibleSwitchSetting(@"Emoji bar", @"reactions", @"general_comments_hide_emoji_bar", @"hide emoji reactions composer quick");
    emojiBar.helpText = @"Off removes the row of quick reaction emojis above the comment box.";

    SPKSetting *confirmations = SPKToggleMenuRowSetting(@"Confirmations", @"circle_check", @[
        [SPKToggleMenuItem itemWithTitle:@"Post comment"
                                iconName:@"comment"
                             defaultsKey:@"feed_confirm_post_comment"],
        [SPKToggleMenuItem itemWithTitle:@"Like"
                                iconName:@"heart"
                             defaultsKey:@"general_comments_confirm_like"],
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
        SPKTopicSection(@"Swipe", @[ swipeCloseComments, swipeDirection, swipeCloseFully ], nil),
        SPKTopicSection(@"Actions", @[ copyComment, commentMediaActions, commentGIFTitle, commentGalleryUpload ], nil),
        SPKTopicSection(@"", @[ confirmations ], nil),
    ]);
}

@end
