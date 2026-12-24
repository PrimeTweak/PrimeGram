#import <UIKit/UIKit.h>
#import <UserNotifications/UserNotifications.h>

#import "../../Utils.h"

// Outside the App Store, Instagram shows some notifications twice: the one iOS receives, and a
// copy it adds itself. The copy is dropped. It is recognized by the number given by Instagram's
// servers.

static BOOL SPKNotificationRequestIsPushDerived(UNNotificationRequest *request) {
    NSDictionary *userInfo = request.content.userInfo;
    if (![userInfo isKindOfClass:[NSDictionary class]]) {
        return NO;
    }
    // That number is only on these copies.
    return userInfo[@"gid"] != nil;
}

%group SPKFixDuplicateNotificationsHooks

%hook UNUserNotificationCenter

- (void)addNotificationRequest:(UNNotificationRequest *)request withCompletionHandler:(void (^)(NSError *error))completionHandler {
    // Installed before the rest, so the general switch is checked here.
    if ([SPKUtils getBoolPref:@"tools_disable_all"]) {
        %orig;
        return;
    }

    if (![SPKUtils getBoolPref:@"tools_fix_duplicate_notifications"]) {
        %orig;
        return;
    }

    // Also when the app is not on screen, which is when most copies arrive.
    if (SPKNotificationRequestIsPushDerived(request)) {
        // Dropped, without an error.
        if (completionHandler)
            completionHandler(nil);
        return;
    }

    %orig;
}

%end

%end

static void SPKInstallFixDuplicateNotificationsHooksNow(void) {
    // Always installed, since the option is read each time.
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKFixDuplicateNotificationsHooks);
    });
}

// At launch: a notification can wake the app, and the copy is added right after.
%ctor {
    SPKInstallFixDuplicateNotificationsHooksNow();
}

void SPKInstallFixDuplicateNotificationsHooksIfNeeded(void) {
    // Already installed at launch.
    SPKInstallFixDuplicateNotificationsHooksNow();
}
