#import "../../InstagramHeaders.h"
#import "../../Utils.h"

static inline BOOL SPKHideFeedSuggestedUsers(void) {
    return [SPKUtils getBoolPref:@"general_hide_suggested_users_feed"];
}

static inline BOOL SPKHideProfileSuggestedUsers(void) {
    return [SPKUtils getBoolPref:@"general_hide_suggested_users_profile"];
}

static inline BOOL SPKHideActivitySuggestedUsers(void) {
    return [SPKUtils getBoolPref:@"general_hide_suggested_users_activity"];
}

static inline BOOL SPKHideFollowListSuggestedUsers(void) {
    return [SPKUtils getBoolPref:@"general_hide_suggested_users_follow_lists"];
}

static inline BOOL SPKHideSubscriptionSuggestedUsers(void) {
    return [SPKUtils getBoolPref:@"general_hide_suggested_users_subscriptions"];
}

%group SPKNoSuggestedUsersHooks

// In the header of a profile
%hook IGProfileHeaderView
- (id)objectsForListAdapter:(id)arg1 {
    NSArray *originalObjs = %orig();
    NSMutableArray *filteredObjs = [NSMutableArray arrayWithCapacity:[originalObjs count]];

    for (id obj in originalObjs) {
        BOOL shouldHide = NO;

        if (SPKHideProfileSuggestedUsers()) {
            if ([obj isKindOfClass:%c(IGProfileChainingModel)]) {
                shouldHide = YES;
            }
        }

        if (!shouldHide) {
            [filteredObjs addObject:obj];
        }
    }

    return [filteredObjs copy];
}
%end

// The rows of buttons without the one that shows suggested accounts, number 3.
static id SPKProfileActionsWithoutSuggestions(id actions) {
    if (![actions isKindOfClass:[NSOrderedSet class]] || ![actions containsObject:@3])
        return actions;
    NSMutableOrderedSet *kept = [actions mutableCopy];
    [kept removeObject:@3];
    return [kept copy];
}

// The buttons of a profile
%hook IGProfileActionBarViewModel
- (id)initWithIdentifier:(id)identifier
                       rows:(id)rows
        allActionsToDisplay:(id)allActions
            overflowActions:(id)overflowActions
       actionToBadgeInfoMap:(id)badges
         allBusinessActions:(id)businessActions
    overflowBusinessActions:(id)overflowBusinessActions
        contactSheetActions:(id)contactActions
                       user:(id)user
      sponsoredInfoProvider:(id)sponsored
     profileBackgroundColor:(id)color
         isYourToolsEnabled:(BOOL)toolsEnabled {
    if (SPKHideProfileSuggestedUsers() && [rows isKindOfClass:[NSArray class]]) {
        NSMutableArray *newRows = [NSMutableArray arrayWithCapacity:[rows count]];
        for (id row in rows)
            [newRows addObject:SPKProfileActionsWithoutSuggestions(row)];
        rows = [newRows copy];
        allActions = SPKProfileActionsWithoutSuggestions(allActions);
        overflowActions = SPKProfileActionsWithoutSuggestions(overflowActions);
    }

    return %orig(identifier, rows, allActions, overflowActions, badges, businessActions, overflowBusinessActions,
                 contactActions, user, sponsored, color, toolsEnabled);
}
%end

// On the notifications page
%hook IGActivityFeedViewController
- (id)objectsForListAdapter:(id)arg1 {
    NSArray *originalObjs = %orig();
    NSMutableArray *filteredObjs = [NSMutableArray arrayWithCapacity:[originalObjs count]];

    for (id obj in originalObjs) {
        BOOL shouldHide = NO;

        // Section header
        if ([obj isKindOfClass:%c(IGLabelItemViewModel)]) {
            if ([[obj valueForKey:@"tag"] intValue] == 2) { // 2: suggested accounts
                if (SPKHideActivitySuggestedUsers()) {
                    shouldHide = YES;
                }
            }
        }

        // Suggested user
        else if ([obj isKindOfClass:%c(IGDiscoverPeopleItemConfiguration)]) {
            if (SPKHideActivitySuggestedUsers()) {
                shouldHide = YES;
            }
        }

        // "See all" button
        else if ([obj isKindOfClass:%c(IGSeeAllItemConfiguration)]) {
            if (SPKHideActivitySuggestedUsers()) {
                shouldHide = YES;
            }
        }

        if (!shouldHide) {
            [filteredObjs addObject:obj];
        }
    }

    return [filteredObjs copy];
}
%end

