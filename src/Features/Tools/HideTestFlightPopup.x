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

// Refuses Instagram's beta update screen, or closes it if it appears another way.
static Class SPKTestFlightNudgeClass = Nil;

%group SPKHideTestFlightNudge
%hook UIViewController
- (void)presentViewController:(UIViewController *)viewControllerToPresent
                     animated:(BOOL)animated
                   completion:(void (^)(void))completion {
    if ([viewControllerToPresent isKindOfClass:SPKTestFlightNudgeClass]) {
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
    } else if (parent) {
        [nudge willMoveToParentViewController:nil];
        [nudge.view removeFromSuperview];
        [nudge removeFromParentViewController];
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
        SPKTestFlightNudgeClass = SPKResolveIGClass(@"IGCoreRootTestFlightNagPlugin.TestFlightUpdateNudgeViewController");
        if (SPKTestFlightNudgeClass)
            %init(SPKHideTestFlightNudge, SPKTestFlightNudgeViewController = SPKTestFlightNudgeClass);
    }
}

