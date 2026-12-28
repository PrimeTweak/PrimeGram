#import "../../InstagramHeaders.h"
#import "../../Utils.h"
#import <objc/runtime.h>

typedef NS_ENUM(NSInteger, SPKFeedFilterSurface) {
    SPKFeedFilterSurfaceFeed,
    SPKFeedFilterSurfaceReels,
    SPKFeedFilterSurfaceExplore,
    SPKFeedFilterSurfaceOther,
};

static BOOL SPKShouldHideAdsForSurface(SPKFeedFilterSurface surface) {
    switch (surface) {
    case SPKFeedFilterSurfaceFeed:
    case SPKFeedFilterSurfaceOther:
        return [SPKUtils getBoolPref:@"general_hide_ads_feed"];
    case SPKFeedFilterSurfaceReels:
        return [SPKUtils getBoolPref:@"general_hide_ads_reels"];
    case SPKFeedFilterSurfaceExplore:
        return [SPKUtils getBoolPref:@"general_hide_ads_explore"];
    }
    return NO;
}

static BOOL SPKShouldHideSuggestedAccountsForSurface(SPKFeedFilterSurface surface) {
    switch (surface) {
    case SPKFeedFilterSurfaceFeed:
        return [SPKUtils getBoolPref:@"general_hide_suggested_users_feed"];
    case SPKFeedFilterSurfaceReels:
        return [SPKUtils getBoolPref:@"general_hide_suggested_users_reels"];
    case SPKFeedFilterSurfaceExplore:
    case SPKFeedFilterSurfaceOther:
        return NO;
    }
    return NO;
}

static BOOL SPKShouldHideStoryAds(void) {
    return [SPKUtils getBoolPref:@"general_hide_ads_stories"];
}

// The row of suggested stories.
static Class SPKInFeedStoriesTrayModelClass(void) {
    static Class cls;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cls = SPKResolveIGClass(@"IGInFeedStories.IGInFeedStoriesTrayModel");
    });
    return cls;
}

// The accounts suggested in the feed of a new account.
static Class SPKWelcomeSuggestionsModelClass(void) {
    static Class cls;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cls = SPKResolveIGClass(@"IGSuggestionsUnit.IGSuggestionsUnitViewModel");
    });
    return cls;
}

// A Threads post in the feed.
static Class SPKThreadsInFeedModelClass(void) {
    static Class cls;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cls = SPKResolveIGClass(@"IGThreadsInFeedModels.IGThreadsInFeedModel");
    });
    return cls;
}

static NSArray *removeItemsInList(NSArray *list, SPKFeedFilterSurface surface) {
    BOOL isFeed = surface == SPKFeedFilterSurfaceFeed;
    NSArray *originalObjs = list;
    NSMutableArray *filteredObjs = [NSMutableArray arrayWithCapacity:[originalObjs count]];

    for (id obj in originalObjs) {
        if (isFeed && [SPKUtils getBoolPref:@"feed_hide_suggested_posts"]) {

            // Suggested posts
            if (
                ([obj isKindOfClass:%c(IGMedia)] && [((IGMedia *)obj).explorePostInFeed isEqual:@YES]) || ([obj isKindOfClass:%c(IGFeedGroupHeaderViewModel)] && [[obj title] isEqualToString:@"Suggested Posts"])) {
                continue;
            }

            // Suggested stories (carousel)
            if ([obj isKindOfClass:SPKInFeedStoriesTrayModelClass()]) {
                continue;
            }
        }

        if (isFeed && [SPKUtils getBoolPref:@"feed_hide_suggested_reels"]) {
            // Suggested reels, as a row
            if ([obj isKindOfClass:%c(IGFeedScrollableClipsModel)]) {
                continue;
            }

            // Suggested reels, one by one.
            if ([obj isKindOfClass:%c(IGMedia)] && [((IGMedia *)obj).explorePostInFeed isEqual:@YES] && [obj respondsToSelector:@selector(isClipsMedia)] && [(IGMedia *)obj isClipsMedia]) {
                continue;
            }
        }

        if (SPKShouldHideSuggestedAccountsForSurface(surface)) {

            // Suggested accounts in the feed
            if (isFeed && ([obj isKindOfClass:%c(IGHScrollAYMFModel)] || [obj isKindOfClass:SPKWelcomeSuggestionsModelClass()])) {
                continue;
            }

            // Suggested accounts in reels
            if ([obj isKindOfClass:%c(IGSuggestedUserInReelsModel)]) {
                continue;
            }
        }

        if ([SPKUtils getBoolPref:@"feed_hide_suggested_threads"]) {

            // Threads posts in the feed
            if (isFeed) {
                if ([obj isKindOfClass:SPKThreadsInFeedModelClass()]) {
                    continue;
                }
            }

            // Threads posts in reels
            if ([obj isKindOfClass:%c(IGSundialNetegoItem)]) {
                continue;
            }
        }

        // Instagram's own promotions, such as Meta Verified.
        if (isFeed && [SPKUtils getBoolPref:@"feed_hide_meta_promotions"]) {
            if ([obj isKindOfClass:%c(IGBloksFeedUnitModel)]) {
                continue;
            }
        }

        if (isFeed && [SPKUtils getBoolPref:@"feed_hide_stories_tray"]) {
            if ([obj isKindOfClass:%c(IGStoryDataController)]) {
                continue;
            }
        }

        // Hide entire feed
        if (isFeed && [SPKUtils getBoolPref:@"feed_hide_entire_feed"]) {
            if ([obj isKindOfClass:%c(IGPostCreationManager)] || [obj isKindOfClass:%c(IGMedia)] || [obj isKindOfClass:%c(IGEndOfFeedDemarcatorModel)] || [obj isKindOfClass:%c(IGSpinnerLabelViewModel)]) {
                continue;
            }
        }

        // Remove ads
        if (SPKShouldHideAdsForSurface(surface)) {
            if (
                ([obj isKindOfClass:%c(IGDiscoveryGridItem)] && [[obj model] isKindOfClass:%c(IGAdItem)]) || [obj isKindOfClass:%c(IGAdItem)]) {
                continue;
            }
        }

        [filteredObjs addObject:obj];
    }

    return [filteredObjs copy];
}

