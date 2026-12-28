#import "../../Utils.h"

@interface IGDirectThreadCallMenuEntry : NSObject
- (NSInteger)callType;
@end

static BOOL SPKHidesAudioCall(void) {
    return [SPKUtils getBoolPref:@"msgs_hide_audio_call_btn"];
}

static BOOL SPKHidesVideoCall(void) {
    return [SPKUtils getBoolPref:@"msgs_hide_video_call_btn"];
}

static BOOL SPKShouldHideDirectCallButton(UIView *button) {
    if (![button isKindOfClass:NSClassFromString(@"IGDirectCallButton")])
        return NO;
    NSString *identifier = button.accessibilityIdentifier;
    if ([identifier isEqualToString:@"audio-call"])
        return SPKHidesAudioCall();
    if ([identifier isEqualToString:@"video-chat"])
        return SPKHidesVideoCall();
    return NO;
}

// The single button that opens a menu with both calls.
static BOOL SPKShouldHideDirectCallMenuButton(UIView *button) {
    return SPKHidesAudioCall() && SPKHidesVideoCall() &&
           [SPKUtils control:(UIControl *)button hasTapActionContaining:@"_didTapConsolidatedCallingButton"];
}

static BOOL SPKViewContainsHiddenDirectCallButton(UIView *rootView) {
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:rootView];
    while (queue.count > 0) {
        UIView *view = queue.firstObject;
        [queue removeObjectAtIndex:0];
        if (SPKShouldHideDirectCallButton(view))
            return YES;
        [queue addObjectsFromArray:view.subviews];
    }
    return NO;
}

static NSArray<UIBarButtonItem *> *SPKFilterHiddenDirectCallBarButtonItems(NSArray<UIBarButtonItem *> *items) {
    if (items.count == 0)
        return items;

    return [items filteredArrayUsingPredicate:
                      [NSPredicate predicateWithBlock:^BOOL(UIBarButtonItem *item, NSDictionary *_) {
                          return !SPKShouldHideDirectCallButton(item.customView) && !SPKShouldHideDirectCallMenuButton(item.customView);
                      }]];
}

static void SPKRepackNavigationBarPlatters(UIView *container) {
    NSMutableArray<UIView *> *platters = [NSMutableArray array];
    for (UIView *subview in container.subviews) {
        if ([NSStringFromClass(subview.class) isEqualToString:@"_UINavigationBarPlatterView"]) {
            [platters addObject:subview];
        }
    }

    CGFloat hiddenWidth = 0.0;
    NSMutableArray<UIView *> *visiblePlatters = [NSMutableArray array];
    for (UIView *platter in platters) {
        if (SPKViewContainsHiddenDirectCallButton(platter)) {
            hiddenWidth += CGRectGetWidth(platter.frame);
            platter.hidden = YES;
        } else {
            platter.hidden = NO;
            [visiblePlatters addObject:platter];
        }
    }

    for (UIView *platter in visiblePlatters) {
        platter.transform = (hiddenWidth > 0.0 && CGRectGetMinX(platter.frame) >= 60.0)
                                ? CGAffineTransformMakeTranslation(hiddenWidth, 0.0)
                                : CGAffineTransformIdentity;
    }
}

%group SPKHideDirectCallButtonsHooks

%hook IGDirectThreadCallButtonsCoordinator

- (void)_didTapAudioButton {
    if (SPKHidesAudioCall())
        return;
    %orig;
}

- (void)_didTapVideoButton {
    if (SPKHidesVideoCall())
        return;
    %orig;
}

// The calls listed in that menu.
- (NSArray *)buttonMenuEntries {
    return [%orig filteredArrayUsingPredicate:
                      [NSPredicate predicateWithBlock:^BOOL(IGDirectThreadCallMenuEntry *entry, NSDictionary *_) {
                          return !([entry callType] == 1 ? SPKHidesAudioCall() : SPKHidesVideoCall());
                      }]];
}

%end

%hook IGDirectCallButton

- (void)didMoveToWindow {
    %orig;
    UIView *button = (UIView *)self;
    if (button.window && SPKShouldHideDirectCallButton(button)) {
        button.hidden = YES;
    }
}

%end

%hook IGTallNavigationBarView

- (void)setRightBarButtonItems:(NSArray<UIBarButtonItem *> *)items {
    %orig(SPKFilterHiddenDirectCallBarButtonItems(items));
}

%end

%hook IGNavigationBar

- (void)layoutSubviews {
    %orig;

    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:(UIView *)self];
    while (queue.count > 0) {
        UIView *view = queue.firstObject;
        [queue removeObjectAtIndex:0];
        if ([NSStringFromClass(view.class) containsString:@"NavigationBarPlatterContainer"]) {
            SPKRepackNavigationBarPlatters(view);
            break;
        }
        [queue addObjectsFromArray:view.subviews];
    }
}

%end

%end

extern "C" void SPKInstallHideDirectCallButtonsHooksIfEnabled(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKHideDirectCallButtonsHooks);
    });
}
