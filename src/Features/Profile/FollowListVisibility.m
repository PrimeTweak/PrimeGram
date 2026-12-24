#import "FollowListVisibility.h"

#import <objc/message.h>

#import "../../Shared/Account/SPKAccountManager.h"
#import "../../Shared/Messages/SPKDirectReflection.h"
#import "../../Utils.h"

// The accounts with hidden lists.
static NSString *const kSPKFollowListsHiddenKey = @"profile_hidden_follow_lists";

// Kept until the answer arrives, or the request would be cancelled.
static id sSPKFollowListsRequest = nil;

BOOL SPKFollowListsAreHidden(void) {
    NSString *account = SPKAccountManager.currentAccountPK;
    return account && [[NSUserDefaults.standardUserDefaults arrayForKey:kSPKFollowListsHiddenKey] containsObject:account];
}

static void SPKFollowListsStore(NSString *account, BOOL hidden) {
    NSMutableArray *accounts = [[NSUserDefaults.standardUserDefaults arrayForKey:kSPKFollowListsHiddenKey] mutableCopy] ?: [NSMutableArray array];
    [accounts removeObject:account];
    if (hidden)
        [accounts addObject:account];
    [NSUserDefaults.standardUserDefaults setObject:accounts forKey:kSPKFollowListsHiddenKey];
}

void SPKFollowListsSetHidden(BOOL hidden, void (^failure)(void)) {
    NSString *account = SPKAccountManager.currentAccountPK;
    id service = SPKDirectValueForSelectorNamed([SPKUtils activeUserSession], @"pandoGraphQLService");
    Class builderClass = NSClassFromString(@"IGSettingsBooleanMutationBuilder");
    SEL build = NSSelectorFromString(@"builderWithAllowErrorCodes:callsite:settingId:value:");
    SEL send = NSSelectorFromString(@"handleFiniteWithService:updateCallback:failureCallback:callbackQueue:");
    id builder = [builderClass respondsToSelector:build]
                     ? ((id (*)(id, SEL, id, id, id, id))objc_msgSend)(builderClass, build, @YES, @"account_privacy", @"hide_followers_following_list", @(hidden))
                     : nil;
    if (!account || !service || ![builder respondsToSelector:send]) {
        failure();
        return;
    }

    SPKFollowListsStore(account, hidden);
    void (^updated)(id) = ^(__unused id response) {
        sSPKFollowListsRequest = nil;
    };
    void (^failed)(id) = ^(id error) {
        SPKLog(@"Profile", @"Follower lists setting refused: %@", error);
        sSPKFollowListsRequest = nil;
        SPKFollowListsStore(account, !hidden);
        failure();
    };
    sSPKFollowListsRequest = ((id (*)(id, SEL, id, id, id, id))objc_msgSend)(builder, send, service, updated, failed, dispatch_get_main_queue());
}