%group SPKFeedFilteringHooks

// Suggested posts/reels
%hook IGMainFeedListAdapterDataSource
- (NSArray *)objectsForListAdapter:(id)arg1 {
    NSArray *filteredObjs = removeItemsInList(%orig, SPKFeedFilterSurfaceFeed);

    // The loading wheel at the end of a very short feed
    NSUInteger arrayLength = [filteredObjs count];

    if (arrayLength <= 5) {
        filteredObjs = [filteredObjs filteredArrayUsingPredicate:
                                         [NSPredicate predicateWithBlock:^BOOL(id obj, NSDictionary *bindings) {
                                             return ![obj isKindOfClass:[%c(IGSpinnerLabelViewModel) class]];
                                         }]];
    }

    return filteredObjs;
}
%end

// The same feed, on accounts that have the new home page.
%hook IGTempHCImmersiveFeedListAdapterDataSource
- (NSArray *)objectsForListAdapter:(id)arg1 {
    NSArray *filteredObjs = removeItemsInList(%orig, SPKFeedFilterSurfaceFeed);

    NSUInteger arrayLength = [filteredObjs count];

    if (arrayLength <= 5) {
        filteredObjs = [filteredObjs filteredArrayUsingPredicate:
                                         [NSPredicate predicateWithBlock:^BOOL(id obj, NSDictionary *bindings) {
                                             return ![obj isKindOfClass:[%c(IGSpinnerLabelViewModel) class]];
                                         }]];
    }

    return filteredObjs;
}
%end

// Some accounts get this other version of the feed.
%hook _TtC22IGMainFeedSwiftHelpers37IGMainFeedListAdapterDataSource_swift
- (NSArray *)objectsForListAdapter:(id)arg1 {
    return removeItemsInList(%orig, SPKFeedFilterSurfaceFeed);
}
%end

%end

%group SPKFeedFilteringDeferredHooks

static id SPKSundialObjectIvar(id object, const char *name) {
    if (!object || !name)
        return nil;

    for (Class cls = object_getClass(object); cls; cls = class_getSuperclass(cls)) {
        Ivar ivar = class_getInstanceVariable(cls, name);
        if (ivar)
            return object_getIvar(object, ivar);
    }

    return nil;
}

static BOOL SPKSundialBoolForSelector(id object, SEL selector) {
    if (!object || !selector || ![object respondsToSelector:selector])
        return NO;

    IMP implementation = [object methodForSelector:selector];
    return implementation ? ((BOOL (*)(id, SEL))implementation)(object, selector) : NO;
}

