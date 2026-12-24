// A badge that says whether this profile follows the account, placed under its numbers.

#import "../../AssetUtils.h"
#import "../../InstagramHeaders.h"
#import "../../Networking/SPKInstagramAPI.h"
#import "../../Shared/Account/SPKAccountManager.h"
#import "../../Shared/UI/SPKChrome.h"
#import "../../Utils.h"
#import "FollowIndicator.h"
#import <objc/runtime.h>

NSNotificationName const SPKFollowIndicatorDidChangeNotification = @"SPKFollowIndicatorDidChangeNotification";

static NSInteger const kSPKFollowBadgeTag = 99788;
static const void *kSPKFollowStatusAssocKey = &kSPKFollowStatusAssocKey;
static const void *kSPKFollowProfilePKAssocKey = &kSPKFollowProfilePKAssocKey;
static const void *kSPKFollowFetchPKAssocKey = &kSPKFollowFetchPKAssocKey;
static const void *kSPKFollowBadgeSpecAssocKey = &kSPKFollowBadgeSpecAssocKey;

// "off", "text", "icon" or "icontext". Without a value, follows the older on/off setting.
static NSString *SPKFollowIndicatorMode(void) {
    NSString *mode = [SPKUtils getStringPref:@"profile_follow_indicator_mode"];
    if (mode.length > 0)
        return mode;
    return [SPKUtils getBoolPref:@"profile_follow_indicator"] ? @"text" : @"off";
}

static BOOL SPKFollowIndicatorEnabled(void) {
    return ![SPKFollowIndicatorMode() isEqualToString:@"off"];
}

static BOOL SPKFollowIndicatorShowsIcon(void) {
    NSString *mode = SPKFollowIndicatorMode();
    return [mode isEqualToString:@"icon"] || [mode isEqualToString:@"icontext"];
}

static BOOL SPKFollowIndicatorShowsText(void) {
    NSString *mode = SPKFollowIndicatorMode();
    return [mode isEqualToString:@"text"] || [mode isEqualToString:@"icontext"];
}

// Colors are off by default. Without a value, follows the older on/off setting.
static BOOL SPKFollowIndicatorColorful(void) {
    id value = SPKPreferenceObjectForKey(@"profile_follow_indicator_colorful");
    if (value == nil)
        return [SPKUtils getBoolPref:@"profile_follow_indicator"];
    return [value boolValue];
}

// Green or red with colors, Instagram's gray otherwise.
static UIColor *SPKFollowIndicatorColor(BOOL followsYou) {
    if (!SPKFollowIndicatorColorful())
        return [SPKUtils SPKColor_InstagramSecondaryText];
    return followsYou ? [UIColor colorWithRed:0.30 green:0.75 blue:0.40 alpha:1.0]
                      : [UIColor colorWithRed:0.85 green:0.30 blue:0.30 alpha:1.0];
}

// The answer is shown at once, and checked again after this long.
static NSTimeInterval const kSPKFollowStatusFreshInterval = 60.0;

// The answer depends on both accounts.
static NSString *SPKFollowStatusKey(NSString *viewerPK, NSString *profilePK) {
    return [NSString stringWithFormat:@"%@|%@", viewerPK, profilePK];
}

// The answers already known, with their date.
static NSMutableDictionary<NSString *, NSNumber *> *SPKFollowStatusCache(void) {
    static NSMutableDictionary *cache;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        cache = [NSMutableDictionary dictionary];
    });
    return cache;
}

static NSMutableDictionary<NSString *, NSDate *> *SPKFollowStatusFetchDates(void) {
    static NSMutableDictionary *dates;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dates = [NSMutableDictionary dictionary];
    });
    return dates;
}

static BOOL SPKFollowStatusIsFresh(NSString *key) {
    NSDate *fetched = SPKFollowStatusFetchDates()[key];
    return fetched && -fetched.timeIntervalSinceNow < kSPKFollowStatusFreshInterval;
}

// The place of the badge on each profile.
static NSMapTable *SPKFollowContainerForController(void) {
    static NSMapTable *table;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        table = [NSMapTable weakToWeakObjectsMapTable];
    });
    return table;
}

static NSNumber *SPKGetFollowStatus(id controller) {
    return objc_getAssociatedObject(controller, kSPKFollowStatusAssocKey);
}

