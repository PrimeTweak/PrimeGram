#import "../../InstagramHeaders.h"
#import "../../Utils.h"

#import <objc/message.h>
#import <objc/runtime.h>

#define CONFIRMFOLLOW(orig)                                         \
    if ([SPKUtils getBoolPref:@"profile_confirm_follow"]) {         \
        [SPKUtils                                                   \
            showConfirmation:^(void) {                              \
                orig;                                               \
            }                                                       \
                       title:@"Follow this account"                 \
                     message:@"You start following this account."]; \
    } else {                                                        \
        return orig;                                                \
    }

// Whether the account is followed. -1 when unknown, and then nothing is asked.
static NSInteger SPKFollowControllerStatus(id controller) {
    id user = [SPKUtils getIvarForObj:controller name:"_user"];
    if (![user respondsToSelector:@selector(followStatus)]) {
        return -1;
    }

    return ((IGUser *)user).followStatus;
}

// One unfollow goes through several methods: once confirmed, the next ones pass.
static BOOL spk_unfollowConfirmed = NO;

static void SPKConfirmUnfollowElseRestore(void (^perform)(void), void (^restore)(void)) {
    if (spk_unfollowConfirmed || ![SPKUtils getBoolPref:@"profile_confirm_unfollow"]) {
        perform();
        return;
    }

    [SPKUtils
        showConfirmation:^(void) {
            spk_unfollowConfirmed = YES;
            perform();
            spk_unfollowConfirmed = NO;
        }
           cancelHandler:restore
                   title:@"Unfollow this account"
                 message:@"You stop following this account."];
}

static void SPKConfirmUnfollow(void (^perform)(void)) {
    SPKConfirmUnfollowElseRestore(perform, nil);
}

// The question depends on whether the account is followed now.
static void SPKConfirmFollowToggle(BOOL isFollowing, void (^perform)(void)) {
    if (isFollowing) {
        SPKConfirmUnfollow(perform);
        return;
    }

    if (![SPKUtils getBoolPref:@"profile_confirm_follow"]) {
        perform();
        return;
    }

    [SPKUtils showConfirmation:perform
                         title:@"Follow this account"
                       message:@"You start following this account."];
}

// Only status 2 means not followed.
static BOOL SPKUserIsFollowed(id user) {
    if (![user respondsToSelector:@selector(followStatus)])
        return NO;

    return ((IGUser *)user).followStatus != 2;
}

// Some buttons know their own state.
static BOOL SPKButtonReportsFollowing(id button) {
    if (![button respondsToSelector:@selector(isFollowing)])
        return NO;

    return ((BOOL (*)(id, SEL))objc_msgSend)(button, @selector(isFollowing));
}

// One tap can run through two of the button's methods, but the question is asked once.
static void SPKConfirmReelFollow(id button, void (^perform)(void)) {
    static BOOL confirmed = NO;
    if (confirmed) {
        perform();
        return;
    }

    SPKConfirmFollowToggle(SPKButtonReportsFollowing(button), ^(void) {
        confirmed = YES;
        perform();
        confirmed = NO;
    });
}

static id SPKObjectForKnownSelector(id target, SEL selector) {
    if (![target respondsToSelector:selector])
        return nil;

    return ((id (*)(id, SEL))objc_msgSend)(target, selector);
}

// In suggestions, the account is inside another object.
static id SPKFeaturedUserFromOwner(id owner) {
    return SPKObjectForKnownSelector(SPKObjectForKnownSelector(owner, @selector(userInfo)),
                                     @selector(user));
}

// YES when tapping Following opens the sheet of choices. Its Unfollow row asks for
// confirmation itself.
static BOOL SPKFollowControllerOpensRelationshipSheet(id controller) {
    Ivar flag = controller ? class_getInstanceVariable(object_getClass(controller), "canShowRelationshipSheetWhenFollowing") : NULL;
    if (!flag)
        return NO;

    return ((const uint8_t *)(__bridge const void *)controller)[ivar_getOffset(flag)] & 1;
}

// YES when the button has become a Message button.
static BOOL SPKFollowControllerTapOpensMessage(id controller) {
    if ([controller respondsToSelector:@selector(showMessageButtonWhenFollowing)])
        return ((id<SPKFollowControlling>)controller).showMessageButtonWhenFollowing;

    return [SPKUtils getIvarForObj:controller name:"_directReplyToAuthorPresenter"] != nil ||
           [SPKUtils getIvarForObj:controller name:"directReplyToAuthorPresenter"] != nil;
}

// Asked at the tap, because Instagram's own unfollow method cannot be watched.
#define CONFIRMFOLLOWTAP(orig)                                                        \
    {                                                                                 \
        NSInteger status = SPKFollowControllerStatus(self);                           \
        if (status == 2) {                                                            \
            CONFIRMFOLLOW(orig);                                                      \
        } else if (status >= 0 && !SPKFollowControllerOpensRelationshipSheet(self) && \
                   !SPKFollowControllerTapOpensMessage(self)) {                       \
            SPKConfirmUnfollow(^(void) {                                              \
                orig;                                                                 \
            });                                                                       \
        } else {                                                                      \
            return orig;                                                              \
        }                                                                             \
    }

// In suggested accounts
%group SPKFollowConfirmHooks

%hook IGHScrollAYMFActionButton
- (void)_didTapTextActionButton {
    SPKConfirmFollowToggle(SPKUserIsFollowed(SPKFeaturedUserFromOwner(self)), ^(void) {
        %orig;
    });
}
%end

