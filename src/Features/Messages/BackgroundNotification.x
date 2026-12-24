#import "BackgroundNotification.h"

#import <UserNotifications/UserNotifications.h>

#import "../../InstagramHeaders.h"

static NSString *const kSPKBackgroundNotificationMarker = @"SPKBackgroundNotification";

void SPKBackgroundNotificationRequestAuthorization(void) {
    [UNUserNotificationCenter.currentNotificationCenter requestAuthorizationWithOptions:UNAuthorizationOptionAlert | UNAuthorizationOptionSound
                                                                      completionHandler:^(__unused BOOL granted, __unused NSError *error){
                                                                      }];
}

void SPKBackgroundNotificationPost(NSString *title, NSString *subtitle, NSString *body, NSString *threadID) {
    UNMutableNotificationContent *content = [UNMutableNotificationContent new];
    content.title = title;
    content.subtitle = subtitle ?: @"";
    content.body = body ?: @"";
    content.userInfo = @{kSPKBackgroundNotificationMarker : @YES};
    content.sound = UNNotificationSound.defaultSound;
    if (threadID.length > 0)
        content.threadIdentifier = threadID;

    UNNotificationRequest *request = [UNNotificationRequest requestWithIdentifier:NSUUID.UUID.UUIDString content:content trigger:nil];
    [UNUserNotificationCenter.currentNotificationCenter addNotificationRequest:request withCompletionHandler:nil];
}

%group SPKBackgroundNotificationHooks

// Drops the notification when Instagram is back on screen by the time it arrives.
%hook IGAppCoordinator
- (void)userNotificationCenter:(id)center willPresentNotification:(UNNotification *)notification withCompletionHandler:(void (^)(UNNotificationPresentationOptions))handler {
    if ([notification.request.content.userInfo[kSPKBackgroundNotificationMarker] boolValue]) {
        if (handler)
            handler(UNNotificationPresentationOptionNone);
        return;
    }
    %orig;
}
%end

%end

void SPKInstallBackgroundNotificationHooksIfNeeded(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKBackgroundNotificationHooks);
    });
}
