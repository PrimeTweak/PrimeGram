// Holding a tab opens what was chosen for it in Tab editor.

#import <objc/runtime.h>
#import <substrate.h>

#import "../../InstagramHeaders.h"
#import "../../Shared/Gallery/SPKGalleryViewController.h"
#import "../../Shared/Navigation/SPKTabConfiguration.h"
#import "../../Shared/Navigation/SPKTabHold.h"
#import "../../Shared/UI/SPKButtonMenu.h"
#import "../../Shared/UI/SPKLibraryMenu.h"
#import "../../Utils.h"

FOUNDATION_EXPORT void SPKOpenCopiedLink(void);

static const void *kSPKTabHoldGestureKey = &kSPKTabHoldGestureKey;
static const NSTimeInterval kSPKTabHoldDuration = 0.5;

// A light vibration when a shortcut opens. It follows the option that turns vibrations off.
static void SPKFireShortcutHaptic(void) {
    if (![SPKUtils getBoolPref:@"tools_shortcut_haptics"])
        return;
    UIImpactFeedbackGenerator *generator = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [generator prepare];
    [generator impactOccurred];
}

// Recognized by the identifier first, since the name changes with the language.
static NSString *SPKTabOfButton(UIView *button) {
    NSString *identifier = button.accessibilityIdentifier ?: @"";
    NSString *name = [NSString stringWithFormat:@"%@ %@", identifier, button.accessibilityLabel ?: @""].lowercaseString;
    NSArray<NSArray *> *tabs = @[
        @[ @"mainfeed-tab", SPKTabIdentifierFeed, @[ @"mainfeed", @"home" ] ],
        @[ @"reels-tab", SPKTabIdentifierClips, @[ @"clips", @"reels" ] ],
        @[ @"direct-inbox-tab", SPKTabIdentifierDirect, @[ @"direct", @"inbox", @"message" ] ],
        @[ @"camera-tab", SPKTabIdentifierCreate, @[ @"create" ] ],
        @[ @"explore-tab", SPKTabIdentifierSearch, @[ @"explore", @"search" ] ],
        @[ @"profile-tab", SPKTabIdentifierProfile, @[ @"profile", @"tab_avatar" ] ]
    ];
    for (NSArray *tab in tabs) {
        if ([identifier isEqualToString:tab[0]])
            return tab[1];
    }
    for (NSArray *tab in tabs) {
        for (NSString *word in tab[2]) {
            if ([name containsString:word])
                return tab[1];
        }
    }
    return nil;
}

@interface SPKTabHoldTarget : NSObject
@end

@implementation SPKTabHoldTarget

+ (instancetype)shared {
    static SPKTabHoldTarget *target;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        target = [SPKTabHoldTarget new];
    });
    return target;
}

- (void)tabHeld:(UILongPressGestureRecognizer *)hold {
    if (hold.state != UIGestureRecognizerStateBegan)
        return;

    NSString *action = SPKTabHoldAction(SPKTabOfButton(hold.view));
    // It vibrates only when there is something to open.
    if ([action isEqualToString:SPKTabHoldCopiedLink]) {
        SPKOpenCopiedLink();
        return;
    }
    SPKFireShortcutHaptic();
    if ([action isEqualToString:SPKTabHoldPrimeGram])
        [SPKUtils showSettingsVC:hold.view.window];
    else if ([action isEqualToString:SPKTabHoldGallery])
        [SPKGalleryViewController presentGallery];
    else if ([action isEqualToString:SPKTabHoldLibrary])
        SPKOpenMenuNextToView(hold.view, @"Library", SPKLibraryMenuActions());
}

@end

static UILongPressGestureRecognizer *SPKAddTabHold(UIView *button) {
    UILongPressGestureRecognizer *hold = [[UILongPressGestureRecognizer alloc] initWithTarget:[SPKTabHoldTarget shared] action:@selector(tabHeld:)];
    hold.minimumPressDuration = kSPKTabHoldDuration;
    hold.cancelsTouchesInView = YES;
    hold.delaysTouchesBegan = YES;
    hold.delaysTouchesEnded = YES;
    for (UIGestureRecognizer *existing in button.gestureRecognizers)
        [existing requireGestureRecognizerToFail:hold];
    [button addGestureRecognizer:hold];
    objc_setAssociatedObject(button, kSPKTabHoldGestureKey, hold, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return hold;
}

static void SPKApplyTabHold(UIView *button) {
    NSString *tab = SPKTabOfButton(button);
    NSString *action = tab ? SPKTabHoldAction(tab) : SPKTabHoldInstagram;
    // Explore opens the copied link from Instagram's own long press.
    BOOL onExplore = [tab isEqualToString:SPKTabIdentifierSearch] && [action isEqualToString:SPKTabHoldCopiedLink];
    BOOL ours = !onExplore && ![action isEqualToString:SPKTabHoldInstagram];
    UILongPressGestureRecognizer *hold = objc_getAssociatedObject(button, kSPKTabHoldGestureKey);
    if (!ours && !hold.enabled)
        return;
    if (!hold)
        hold = SPKAddTabHold(button);
    hold.enabled = ours;
    // Instagram's own long press would open at the same time.
    for (UIGestureRecognizer *gesture in button.gestureRecognizers) {
        if (gesture != hold && [gesture isKindOfClass:[UILongPressGestureRecognizer class]])
            gesture.enabled = !ours;
    }
}

%group SPKSettingsShortcutsHooks

%hook IGTabBarButton

- (void)setAccessibilityIdentifier:(NSString *)identifier {
    %orig;
    [self setNeedsLayout];
}

- (void)setAccessibilityLabel:(NSString *)label {
    %orig;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    %orig;
    SPKApplyTabHold(self);
}

- (void)didMoveToWindow {
    %orig;
    [[NSNotificationCenter defaultCenter] removeObserver:self name:SPKTabHoldDidChangeNotification object:nil];
    if (self.window)
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(setNeedsLayout) name:SPKTabHoldDidChangeNotification object:nil];
}
%end


%end

void SPKInstallSettingsShortcutsHooksIfNeeded(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKSettingsShortcutsHooks);
    });
}
