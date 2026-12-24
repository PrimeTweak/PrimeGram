#import <objc/runtime.h>
#import <substrate.h>

#import "../../Utils.h"
#import "ExternalShareOptionHiding.h"

// Muse is Instagram's AI app, called "Hatch" inside the code. A change applies right away.

static NSString *const kSPKHideMuseShareSheetKey = @"general_hide_muse_share_sheet";
static NSString *const kSPKHideMuseProfileButtonKey = @"general_hide_muse_profile_button";

static BOOL SPKHideMuseShareSheetEnabled(void) {
    return [SPKUtils getBoolPref:kSPKHideMuseShareSheetKey];
}

static BOOL SPKHideMuseProfileButtonEnabled(void) {
    return [SPKUtils getBoolPref:kSPKHideMuseProfileButtonKey];
}

#pragma mark - Share sheet

// Muse among the people of the share sheet: not in the list, and not found by the search.
static BOOL (*orig_museGridTargetIsHidden)(id, SEL) = NULL;
static BOOL replaced_museGridTargetIsHidden(id self, SEL _cmd) {
    if (SPKHideMuseShareSheetEnabled()) {
        return YES;
    }
    return orig_museGridTargetIsHidden(self, _cmd);
}

static BOOL (*orig_museGridTargetMatchesSearch)(id, SEL, id) = NULL;
static BOOL replaced_museGridTargetMatchesSearch(id self, SEL _cmd, id query) {
    if (SPKHideMuseShareSheetEnabled())
        return NO;
    return orig_museGridTargetMatchesSearch(self, _cmd, query);
}

// Muse in the row of apps, recognized by a name that is the same in every language.
static BOOL SPKHideMuseIsMuseShareOption(NSString *loggingName) {
    return [loggingName isEqualToString:@"muse"] || [loggingName isEqualToString:@"hatch"] ||
           [loggingName hasPrefix:@"muse_"] || [loggingName hasPrefix:@"hatch_"];
}

static void (*orig_shareOptionsViewLayoutSubviews)(UIView *, SEL) = NULL;
static void replaced_shareOptionsViewLayoutSubviews(UIView *self, SEL _cmd) {
    orig_shareOptionsViewLayoutSubviews(self, _cmd);
    if (!SPKHideMuseShareSheetEnabled())
        return;
    SPKExternalShareOptionsViewCollapseMatching(self, ^BOOL(NSString *loggingName) {
        return SPKHideMuseIsMuseShareOption(loggingName);
    });
}

#pragma mark - Profile navigation bar

static BOOL SPKHideMuseControlTargetsMuse(UIControl *control) {
    for (id target in control.allTargets) {
        NSArray<NSString *> *actions = [control actionsForTarget:target forControlEvent:control.allControlEvents];
        for (NSString *action in actions) {
            if ([action isEqualToString:@"onMuseButtonTapped"])
                return YES;
        }
    }
    return NO;
}

// The Muse button, recognized by its tap action.
static BOOL SPKHideMuseViewIsMuseButton(UIView *view, NSUInteger depth) {
    if (!view || depth > 3)
        return NO;
    if ([view isKindOfClass:UIControl.class] && SPKHideMuseControlTargetsMuse((UIControl *)view))
        return YES;
    for (UIView *subview in view.subviews) {
        if (SPKHideMuseViewIsMuseButton(subview, depth + 1))
            return YES;
    }
    return NO;
}

static BOOL SPKHideMuseBarItemIsMuse(id item) {
    if (![item isKindOfClass:UIBarButtonItem.class])
        return NO;
    UIBarButtonItem *barItem = item;
    if (barItem.action && [NSStringFromSelector(barItem.action) isEqualToString:@"onMuseButtonTapped"])
        return YES;
    return SPKHideMuseViewIsMuseButton(barItem.customView, 0);
}

static id (*orig_profileNavGenerateBarButtonItems)(id, SEL, id, long long) = NULL;
static id replaced_profileNavGenerateBarButtonItems(id self, SEL _cmd, id items, long long placement) {
    id result = orig_profileNavGenerateBarButtonItems(self, _cmd, items, placement);
    if (!SPKHideMuseProfileButtonEnabled() || ![result isKindOfClass:NSArray.class])
        return result;
    NSArray *list = result;
    NSIndexSet *muse = [list indexesOfObjectsPassingTest:^BOOL(id item, NSUInteger idx, BOOL *stop) {
        return SPKHideMuseBarItemIsMuse(item);
    }];
    if (muse.count == 0)
        return result;
    NSMutableArray *filtered = [list mutableCopy];
    [filtered removeObjectsAtIndexes:muse];
    return [filtered copy];
}

// Instagram sometimes adds the button later, so it is also hidden in place.
static const void *kSPKHideMuseButtonStateKey = &kSPKHideMuseButtonStateKey;

static void (*orig_badgedButtonLayoutSubviews)(UIView *, SEL) = NULL;
static void replaced_badgedButtonLayoutSubviews(UIView *self, SEL _cmd) {
    orig_badgedButtonLayoutSubviews(self, _cmd);
    NSNumber *state = objc_getAssociatedObject(self, kSPKHideMuseButtonStateKey);
    if (!SPKHideMuseProfileButtonEnabled()) {
        // Shows it again when the option was turned off.
        if (state.boolValue && self.hidden)
            self.hidden = NO;
        return;
    }
    if (!state) {
        state = @(SPKHideMuseViewIsMuseButton(self, 0));
        // The answer is kept only once the button has its action.
        BOOL wired = NO;
        for (UIView *subview in self.subviews) {
            if ([subview isKindOfClass:UIControl.class] && ((UIControl *)subview).allTargets.count > 0)
                wired = YES;
        }
        if (wired || state.boolValue)
            objc_setAssociatedObject(self, kSPKHideMuseButtonStateKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (state.boolValue && !self.hidden) {
        self.hidden = YES;
    }
}

#pragma mark - Install

static void SPKHideMuseHook(NSString *className, SEL selector, void *replacement, void **original) {
    Class cls = SPKResolveIGClass(className);
    if (cls && class_getInstanceMethod(cls, selector))
        MSHookMessageEx(cls, selector, (IMP)replacement, (IMP *)original);
}

void SPKInstallHideMuseHooksIfNeeded(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSString *gridTarget = @"IGExternalShareOptions.IGExternalShareHatchGridTarget";
        SPKHideMuseHook(gridTarget, @selector(isHiddenFromDefaultList), (void *)replaced_museGridTargetIsHidden, (void **)&orig_museGridTargetIsHidden);
        SPKHideMuseHook(gridTarget, @selector(matchesSearchQuery:), (void *)replaced_museGridTargetMatchesSearch, (void **)&orig_museGridTargetMatchesSearch);
        SPKHideMuseHook(@"IGExternalShareOptions.IGExternalShareOptionsView", @selector(layoutSubviews), (void *)replaced_shareOptionsViewLayoutSubviews, (void **)&orig_shareOptionsViewLayoutSubviews);
        SPKHideMuseHook(@"IGProfileNavigation.IGProfileNavigationItemsController", @selector(generateBarButtonItems:placement:), (void *)replaced_profileNavGenerateBarButtonItems, (void **)&orig_profileNavGenerateBarButtonItems);
        SPKHideMuseHook(@"IGProfileNavigation.IGBadgedNavigationButton", @selector(layoutSubviews), (void *)replaced_badgedButtonLayoutSubviews, (void **)&orig_badgedButtonLayoutSubviews);
    });
}