// YES for the reels of the Home and Reels tabs, the only ones the limit covers.
static BOOL SPKSundialIsReelsHomeOrTab(id dataSource) {
    id networkSource = SPKSundialObjectIvar(dataSource, "_networkSource");

    if (!networkSource) {
        id context = SPKSundialObjectIvar(dataSource, "context");
        if (!context)
            context = SPKSundialObjectIvar(dataSource, "_context");

        if ([context respondsToSelector:@selector(networkSource)]) {
            IMP implementation = [context methodForSelector:@selector(networkSource)];
            if (implementation)
                networkSource = ((id (*)(id, SEL))implementation)(context, @selector(networkSource));
        }
    }

    return SPKSundialBoolForSelector(networkSource, @selector(isReelsHomeOrTab));
}

static NSArray *spkSundialFilterAndLimit(NSArray *list, id dataSource) {
    NSArray *filteredList = removeItemsInList(list, SPKFeedFilterSurfaceReels);

    if ([SPKUtils getBoolPref:@"reels_prevent_doom_scroll"] && SPKSundialIsReelsHomeOrTab(dataSource)) {
        NSUInteger reelCount = (NSUInteger)[SPKUtils getDoublePref:@"reels_doom_scroll_limit"];
        return [filteredList subarrayWithRange:NSMakeRange(0, MIN(reelCount, filteredList.count))];
    }

    return filteredList;
}

// The list of reels.
%hook _TtC23IGSundialFeedDataSource23IGSundialFeedDataSource
- (NSArray *)objectsForListAdapter:(id)arg1 {
    return spkSundialFilterAndLimit(%orig, self);
}
%end

%end

%group SPKAdBlockingEarlyHooks

// Home asks for no ads in the first place. The lists below still drop any that arrive.
%hook IGMainFeedViewModel
- (BOOL)surfaceSupportsAd {
    return [SPKUtils getBoolPref:@"general_hide_ads_feed"] ? NO : %orig;
}
%end
%hook IGTempHCImmersiveFeedViewModel
- (BOOL)surfaceSupportsAd {
    return [SPKUtils getBoolPref:@"general_hide_ads_feed"] ? NO : %orig;
}
%end
%hook IGContextualFeedViewController
- (NSArray *)objectsForListAdapter:(id)arg1 {
    if ([SPKUtils getBoolPref:@"general_hide_ads_feed"]) {
        return removeItemsInList(%orig, SPKFeedFilterSurfaceOther);
    }

    return %orig;
}
%end
%hook IGChainingFeedViewController
- (NSArray *)objectsForListAdapter:(id)arg1 {
    if ([SPKUtils getBoolPref:@"general_hide_ads_feed"]) {
        return removeItemsInList(%orig, SPKFeedFilterSurfaceOther);
    }

    return %orig;
}
%end
// A video opened from the feed or from Explore.
%hook IGLongformContextualFeedViewController
- (NSArray *)objectsForListAdapter:(id)arg1 {
    if ([SPKUtils getBoolPref:@"general_hide_ads_feed"]) {
        return removeItemsInList(%orig, SPKFeedFilterSurfaceOther);
    }

    return %orig;
}
%end
%hook IGSundialAdsResponseParser
- (id)parsedObjectFromResponse:(id)arg1 {
    if ([SPKUtils getBoolPref:@"general_hide_ads_reels"]) {
        return nil;
    }

    return %orig;
}
%end
// Ads chosen from what was just watched.
%hook IGIntentAwareSundialAdsResponseParser
- (id)parsedObjectFromResponse:(id)arg1 {
    if ([SPKUtils getBoolPref:@"general_hide_ads_reels"]) {
        return nil;
    }

    return %orig;
}
%end
// The Explore grid.
%hook _TtC28IGExploreViewControllerSwift26IGExploreListKitDataSource
- (NSArray *)objectsForListAdapter:(id)arg1 {
    if ([SPKUtils getBoolPref:@"general_hide_ads_explore"]) {
        return removeItemsInList(%orig, SPKFeedFilterSurfaceExplore);
    }

    return %orig;
}
%end

// The row of products in the comments of a reel.
%hook _TtC35IGCommentThreadCommerceCarouselPill31IGCommentThreadCommerceCarousel
- (id)initWithFrame:(CGRect)frame pillText:(id)text pillStyle:(NSInteger)style {
    if ([SPKUtils getBoolPref:@"general_comments_hide_shopping"]) {
        return nil;
    }

    return %orig(frame, text, style);
}
%end

// Suggested searches and products on a reel.

%hook _TtC27IGShoppableEverythingCommon23IGRapEntrypointResolver
- (id)initWithLauncherSet:(id)arg1 {
    if ([SPKUtils getBoolPref:@"general_hide_reels_shopping_cta"]) {
        return nil;
    }

    return %orig(arg1);
}
%end
%hook _TtC32IGSundialOrganicCTAContainerView32IGSundialOrganicCTAContainerView
- (void)didMoveToWindow {
    %orig;

    if ([SPKUtils getBoolPref:@"general_hide_reels_shopping_cta"]) {
        [self removeFromSuperview];
    }
}
%end