static void SPKSetFollowStatus(id controller, NSNumber *status) {
    objc_setAssociatedObject(controller, kSPKFollowStatusAssocKey, status, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static NSString *SPKGetFollowProfilePK(id controller) {
    return objc_getAssociatedObject(controller, kSPKFollowProfilePKAssocKey);
}

static void SPKSetFollowProfilePK(id controller, NSString *pk) {
    objc_setAssociatedObject(controller, kSPKFollowProfilePKAssocKey, pk, OBJC_ASSOCIATION_COPY_NONATOMIC);
}

static NSString *SPKGetFollowFetchPK(id controller) {
    return objc_getAssociatedObject(controller, kSPKFollowFetchPKAssocKey);
}

static void SPKSetFollowFetchPK(id controller, NSString *pk) {
    objc_setAssociatedObject(controller, kSPKFollowFetchPKAssocKey, pk, OBJC_ASSOCIATION_COPY_NONATOMIC);
}

static id SPKProfileUser(UIViewController *controller) {
    @try {
        return [(id)controller valueForKey:@"user"];
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

// What the badge looks like, so it is rebuilt only when that changes.
static NSString *SPKFollowBadgeSpec(BOOL followsYou) {
    return [NSString stringWithFormat:@"%@|%d|%d",
                                      SPKFollowIndicatorMode(),
                                      followsYou ? 1 : 0,
                                      SPKFollowIndicatorColorful() ? 1 : 0];
}

static void SPKCollectStatLabels(UIView *view, UIView *badge, NSMutableArray<UILabel *> *labels) {
    for (UIView *subview in view.subviews) {
        if (subview == badge || subview.hidden)
            continue;
        if ([subview isKindOfClass:[UILabel class]])
            [labels addObject:(UILabel *)subview];
        else
            SPKCollectStatLabels(subview, badge, labels);
    }
}

// Under the numbers, even when the name takes two lines.
static void SPKAnchorFollowBadgeBelowStats(UIView *badge, UIView *container) {
    static const void *kAnchoredLabelsKey = &kAnchoredLabelsKey;
    NSHashTable *anchored = objc_getAssociatedObject(badge, kAnchoredLabelsKey);
    if (!anchored) {
        anchored = [NSHashTable weakObjectsHashTable];
        objc_setAssociatedObject(badge, kAnchoredLabelsKey, anchored, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    NSMutableArray<UILabel *> *labels = [NSMutableArray array];
    SPKCollectStatLabels(container, badge, labels);

    NSMutableArray<NSLayoutConstraint *> *constraints = [NSMutableArray array];
    for (UILabel *label in labels) {
        if ([anchored containsObject:label])
            continue;
        [anchored addObject:label];
        [constraints addObject:[badge.topAnchor constraintGreaterThanOrEqualToAnchor:label.bottomAnchor constant:4.0]];
    }
    if (constraints.count > 0)
        [NSLayoutConstraint activateConstraints:constraints];
}

static void SPKRenderFollowBadge(UIViewController *controller, UIView *container) {
    if (!container)
        return;

    UIView *existing = [container viewWithTag:kSPKFollowBadgeTag];
    NSNumber *status = SPKGetFollowStatus(controller);

    // No answer, or the option is off: removes the badge.
    if (!status || !SPKFollowIndicatorEnabled()) {
        [existing removeFromSuperview];
        return;
    }

    BOOL followsYou = status.boolValue;
    NSString *spec = SPKFollowBadgeSpec(followsYou);
    if (existing) {
        NSString *existingSpec = objc_getAssociatedObject(existing, kSPKFollowBadgeSpecAssocKey);
        if ([existingSpec isEqualToString:spec]) {
            // Already there: only its place can change.
            SPKAnchorFollowBadgeBelowStats(existing, container);
            return;
        }
        [existing removeFromSuperview];
    }

    UIColor *accent = SPKFollowIndicatorColor(followsYou);

    UIImage *icon = nil;
    if (SPKFollowIndicatorShowsIcon()) {
        NSString *iconName = followsYou ? @"circle_check" : @"circle_xmark";
        UIImage *raw = [SPKAssetUtils instagramIconNamed:iconName
                                               pointSize:12.0
                                           renderingMode:UIImageRenderingModeAlwaysTemplate];
        // A missing icon would leave a gap.
        if (raw && raw.size.width > 0.0 && raw.size.height > 0.0)
            icon = raw;
    }

    NSString *text = nil;
    if (SPKFollowIndicatorShowsText())
        text = followsYou ? @"FOLLOWING YOU" : @"NOT FOLLOWING YOU";

    if (!icon && text.length == 0)
        return;

    SPKChromeLabel *badge = [[SPKChromeLabel alloc] initWithText:text
                                                           icon:icon
                                                           font:[UIFont systemFontOfSize:11.0 weight:UIFontWeightMedium]
                                                          color:accent];
    badge.tag = kSPKFollowBadgeTag;
    objc_setAssociatedObject(badge, kSPKFollowBadgeSpecAssocKey, spec, OBJC_ASSOCIATION_COPY_NONATOMIC);

    [container addSubview:badge];
    // A small space below, given up when there is no room.
    NSLayoutConstraint *bottom = [badge.bottomAnchor constraintEqualToAnchor:container.bottomAnchor constant:-8.0];
    bottom.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        [badge.leadingAnchor constraintEqualToAnchor:container.leadingAnchor],
        bottom
    ]];
    SPKAnchorFollowBadgeBelowStats(badge, container);
}

// Draws the badge when the answer arrives. Only on a profile still on screen.
static void SPKNudgeFollowIndicator(UIViewController *controller) {
    UIView *container = [SPKFollowContainerForController() objectForKey:controller];
    if (container.window)
        [container setNeedsLayout];
}

// `key` names both accounts, so a late answer is never used for another one.
static void SPKFetchFollowStatus(UIViewController *controller, NSString *profilePK, NSString *key) {
    SPKSetFollowFetchPK(controller, key);

    __weak UIViewController *weakController = controller;
    NSString *requestedPK = key.copy;
    NSString *path = [NSString stringWithFormat:@"friendships/show/%@/", profilePK];

    [SPKInstagramAPI sendRequestWithMethod:@"GET"
                                      path:path
                                      body:nil
                                completion:^(NSDictionary *response, NSError *error) {
                                    dispatch_async(dispatch_get_main_queue(), ^{
                                        UIViewController *strongController = weakController;
                                        if (!strongController)
                                            return;

                                        // Another request has started since.
                                        if (![SPKGetFollowFetchPK(strongController) isEqualToString:requestedPK])
                                            return;
                                        SPKSetFollowFetchPK(strongController, nil);

                                        // The profile changed in the meantime.
                                        if (error || !response ||
                                            ![SPKGetFollowProfilePK(strongController) isEqualToString:requestedPK])
                                            return;

                                        NSNumber *followsYou = @([response[@"followed_by"] boolValue]);
                                        SPKFollowStatusCache()[requestedPK] = followsYou;
                                        SPKFollowStatusFetchDates()[requestedPK] = [NSDate date];
                                        SPKSetFollowStatus(strongController, followsYou);
                                        SPKNudgeFollowIndicator(strongController);
                                    });
                                }];
}

// Finds whose profile it is, and asks once if needed.
static void SPKRefreshFollowIndicator(UIViewController *controller) {
    // The badge is not removed right away: Instagram empties the profile for a moment while it
    // refreshes, and the badge would flash.
    if (!SPKFollowIndicatorEnabled())
        return;

    NSString *profilePK = [SPKUtils pkFromIGUser:SPKProfileUser(controller)];
    NSString *currentPK = [SPKUtils currentUserPK];

    // Your own profile, or an unknown one.
    if (profilePK.length == 0 || currentPK.length == 0 || [profilePK isEqualToString:currentPK]) {
        SPKSetFollowProfilePK(controller, nil);
        SPKSetFollowStatus(controller, nil);
        return;
    }

    NSString *key = SPKFollowStatusKey(currentPK, profilePK);

    // Another profile, or another account.
    if (![SPKGetFollowProfilePK(controller) isEqualToString:key]) {
        SPKSetFollowProfilePK(controller, key);
        SPKSetFollowStatus(controller, nil);
    }

    // Shows the known answer while it is checked again.
    NSNumber *cached = SPKFollowStatusCache()[key];
    if (cached && ![SPKGetFollowStatus(controller) isEqual:cached]) {
        SPKSetFollowStatus(controller, cached);
        SPKNudgeFollowIndicator(controller);
    }

    if (cached && SPKFollowStatusIsFresh(key))
        return;

    if (![SPKGetFollowFetchPK(controller) isEqualToString:key])
        SPKFetchFollowStatus(controller, profilePK, key);
}

%group SPKFollowIndicatorHooks

%hook IGProfileViewController

// The profile has arrived or changed. One opened from a link or a mention arrives after its page.
- (void)_userWasUpdated:(id)user avoidAdditionalFetch:(BOOL)avoidsFetch {
    %orig;
    if (!SPKFollowIndicatorEnabled())
        return;
    // The profile may not be on screen yet, so it is read a moment later.
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (weakSelf)
            SPKRefreshFollowIndicator((UIViewController *)weakSelf);
    });
}

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    if (SPKFollowIndicatorEnabled())
        SPKRefreshFollowIndicator((UIViewController *)self);
}

%end

// The numbers of the profile are in place here, so the badge is added now.
%hook _TtC23IGProfileHeaderIdentity38IGProfileHeaderStatButtonContainerView

- (void)layoutSubviews {
    %orig;

    UIViewController *controller = [SPKUtils nearestViewControllerForView:(UIView *)self];
    if (![controller isKindOfClass:%c(IGProfileViewController)])
        return;

    [SPKFollowContainerForController() setObject:(UIView *)self forKey:controller];
    SPKRenderFollowBadge(controller, (UIView *)self);
}

%end

%end

void SPKInstallFollowIndicatorHooksIfEnabled(void) {
    if (!SPKFollowIndicatorEnabled())
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKFollowIndicatorHooks);

        // Forgets the answers of the previous account.
        [[NSNotificationCenter defaultCenter] addObserverForName:SPKAccountDidChangeNotification
                                                          object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:^(__unused NSNotification *note) {
            [SPKFollowStatusCache() removeAllObjects];
            [SPKFollowStatusFetchDates() removeAllObjects];
        }];

        // Updates open profiles when the look changes.
        [[NSNotificationCenter defaultCenter] addObserverForName:SPKFollowIndicatorDidChangeNotification
                                                          object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:^(__unused NSNotification *note) {
            NSMapTable *map = SPKFollowContainerForController();
            for (UIViewController *controller in [[map keyEnumerator] allObjects]) {
                UIView *container = [map objectForKey:controller];
                SPKRenderFollowBadge(controller, container);
            }
        }];
    });
}
