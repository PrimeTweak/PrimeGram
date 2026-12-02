#import "../../Utils.h"

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

%group SPKHideTestFlightNagReceipt
%hook NSBundle

- (NSURL *)appStoreReceiptURL {
    NSURL *url = %orig;
    if (self == NSBundle.mainBundle && [url.lastPathComponent isEqualToString:@"sandboxReceipt"]) {
        return [[url URLByDeletingLastPathComponent] URLByAppendingPathComponent:@"receipt"];
    }
    return url;
}

%end
%end

// IG 457 shows its Beta update screen even with the receipt renamed. The screen is
// refused when presented, or taken down if it appears another way.
static Class SPKTestFlightNudgeClass = Nil;

%group SPKHideTestFlightNudge
%hook UIViewController
- (void)presentViewController:(UIViewController *)viewControllerToPresent
                     animated:(BOOL)animated
                   completion:(void (^)(void))completion {
    if ([viewControllerToPresent isKindOfClass:SPKTestFlightNudgeClass]) {
        SPKLog(@"Tools", @"[Sparkle TestFlight] Beta update screen not presented");
        if (completion)
            completion();
        return;
    }
    %orig;
}
%end

%hook SPKTestFlightNudgeViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    UIViewController *nudge = (UIViewController *)self;
    UIViewController *parent = nudge.parentViewController;
    if (nudge.presentingViewController) {
        [nudge dismissViewControllerAnimated:NO completion:nil];
        SPKLog(@"Tools", @"[Sparkle TestFlight] Beta update screen dismissed");
    } else if (parent) {
        [nudge willMoveToParentViewController:nil];
        [nudge.view removeFromSuperview];
        [nudge removeFromParentViewController];
        SPKLog(@"Tools", @"[Sparkle TestFlight] Beta update screen removed from %@", NSStringFromClass(parent.class));
    } else {
        SPKLog(@"Tools", @"[Sparkle TestFlight] Beta update screen is a window root, left in place");
    }
}
%end
%end

%ctor {
    BOOL shouldInit = YES;
#if SPK_DEV
    shouldInit = [SPKUtils getBoolPref:@"tools_hide_testflight_popup"];
#endif

    if (shouldInit) {
        %init(SPKHideTestFlightNagReceipt);
        SPKTestFlightNudgeClass = SPKResolveIGClass(@"IGCoreRootTestFlightNagPlugin.TestFlightUpdateNudgeViewController", nil);
        if (SPKTestFlightNudgeClass)
            %init(SPKHideTestFlightNudge, SPKTestFlightNudgeViewController = SPKTestFlightNudgeClass);
    }
}