%end

%group SPKStoryAdBlockingHooks

%hook IGStoryAdsResponseParser
- (id)parsedObjectFromResponse:(id)arg1 {
    if (SPKShouldHideStoryAds()) {
        return nil;
    }

    return %orig;
}
%end

// Ads chosen from what was just watched.
%hook IGIntentAwareStoryAdsResponseParser
- (id)parsedObjectFromResponse:(id)arg1 {
    if (SPKShouldHideStoryAds()) {
        return nil;
    }

    return %orig;
}
%end

%hook IGHighIntentDiscoveryStoryAdsResponseParser
- (id)parsedObjectFromResponse:(id)arg1 {
    if (SPKShouldHideStoryAds()) {
        return nil;
    }

    return %orig;
}
%end

%end

%group SPKFeedEndDemarcatorHooks

// The "Suggested for you" text at the end of the feed.
%hook IGEndOfFeedDemarcatorCellTopOfFeed
- (void)configureWithViewConfig:(id)arg1 mediaConsumerRoot:(id)arg2 {
    %orig;

    if ([SPKUtils getBoolPref:@"feed_hide_suggested_posts"]) {
        UILabel *_titleLabel = MSHookIvar<UILabel *>(self, "_titleLabel");

        if (_titleLabel != nil) {
            [_titleLabel setText:@""];
        }
    }

    return;
}
%end

%end

static BOOL SPKAnyFeedFilteringPrefEnabled(void) {
    for (NSString *key in @[
             @"general_hide_ads_feed",
             @"general_hide_ads_reels",
             @"general_hide_ads_explore",
             @"feed_hide_suggested_posts",
             @"feed_hide_suggested_reels",
             @"general_hide_suggested_users_feed",
             @"general_hide_suggested_users_reels",
             @"feed_hide_suggested_threads",
             @"feed_hide_meta_promotions",
             @"feed_hide_stories_tray",
             @"feed_hide_entire_feed",
             @"reels_prevent_doom_scroll"
         ]) {
        if ([SPKUtils getBoolPref:key]) {
            return YES;
        }
    }

    return NO;
}

extern "C" void SPKInstallFeedFilteringFeedHooksIfEnabled(void) {
    if (!SPKAnyFeedFilteringPrefEnabled()) {
        return;
    }

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKFeedFilteringHooks);
    });
}

extern "C" void SPKInstallFeedFilteringHooksIfEnabled(void) {
    if (!SPKAnyFeedFilteringPrefEnabled()) {
        return;
    }

    SPKInstallFeedFilteringFeedHooksIfEnabled();

    static dispatch_once_t deferredOnceToken;
    dispatch_once(&deferredOnceToken, ^{
        %init(SPKFeedFilteringDeferredHooks);
        %init(SPKFeedEndDemarcatorHooks);
    });
}

extern "C" void SPKInstallAdBlockingEarlyHooksIfEnabled(void) {
    if (![SPKUtils getBoolPref:@"general_hide_ads_feed"] &&
        ![SPKUtils getBoolPref:@"general_hide_ads_reels"] &&
        ![SPKUtils getBoolPref:@"general_hide_ads_explore"] &&
        ![SPKUtils getBoolPref:@"general_comments_hide_shopping"] &&
        ![SPKUtils getBoolPref:@"general_hide_reels_shopping_cta"]) {
        return;
    }

    static dispatch_once_t earlyAdsOnceToken;
    dispatch_once(&earlyAdsOnceToken, ^{
        %init(SPKAdBlockingEarlyHooks,
                       IGContextualFeedViewController = SPKResolveIGClass(@"IGContextualFeedViewController.IGContextualFeedViewController"),
                       IGChainingFeedViewController = SPKResolveIGClass(@"IGPostChainingFeed.IGChainingFeedViewController"),
                       IGLongformContextualFeedViewController = SPKResolveIGClass(@"IGLongformContextualFeed.IGLongformContextualFeedViewController"));
    });
}

extern "C" void SPKInstallStoryAdBlockingHooksIfEnabled(void) {
    if (!SPKShouldHideStoryAds()) {
        return;
    }


    static dispatch_once_t storyAdsOnceToken;
    dispatch_once(&storyAdsOnceToken, ^{
        %init(SPKStoryAdBlockingHooks);
    });
}
