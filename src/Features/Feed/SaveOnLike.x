#import <objc/message.h>
#import <objc/runtime.h>

#import "../../InstagramHeaders.h"
#import "../../Shared/Messages/SPKDirectReflection.h"
#import "../../Utils.h"

// Long enough for Instagram to record the like on the post.
static NSTimeInterval const kSPKSaveOnLikeDelay = 0.4;

static BOOL SPKSaveOnLikeFlag(UIView *bar, SEL flag) {
    id post = SPKDirectIvarValue(bar, "_cellViewModel_DO_NOT_USE");
    return [post respondsToSelector:flag] && ((BOOL (*)(id, SEL))objc_msgSend)(post, flag);
}

// The row of buttons under a post, from the photo or the video that was tapped.
static UIView *SPKSaveOnLikeBarForCell(UIView *cell) {
    Class barClass = NSClassFromString(@"IGFeedItemUFICell");
    if (!barClass || ![cell isKindOfClass:UICollectionViewCell.class])
        return nil;
    for (UIView *view = cell.superview; view; view = view.superview) {
        if (![view isKindOfClass:UICollectionView.class])
            continue;
        UICollectionView *feed = (UICollectionView *)view;
        NSIndexPath *path = [feed indexPathForCell:(UICollectionViewCell *)cell];
        for (UICollectionViewCell *candidate in path ? feed.visibleCells : @[]) {
            if ([candidate isKindOfClass:barClass] && [feed indexPathForCell:candidate].section == path.section)
                return candidate;
        }
    }
    return nil;
}

// Runs `like`, then saves the post if that is what liked it.
static void SPKSaveOnLike(UIView *bar, void (^like)(void)) {
    if (!bar || ![SPKUtils getBoolPref:@"feed_save_on_like"] || SPKSaveOnLikeFlag(bar, @selector(hasLiked))) {
        like();
        return;
    }
    NSString *postPK = SPKDirectStringValue(SPKDirectIvarValue(bar, "_currentMediaPK"));
    like();
    __weak UIView *weakBar = bar;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kSPKSaveOnLikeDelay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIView *strongBar = weakBar;
        // The bar is reused for another post once this one scrolls away.
        NSString *shownPK = SPKDirectStringValue(SPKDirectIvarValue(strongBar, "_currentMediaPK"));
        SEL save = NSSelectorFromString(@"UFIButtonBarDidTapOnSave:");
        if (!postPK || ![shownPK isEqualToString:postPK] || ![strongBar respondsToSelector:save] ||
            !SPKSaveOnLikeFlag(strongBar, @selector(hasLiked)) || SPKSaveOnLikeFlag(strongBar, @selector(hasSaved)))
            return;
        ((void (*)(id, SEL, id))objc_msgSend)(strongBar, save, SPKDirectIvarValue(strongBar, "_ufiButtonBarView"));
    });
}

%group SPKSaveOnLikeHooks

%hook IGFeedItemUFICellConfigurableDelegateImpl
- (void)feedItemUFICellDidTapLikeButton:(UIView *)bar {
    SPKSaveOnLike(bar, ^{
        %orig;
    });
}
%end

%hook IGFeedItemPhotoCellDelegateImpl
- (void)feedItemPhotoCellDidDoubleTapToLike:(UIView *)cell locationInfo:(id)locationInfo {
    SPKSaveOnLike(SPKSaveOnLikeBarForCell(cell), ^{
        %orig;
    });
}
%end

%hook IGFeedItemPageCellDelegateImpl
- (void)feedItemPageCellDidDoubleTap:(UIView *)cell locationInfo:(id)locationInfo mediaType:(id)mediaType {
    SPKSaveOnLike(SPKSaveOnLikeBarForCell(cell), ^{
        %orig;
    });
}
%end

%hook IGFeedItemModernVideoCellDelegateImpl
- (void)modernFeedVideoCellDidObserveDoubleTap:(UIView *)cell locationInfo:(id)locationInfo {
    SPKSaveOnLike(SPKSaveOnLikeBarForCell(cell), ^{
        %orig;
    });
}
%end

%end

void SPKInstallSaveOnLikeHooksIfEnabled(void) {
    if (![SPKUtils getBoolPref:@"feed_save_on_like"])
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKSaveOnLikeHooks,
                       IGFeedItemPhotoCellDelegateImpl = SPKResolveIGClass(@"IGFeedItemPhotoCellDelegate.IGFeedItemPhotoCellDelegateImpl", nil),
                       IGFeedItemPageCellDelegateImpl = SPKResolveIGClass(@"IGFeedItemPageCellDelegate.IGFeedItemPageCellDelegateImpl", nil),
                       IGFeedItemModernVideoCellDelegateImpl = SPKResolveIGClass(@"IGFeedItemModernVideoCellDelegate.IGFeedItemModernVideoCellDelegateImpl", nil));
    });
}
