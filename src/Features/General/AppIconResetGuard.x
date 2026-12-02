// Keep the chosen app icon. A few seconds after launch Instagram resets the alternate icon
// to the default when the account may not use it (subscription icons); that decision is in
// Swift, so the guard sits on UIKit's setter.

// Once an alternate icon was picked in Sparkle, an outside reset to the default is dropped
// (its completion reports success); a change to another alternate icon goes through and
// becomes the stored pick.

#import "../../Utils.h"
#import "../../Settings/SPKAppIconCatalog.h"

static BOOL SPKAppIconResetGuardShouldBlockReset(void) {
    NSString *stored = [SPKAppIconCatalog storedSelectedIdentifier];
    if (stored.length == 0)
        return NO;

    // A stored icon this build no longer ships cannot be kept anyway.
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

    // A change to another alternate icon: let it through and follow it.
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

    SPKLog(@"AppIcon", @"Kept '%@'; dropped an outside reset to the default",
           [SPKAppIconCatalog storedSelectedIdentifier]);
    if (completionHandler) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completionHandler(nil);
        });
    }
}
%end

%end

void SPKInstallAppIconResetGuardHooksIfNeeded(void) {
    // Installed regardless of any pick: the stored icon is read on every call,
    // so a pick made later in the session is protected too.
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKAppIconResetGuardHooks);
    });
}