// In the lists of followers and following
%hook IGFollowListViewController
- (id)objectsForListAdapter:(id)arg1 {
    NSArray *originalObjs = %orig(arg1);
    NSMutableArray *filteredObjs = [NSMutableArray arrayWithCapacity:[originalObjs count]];

    for (IGStoryTrayViewModel *obj in originalObjs) {
        BOOL shouldHide = NO;

        if (SPKHideFollowListSuggestedUsers()) {

            // Suggested user
            if ([obj isKindOfClass:%c(IGDiscoverPeopleItemConfiguration)]) {
                shouldHide = YES;
            }

            // Section header
            else if ([obj isKindOfClass:%c(IGLabelItemViewModel)]) {

                if ([[obj valueForKey:@"labelTitle"] isEqualToString:@"Suggested for you"]) {
                    shouldHide = YES;
                }

            }

            // See all suggested users
            else if ([obj isKindOfClass:%c(IGSeeAllItemConfiguration)] && ((IGSeeAllItemConfiguration *)obj).destination == 4) {
                shouldHide = YES;
            }
        }

        if (!shouldHide) {
            [filteredObjs addObject:obj];
        }
    }

    return [filteredObjs copy];
}
%end

%hook IGSegmentedTabControl
- (void)setSegments:(id)segments {
    NSArray *originalObjs = segments;
    NSMutableArray *filteredObjs = [NSMutableArray arrayWithCapacity:[originalObjs count]];

    for (IGStoryTrayViewModel *obj in originalObjs) {
        BOOL shouldHide = NO;

        if (SPKHideFollowListSuggestedUsers()) {
            if ([obj isKindOfClass:%c(IGFindUsersViewController)]) {
                shouldHide = YES;
            }
        }

        if (!shouldHide) {
            [filteredObjs addObject:obj];
        }
    }

    return %orig([filteredObjs copy]);
}
%end

// Suggested subscriptions
%hook IGFanClubSuggestedUsersDataSource
- (id)initWithUserSession:(id)arg1 delegate:(id)arg2 {
    if (SPKHideSubscriptionSuggestedUsers()) {
        return nil;
    }

    return %orig(arg1, arg2);
}
%end

// On the follow requests page.
%hook _TtC17IGFriendingCenter31IGFriendingCenterViewController
- (id)objectsForListAdapter:(id)arg1 {
    NSArray *originalObjs = %orig(arg1);
    NSMutableArray *filteredObjs = [NSMutableArray arrayWithCapacity:[originalObjs count]];

    for (IGStoryTrayViewModel *obj in originalObjs) {
        BOOL shouldHide = NO;

        if (SPKHideActivitySuggestedUsers()) {

            // Suggested user
            if ([obj isKindOfClass:%c(IGDiscoverPeopleItemConfiguration)]) {
                shouldHide = YES;
            }

            // Section header
            else if ([obj isKindOfClass:%c(IGLabelItemViewModel)]) {

                if ([[obj valueForKey:@"labelTitle"] isEqualToString:@"Suggested for you"]) {
                    shouldHide = YES;
                }
            }
        }

        if (!shouldHide) {
            [filteredObjs addObject:obj];
        }
    }

    return [filteredObjs copy];
}
%end

%end

void SPKInstallNoSuggestedUsersHooksIfEnabled(void) {
    if (!SPKHideFeedSuggestedUsers() &&
        !SPKHideProfileSuggestedUsers() &&
        !SPKHideActivitySuggestedUsers() &&
        !SPKHideFollowListSuggestedUsers() &&
        !SPKHideSubscriptionSuggestedUsers()) {
        return;
    }

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKNoSuggestedUsersHooks,
                       IGProfileHeaderView = SPKResolveIGClass(@"IGProfileHeader.IGProfileHeaderView"));
    });
}
