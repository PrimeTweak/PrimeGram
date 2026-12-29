// Opens Home on the Following feed, newest first. The idea comes from InstaSane by Edoardo
// (@n3d1117): https://github.com/n3d1117/InstaSane

#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <substrate.h>

#import "../../InstagramHeaders.h"
#import "../../Utils.h"

// Values Instagram gives to its feeds: the Following lane, a load by date, the usual ring size.
static const NSInteger kSPKFollowingLane = 1;
static const NSInteger kSPKLoadByDate = 3;
static const double kSPKHomeRingAdjustment = 28.5;

static BOOL SPKFollowingFeedEnabled(void) {
    return [[SPKUtils getStringPref:@"feed_mode"] isEqualToString:@"following"];
}

// YES while a tap on the Instagram logo builds the menu of feeds.
static BOOL sSPKFeedMenuOpening = NO;

// Puts "Following" first, found by the name Instagram gives it in the current language.
static NSArray *SPKFollowingFirst(NSArray *menuItems) {
    NSString *(*followingName)(void) = (NSString * (*)(void)) dlsym(RTLD_DEFAULT, "IGLocalizedFollowingFeedString");
    NSString *name = followingName ? followingName() : nil;
    if (name.length == 0)
        return menuItems;
    NSUInteger index = [menuItems indexOfObjectPassingTest:^BOOL(IGDSMenuItem *item, __unused NSUInteger i, __unused BOOL *stop) {
        return [item respondsToSelector:@selector(title)] && [item.title isEqualToString:name];
    }];
    if (index == NSNotFound || index == 0)
        return menuItems;
    NSMutableArray *items = [menuItems mutableCopy];
    [items removeObjectAtIndex:index];
    [items insertObject:menuItems[index] atIndex:0];
    return items;
}

%group SPKFollowingFeedHooks

#pragma mark - Order of the menu of feeds

%hook IGHomeFeedHeaderViewController

- (void)headerDidTapLogo:(id)header {
    sSPKFeedMenuOpening = YES;
    %orig;
    sSPKFeedMenuOpening = NO;
}

- (void)headerDidLongPressLogo:(id)header {
    sSPKFeedMenuOpening = YES;
    %orig;
    sSPKFeedMenuOpening = NO;
}

%end

%hook IGDSMenu

- (id)initWithMenuItems:(NSArray *)menuItems {
    if (!sSPKFeedMenuOpening || !SPKFollowingFeedEnabled() || ![menuItems isKindOfClass:[NSArray class]])
        return %orig;
    return %orig(SPKFollowingFirst(menuItems));
}

%end

#pragma mark - Selected feed (drives the model used for the main surface)

%hook IGUserSession

- (id)selectedMainFeedViewModel {
    if (SPKFollowingFeedEnabled()) {
        // Tries both names of this value.
        SEL selectors[] = {@selector(followingLaneMainFeedViewModel), @selector(_followingMainFeedViewModel)};
        for (size_t i = 0; i < sizeof(selectors) / sizeof(selectors[0]); i++) {
            if (![self respondsToSelector:selectors[i]])
                continue;
            id following = ((id (*)(id, SEL))objc_msgSend)(self, selectors[i]);
            if (following)
                return following;
            break;
        }
    }
    return %orig;
}

%end

#pragma mark - Content forcing

%hook IGDSAGatingManager

- (NSInteger)feedStickyContentLaneSelection {
    return SPKFollowingFeedEnabled() ? kSPKFollowingLane : %orig;
}

%end

%hook IGMainFeedRequestConfigFactory

- (id)generateHeadLoadRequestConfigWithReason:(NSInteger)reason
                                 trackingWith:(id)tracking
                           cancelOngoingFetch:(BOOL)cancel
                               hoistedMediaID:(id)hoistedMediaID
                        hoistedMediaShortcode:(id)shortcode
                                  deeplinkURL:(id)deeplinkURL
                             isNonFeedSurface:(BOOL)isNonFeedSurface
                             additionalParams:(id)params
                                prewarmConfig:(id)prewarmConfig
                              containerModule:(id)containerModule
                             paginationSource:(id)paginationSource
                          secondaryFeedFilter:(id)secondaryFeedFilter
                                  vpvdSeenIds:(id)seenIds {
    BOOL byDate = SPKFollowingFeedEnabled() && [paginationSource isEqual:@"following"];
    return %orig(byDate ? kSPKLoadByDate : reason, tracking, cancel, hoistedMediaID, shortcode, deeplinkURL,
                 isNonFeedSurface, params, prewarmConfig, containerModule, paginationSource, secondaryFeedFilter, seenIds);
}

%end

// Instagram makes the story rings smaller in this feed. Only the home feed gets the normal size
// back.
%hook IGStoryTrayCellViewModel

- (double)avatarSizeAdjustment {
    if (SPKFollowingFeedEnabled() && [self respondsToSelector:@selector(module)]) {
        NSString *module = ((NSString * (*)(id, SEL)) objc_msgSend)(self, @selector(module));
        if ([module isKindOfClass:[NSString class]] && [module hasPrefix:@"feed_timeline"]) {
            return kSPKHomeRingAdjustment;
        }
    }
    return %orig;
}

%end

%end

extern "C" void SPKInstallFollowingFeedHooksIfEnabled(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        Class header = SPKResolveIGClass(@"IGHomeFeedHeader.IGHomeFeedHeaderViewController");
        Class dsa = SPKResolveIGClass(@"IGDSAShared.IGDSAGatingManager");
        Class factory = SPKResolveIGClass(@"IGMainFeedDataFetcherKit.IGMainFeedRequestConfigFactory");
        Class tray = SPKResolveIGClass(@"IGStoryTrayUIModels.IGStoryTrayCellViewModel");

        %init(SPKFollowingFeedHooks,
                       IGHomeFeedHeaderViewController = header,
                       IGDSAGatingManager = dsa,
                       IGMainFeedRequestConfigFactory = factory,
                       IGStoryTrayCellViewModel = tray);
    });
}
