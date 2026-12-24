// Keeps the chosen app icon. Instagram puts its own back a few seconds after launch when the
// account has no right to another one.

// Going back to the default icon is refused; a change to another icon is accepted and
// remembered.

#import "../../Utils.h"
#import "../../Settings/SPKAppIconCatalog.h"

static BOOL SPKAppIconResetGuardShouldBlockReset(void) {
    NSString *stored = [SPKAppIconCatalog storedSelectedIdentifier];
    if (stored.length == 0)
        return NO;

    // An icon that no longer exists cannot be kept.
    SPKAppIconItem *item = [SPKAppIconCatalog appIconWithIdentifier:stored];
    return item != nil && !item.isPrimary;
}

%group SPKAppIconResetGuardHooks

%hook UIApplication
- (void)setAlternateIconName:(NSString *)alternateIconName completionHandler:(void (^)(NSError *))completionHandler {
    if ([SPKAppIconCatalog isPerformingOwnedIconWrite]) {
        %orig;
        return;
    }

    // Another icon: accepted and remembered.
    if (alternateIconName.length > 0) {
        NSString *name = [alternateIconName copy];
        void (^completion)(NSError *) = [completionHandler copy];
        void (^followed)(NSError *) = ^(NSError *error) {
            if (!error) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    [SPKAppIconCatalog setStoredSelectedIdentifier:name];
                });
            }
            if (completion)
                completion(error);
        };
        %orig(alternateIconName, followed);
        return;
    }

    if (!SPKAppIconResetGuardShouldBlockReset()) {
        %orig;
        return;
    }

    if (completionHandler) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completionHandler(nil);
        });
    }
}
%end

%end

void SPKInstallAppIconResetGuardHooksIfNeeded(void) {
    // Always installed, so an icon picked later is protected too.
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKAppIconResetGuardHooks);
    });
}
