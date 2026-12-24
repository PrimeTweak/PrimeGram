#import "../../Utils.h"
#import <objc/message.h>
#import <objc/runtime.h>

// Hides the numbers beside a reel. Each number belongs to its own view.

// Likes and reposts have a view for the number alone, so it is hidden.
static void SPKHideLazyCountView(id owner, const char *ivarName) {
    id lazy = [SPKUtils getIvarForObj:owner name:ivarName];
    if (!lazy)
        return;
    if ([lazy respondsToSelector:@selector(hide)]) {
        ((void (*)(id, SEL))objc_msgSend)(lazy, @selector(hide));
    }
}

// Saves, comments and shares have the number on the button, so only the text is cleared.
static void SPKHideButtonCountLabel(id button) {
    if (!button || ![button respondsToSelector:@selector(label)])
        return;
    id label = ((id (*)(id, SEL))objc_msgSend)(button, @selector(label));
    if ([label isKindOfClass:[UILabel class]]) {
        ((UILabel *)label).text = @"";
        ((UILabel *)label).hidden = YES;
    }
}

static id SPKControlForSelector(id ufi, SEL sel) {
    if (![ufi respondsToSelector:sel])
        return nil;
    return ((id (*)(id, SEL))objc_msgSend)(ufi, sel);
}

static void SPKApplyReelsMetricHiding(id ufi) {
    if (!ufi)
        return;

    if ([SPKUtils getBoolPref:@"reels_hide_like_count"]) {
        SPKHideLazyCountView(ufi, "lazyLikeCountButton");
        SPKHideLazyCountView(ufi, "lazyLikesLabelButton");
    }
    if ([SPKUtils getBoolPref:@"reels_hide_repost_count"]) {
        SPKHideLazyCountView(ufi, "lazyRepostCountButton");
        SPKHideButtonCountLabel(SPKControlForSelector(ufi, @selector(repostButton)));
    }
    if ([SPKUtils getBoolPref:@"reels_hide_save_count"]) {
        SPKHideButtonCountLabel([SPKUtils getIvarForObj:ufi name:"saveButton"]);
    }
    if ([SPKUtils getBoolPref:@"reels_hide_comment_count"]) {
        SPKHideButtonCountLabel(SPKControlForSelector(ufi, @selector(commentButton)));
    }
    if ([SPKUtils getBoolPref:@"reels_hide_reshare_count"]) {
        SPKHideButtonCountLabel(SPKControlForSelector(ufi, @selector(sendButton)));
    }
}

%group SPKHideMetricsHooks

%hook IGSundialViewerVerticalUFI
- (void)configureWithViewModel:(id)model {
    %orig;
    SPKApplyReelsMetricHiding(self);
}
- (void)configureWithMedia:(id)media interactionCountVisibilityHelper:(id)helper {
    %orig;
    SPKApplyReelsMetricHiding(self);
}
- (void)layoutSubviews {
    %orig;
    SPKApplyReelsMetricHiding(self);
}
%end

%hook IGUFIButtonWithCountsView
- (void)setCountString:(id)string showButton:(BOOL)showButton {
    if ([self.superview isKindOfClass:%c(IGUFIInteractionCountsView)]) {
        IGUFIInteractionCountsView *countsView = (IGUFIInteractionCountsView *)self.superview;
        UIView *likesView = [countsView valueForKey:@"_likesView"];
        UIView *commentsView = [countsView valueForKey:@"_commentsView"];
        UIView *repostView = [countsView valueForKey:@"_repostView"];
        UIView *sendView = [countsView valueForKey:@"_sendView"];

        if (self == likesView && [SPKUtils getBoolPref:@"feed_hide_like_count"]) {
            return %orig(@"", showButton);
        } else if (self == commentsView && [SPKUtils getBoolPref:@"feed_hide_comment_count"]) {
            return %orig(@"", showButton);
        } else if (self == repostView && [SPKUtils getBoolPref:@"feed_hide_repost_count"]) {
            return %orig(@"", showButton);
        } else if (self == sendView && [SPKUtils getBoolPref:@"feed_hide_reshare_count"]) {
            return %orig(@"", showButton);
        }
    }
    return %orig(string, showButton);
}
%end

%end

void SPKInstallHideMetricsHooksIfEnabled(void) {
    if (![SPKUtils getBoolPref:@"feed_hide_like_count"] &&
        ![SPKUtils getBoolPref:@"feed_hide_comment_count"] &&
        ![SPKUtils getBoolPref:@"feed_hide_repost_count"] &&
        ![SPKUtils getBoolPref:@"feed_hide_reshare_count"] &&
        ![SPKUtils getBoolPref:@"reels_hide_like_count"] &&
        ![SPKUtils getBoolPref:@"reels_hide_reshare_count"] &&
        ![SPKUtils getBoolPref:@"reels_hide_comment_count"] &&
        ![SPKUtils getBoolPref:@"reels_hide_repost_count"] &&
        ![SPKUtils getBoolPref:@"reels_hide_save_count"])
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKHideMetricsHooks, IGSundialViewerVerticalUFI = SPKReelsVerticalUFIClass());
    });
}
