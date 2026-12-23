#import "../../Shared/Messages/SPKDirectReflection.h"
#import "../../Utils.h"

// Instagram decides again each time it fills, lays out or mutes a chat of the inbox.
static void SPKHideMutedIcon(id cell) {
    UIView *icon = [SPKUtils getBoolPref:@"msgs_hide_muted_icon"] ? SPKDirectValueForSelectorNamed(cell, @"muteIcon") : nil;
    if ([icon isKindOfClass:UIView.class] && !icon.hidden)
        icon.hidden = YES;
}

%group SPKHideMutedIconHooks

%hook IGDirectInboxThreadCell
- (void)configureWithUserSession:(id)userSession viewModel:(id)viewModel analyticsConfiguration:(id)analyticsConfiguration profilePictureImageReconciler:(id)reconciler {
    %orig;
    SPKHideMutedIcon(self);
}

- (void)setOptimisticallyMuted:(BOOL)muted {
    %orig;
    SPKHideMutedIcon(self);
}

// Before Instagram's layout, which keeps no room for a hidden icon.
- (void)layoutSubviews {
    SPKHideMutedIcon(self);
    %orig;
}
%end

%end

void SPKInstallHideMutedIconHooksIfEnabled(void) {
    if (![SPKUtils getBoolPref:@"msgs_hide_muted_icon"])
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKHideMutedIconHooks,
                       IGDirectInboxThreadCell = SPKResolveIGClass(@"IGDirectInboxThreadCellUI.IGDirectInboxThreadCell", @"IGDirectInboxThreadCell"));
    });
}
