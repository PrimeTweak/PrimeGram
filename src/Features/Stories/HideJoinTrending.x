// Hides the cards that Instagram inserts between stories, such as suggested people and "Add
// yours". Installed at launch, since they are loaded early.

#import "../../InstagramHeaders.h"
#import "../../Utils.h"

%group SPKHideStoryMidcardsHooks

%hook IGStoriesMidcardsController

- (void)fetchMidcards {
    if ([SPKUtils getBoolPref:@"stories_hide_join_trending"])
        return;
    %orig;
}

// Same, with the score that Instagram now gives.
- (void)fetchMidcardsWithLness28Score:(id)score {
    if ([SPKUtils getBoolPref:@"stories_hide_join_trending"])
        return;
    %orig;
}

- (BOOL)_isEligibleForAYPromo {
    if ([SPKUtils getBoolPref:@"stories_hide_join_trending"])
        return NO;
    return %orig;
}

- (BOOL)_isEligibleForSUMidcardWithLness28Score:(id)score {
    if ([SPKUtils getBoolPref:@"stories_hide_join_trending"])
        return NO;
    return %orig;
}

%end

%end

%ctor {
    if (NSClassFromString(@"IGStoriesMidcardsController")) {
        %init(SPKHideStoryMidcardsHooks);
    }
}
