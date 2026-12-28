#import <UIKit/UIKit.h>

#import "../../Utils.h"

static BOOL sSPKInstantsReactionConfirmed = NO;

// Asks once, even when one confirmed step runs through another hooked one.
static void SPKInstantsConfirmReaction(void (^send)(void)) {
    if (sSPKInstantsReactionConfirmed || ![SPKUtils getBoolPref:@"instants_confirm_reaction"]) {
        send();
        return;
    }
    [SPKUtils
        showConfirmation:^{
            sSPKInstantsReactionConfirmed = YES;
            send();
            sSPKInstantsReactionConfirmed = NO;
        }
                   title:@"Send the reaction"
                 message:@"They see it right away."];
}

// The reaction row is only there on someone else's instant.
static BOOL SPKInstantsReactionRowIsVisible(UIView *view, Class rowClass) {
    if (!view || view.hidden || view.alpha < 0.01)
        return NO;
    if ([view isKindOfClass:rowClass])
        return YES;
    for (UIView *subview in view.subviews) {
        if (SPKInstantsReactionRowIsVisible(subview, rowClass))
            return YES;
    }
    return NO;
}

%group SPKInstantsReactionButtonHooks

%hook SPKInstantsReactionRow
- (void)didTapToReact:(id)sender {
    SPKInstantsConfirmReaction(^{
        %orig(sender);
    });
}
%end

%end

%group SPKInstantsReactionDoubleTapHooks

%hook SPKInstantsGestureHandler
- (void)handleBackgroundDoubleTapWithGesture:(UIGestureRecognizer *)gesture {
    Class rowClass = SPKResolveIGClass(@"IGQuickSnapImmersiveViewerInteractionsView.IGQuickSnapImmersiveViewerInteractionsView");
    if (rowClass && !SPKInstantsReactionRowIsVisible(gesture.view.window, rowClass)) {
        %orig;
        return;
    }
    SPKInstantsConfirmReaction(^{
        %orig(gesture);
    });
}
%end

%end

%group SPKInstantsReactionPickerHooks

%hook SPKInstantsInteractions
- (void)emojiPickerTrayViewController:(id)controller didSelectEmoji:(id)emoji fromEmojiView:(id)emojiView fromSearch:(BOOL)fromSearch {
    SPKInstantsConfirmReaction(^{
        %orig(controller, emoji, emojiView, fromSearch);
    });
}
%end

%end

%group SPKInstantsReactionReplyHooks

%hook SPKInstantsComposer
- (void)inputView:(id)inputView didTapEmojiQuickReactionButton:(id)button {
    SPKInstantsConfirmReaction(^{
        %orig(inputView, button);
    });
}
%end

%end

extern "C" void SPKInstallInstantsReactionConfirmHooksIfEnabled(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        Class row = SPKResolveIGClass(@"IGQuickSnapImmersiveViewerInteractionsView.IGQuickSnapImmersiveViewerInteractionsView");
        if (row) {
            %init(SPKInstantsReactionButtonHooks, SPKInstantsReactionRow = row);
        }
        Class gestureHandler = SPKResolveIGClass(@"IGQuickSnapConsumptionGestureHandler.IGQuickSnapConsumptionGestureHandlerController");
        if (gestureHandler) {
            %init(SPKInstantsReactionDoubleTapHooks, SPKInstantsGestureHandler = gestureHandler);
        }
        Class interactions = SPKResolveIGClass(@"IGQuickSnapConsumptionInteractions.IGQuickSnapConsumptionInteractionsController");
        if (interactions) {
            %init(SPKInstantsReactionPickerHooks, SPKInstantsInteractions = interactions);
        }
        Class composer = SPKResolveIGClass(@"IGQuickSnapConsumptionComposer.IGQuickSnapConsumptionComposerController");
        if (composer) {
            %init(SPKInstantsReactionReplyHooks, SPKInstantsComposer = composer);
        }
    });
}