// On a reel. The button exists in two looks, each with its own tap, and other parts of the
// screen can press it.
%hook IGUnifiedVideoFollowButton
- (void)_hackilyHandleOurOwnButtonTaps:(id)arg1 event:(id)arg2 {
    SPKConfirmReelFollow(self, ^(void) {
        %orig;
    });
}

- (void)_handleMotionFollowButtonPress {
    SPKConfirmReelFollow(self, ^(void) {
        %orig;
    });
}

- (void)handleTapFromExternalControl {
    SPKConfirmReelFollow(self, ^(void) {
        %orig;
    });
}
%end

// At the top of a scrolled profile. Tapping Following opens the sheet, which asks by itself.
%hook IGProfileViewController
- (void)navigationItemsControllerDidTapHeaderFollowButton:(id)arg1 {
    if (SPKUserIsFollowed(SPKObjectForKnownSelector(self, @selector(user)))) {
        return %orig;
    }

    CONFIRMFOLLOW(%orig);
}
%end

// The Unfollow button of a notification
%hook IGActivityStorySectionController
- (void)newsCellViewDidTapUnfollowButton:(id)cellView {
    SPKConfirmUnfollow(^(void) {
        %orig;
    });
}
%end

// On suggested accounts among stories
%hook IGStorySectionController
- (void)followButtonTapped:(id)arg1 cell:(id)arg2 {
    CONFIRMFOLLOW(%orig);
}
%end

// "Follow all" in the members of a group
static void (*orig_listSectionController)(id, SEL, id, id);

static void hooked_listSectionController(id self, SEL _cmd, id arg1, id arg2) {
    if ([SPKUtils getBoolPref:@"profile_confirm_follow"]) {

        [SPKUtils
            showConfirmation:^{
                orig_listSectionController(self, _cmd, arg1, arg2);
            }
                       title:@"Follow everyone"
                     message:@"You start following every account in the list."];

        return;
    }

    orig_listSectionController(self, _cmd, arg1, arg2);
}

%end

// On a profile and most other places.
%group SPKFollowConfirmSwiftHooks

%hook _TtC11IGFollowing18IGFollowController

// Tapped as a gesture
- (void)didPressFollowButtonWith:(id)arg1 {
    CONFIRMFOLLOWTAP(%orig);
}

// Tapped as a button
- (void)didPressFollowButtonFromControlEvent {
    CONFIRMFOLLOWTAP(%orig);
}

%end

%end

// The rows of the sheet: 0 close friends, 1 mute, 2 unfollow, 3 restrict, 5 favorites.
static const NSInteger kSPKFollowSheetUnfollowRow = 2;

// The rows only have numbers, stored under one of two names.
static BOOL SPKFollowSheetRowIsUnfollow(id sectionController, NSInteger index) {
    id rows = [SPKUtils getIvarForObj:sectionController name:"rowValues"];
    if (![rows isKindOfClass:[NSArray class]])
        rows = [SPKUtils getIvarForObj:sectionController name:"_rowValues"];

    if (![rows isKindOfClass:[NSArray class]] || index < 0 || (NSUInteger)index >= [rows count]) {
        return NO;
    }

    id value = [rows objectAtIndex:(NSUInteger)index];
    return [value respondsToSelector:@selector(integerValue)] &&
           [value integerValue] == kSPKFollowSheetUnfollowRow;
}

// Removes the highlight of the row.
static void SPKDeselectSectionControllerRow(id sectionController, NSInteger index) {
    id context = SPKObjectForKnownSelector(sectionController, @selector(collectionContext));
    SEL deselect = @selector(deselectItemAtIndex:sectionController:animated:);
    if (![context respondsToSelector:deselect])
        return;

    ((void (*)(id, SEL, NSInteger, id, BOOL))objc_msgSend)(context, deselect, index, sectionController, NO);
}

// The Unfollow row itself cannot be watched, so its selection is.
%group SPKFollowConfirmSheetHooks

%hook _TtC18IGProfileFollowing39IGProfileFollowActionsSectionController

- (void)didSelectItemAtIndex:(NSInteger)index {
    if (!SPKFollowSheetRowIsUnfollow(self, index)) {
        return %orig;
    }

    SPKConfirmUnfollowElseRestore(
        ^(void) {
            %orig;
        },
        ^(void) {
            // After a refusal, the highlight is removed here.
            SPKDeselectSectionControllerRow(self, index);
        });
}

%end

%end

static void SPKInstallFollowAllConfirmHook(void) {
    Class cls = objc_getClass("IGDirectDetailMembersKit.IGDirectThreadDetailsMembersListViewController");
    if (!cls)
        return;

    MSHookMessageEx(
        cls,
        @selector(listSectionController:didTapHeaderButtonWithViewModel:),
        (IMP)hooked_listSectionController,
        (IMP *)&orig_listSectionController);
}

void SPKInstallFollowConfirmHooksIfNeeded(void) {
    if (![SPKUtils getBoolPref:@"profile_confirm_follow"] && ![SPKUtils getBoolPref:@"profile_confirm_unfollow"])
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKFollowConfirmHooks);
        %init(SPKFollowConfirmSwiftHooks);
        %init(SPKFollowConfirmSheetHooks);
        SPKInstallFollowAllConfirmHook();
    });
}
