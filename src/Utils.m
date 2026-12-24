#import "Utils.h"
#import <os/log.h>
#import "App/SPKCore.h"
#import "App/SPKStabilityGuard.h"
#import "AssetUtils.h"
#import "Settings/SPKPreferenceAvailability.h"
#import "Settings/SPKPreferences.h"
#import "Shared/Account/SPKAccountManager.h"
#import "Shared/Gallery/SPKGalleryLockViewController.h"
#import "Shared/Gallery/SPKGalleryPaths.h"
#import "Shared/MediaPreview/SPKMediaCacheManager.h"
#import "Shared/Settings/SPKSettingsLockManager.h"
#import "Shared/UI/SPKIGAlertPresenter.h"
#import "Shared/Messages/SPKDirectUserResolver.h"
#import "Shared/UI/SPKMediaChrome.h"
#import "Networking/SPKInstagramAPI.h"
#import "Shared/UI/SPKNotificationCenter.h"
#import "Shared/UI/SPKDialog.h"
#import <objc/message.h>
#import <objc/runtime.h>

NSString *const kSPKPrefPerAccountSettings = @"general_per_account_settings";
NSNotificationName const SPKHideExploreGridPreferenceDidChangeNotification = @"SPKHideExploreGridPreferenceDidChangeNotification";

// In OpenPostNativePush.x: keeps the Home feed in place when the tweak opens a link.
FOUNDATION_EXPORT void SPKOpenPostArmRouterHomeGuard(void);

// An invisible screen placed under a profile, so the profile opens and closes with Instagram's
// own navigation. The screen behind stays visible and keeps running.
@interface SPKProfilePushHostViewController : UIViewController
@property (nonatomic, assign) BOOL didPush;
/// Runs when the profile is closed and the screen behind is active again.
@property (nonatomic, copy, nullable) void (^onDismiss)(void);
@end

@implementation SPKProfilePushHostViewController

// Instagram would otherwise draw a second bar over the visible screen.
- (BOOL)prefersNavigationBarHidden {
    return YES;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.clearColor;
    self.view.opaque = NO;
}

// Shown only once the profile is closed. It then leaves too, without animation.
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (self.didPush && self.navigationController.viewControllers.count == 1) {
        void (^onDismiss)(void) = self.onDismiss;
        self.onDismiss = nil;
        [self.presentingViewController dismissViewControllerAnimated:NO
                                                          completion:^{
                                                              if (onDismiss)
                                                                  onDismiss();
                                                          }];
    }
}

@end

// Instagram's navigation class ignores the style it is given, so this subclass, created at
// launch, always stays over the current screen.
static Class SPKProfilePushNavigationClass(void) {
    static Class navClass = Nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        Class base = objc_getClass("IGNavigationController");
        if (!base)
            return;
        navClass = objc_allocateClassPair(base, "SPKProfilePushNavigationController", 0);
        if (!navClass) {
            // Already registered by an earlier load; reuse it.
            navClass = objc_getClass("SPKProfilePushNavigationController");
            return;
        }
        IMP style = imp_implementationWithBlock(^NSInteger(id _self) {
            return UIModalPresentationOverFullScreen;
        });
        class_addMethod(navClass, @selector(modalPresentationStyle), style, "q@:");
        objc_registerClassPair(navClass);
    });
    return navClass;
}

// Tries the readable name first, then the one built for Swift.
Class SPKResolveIGClass(NSString *qualifiedName) {
    Class cls = NSClassFromString(qualifiedName);
    NSArray<NSString *> *parts = [qualifiedName componentsSeparatedByString:@"."];
    if (cls || parts.count != 2)
        return cls;
    NSString *mangled = [NSString stringWithFormat:@"_TtC%lu%@%lu%@", (unsigned long)parts[0].length, parts[0], (unsigned long)parts[1].length, parts[1]];
    return objc_getClass(mangled.UTF8String);
}

Class SPKReelsVerticalUFIClass(void) {
    return SPKResolveIGClass(@"IGSundialViewerVerticalUFI.IGSundialViewerVerticalUFI");
}

Class SPKStoryFullscreenSectionControllerClass(void) {
    return SPKResolveIGClass(@"IGStoryFullscreenSectionController.IGStoryFullscreenSectionController");
}

Class SPKStoryViewerItemSeenReporterClass(void) {
    return SPKResolveIGClass(@"IGStoryViewerItemSeenReporter.IGStoryViewerItemSeenReporter");
}

Class SPKDirectInboxClass(void) {
    return SPKResolveIGClass(@"IGDirectInboxViewController.IGDirectInboxViewController");
}

void SPKLog(NSString *category, NSString *format, ...) {
    va_list args;
    va_start(args, format);
    NSString *message = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    os_log_error(OS_LOG_DEFAULT, "[PrimeGram %{public}@] %{public}@", category, message);
}

static NSNumber *SPKNumericValueForSelector(id target, NSString *selectorName) {
    if (!target || !selectorName.length)
        return nil;

    SEL selector = NSSelectorFromString(selectorName);
    if (![target respondsToSelector:selector])
        return nil;

    NSMethodSignature *signature = [target methodSignatureForSelector:selector];
    const char *returnType = signature.methodReturnType;
    if (!returnType || !returnType[0])
        return nil;

    switch (returnType[0]) {
    case '@': {
        id value = ((id (*)(id, SEL))objc_msgSend)(target, selector);
        if ([value respondsToSelector:@selector(doubleValue)]) {
            return @([value doubleValue]);
        }
        if ([value respondsToSelector:@selector(integerValue)]) {
            return @(((NSInteger (*)(id, SEL))objc_msgSend)(value, @selector(integerValue)));
        }
        return nil;
    }
    case 'd':
        return @(((double (*)(id, SEL))objc_msgSend)(target, selector));
    case 'f':
        return @((double)((float (*)(id, SEL))objc_msgSend)(target, selector));
    case 'q':
        return @((double)((long long (*)(id, SEL))objc_msgSend)(target, selector));
    case 'Q':
        return @((double)((unsigned long long (*)(id, SEL))objc_msgSend)(target, selector));
    case 'i':
        return @((double)((int (*)(id, SEL))objc_msgSend)(target, selector));
    case 'I':
        return @((double)((unsigned int (*)(id, SEL))objc_msgSend)(target, selector));
    case 'l':
        return @((double)((long (*)(id, SEL))objc_msgSend)(target, selector));
    case 'L':
        return @((double)((unsigned long (*)(id, SEL))objc_msgSend)(target, selector));
    case 's':
        return @((double)((short (*)(id, SEL))objc_msgSend)(target, selector));
    case 'S':
        return @((double)((unsigned short (*)(id, SEL))objc_msgSend)(target, selector));
    case 'c':
        return @((double)((char (*)(id, SEL))objc_msgSend)(target, selector));
    case 'C':
        return @((double)((unsigned char (*)(id, SEL))objc_msgSend)(target, selector));
    case 'B':
        return @((double)((BOOL (*)(id, SEL))objc_msgSend)(target, selector));
    default:
        return nil;
    }
}

static id SPKObjectForSelector(id target, NSString *selectorName) {
    if (!target || !selectorName.length)
        return nil;

    SEL selector = NSSelectorFromString(selectorName);
    if (![target respondsToSelector:selector])
        return nil;

    return ((id (*)(id, SEL))objc_msgSend)(target, selector);
}

// In ActionButtonLookupUtils.m.
BOOL SPKKVCKeyIsResolvable(id target, NSString *key);

static id SPKKVCObject(id target, NSString *key) {
    if (!SPKKVCKeyIsResolvable(target, key))
        return nil;

    @try {
        return [target valueForKey:key];
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static NSURL *SPKURLFromStringOrURL(id value) {
    if (!value)
        return nil;

    if ([value isKindOfClass:[NSURL class]]) {
        return value;
    }

    if ([value isKindOfClass:[NSString class]] && [(NSString *)value length] > 0) {
        return [NSURL URLWithString:(NSString *)value];
    }

    return nil;
}

static double SPKDoubleValue(id value) {
    if (!value)
        return 0.0;

    if ([value respondsToSelector:@selector(doubleValue)]) {
        return [value doubleValue];
    }

    return 0.0;
}

static NSInteger SPKIntegerValue(id value) {
    if (!value)
        return 0;

    if ([value respondsToSelector:@selector(integerValue)]) {
        return [value integerValue];
    }

    return 0;
}

static NSArray *SPKArrayFromCollection(id collection) {
    if (!collection ||
        [collection isKindOfClass:[NSDictionary class]] ||
        [collection isKindOfClass:[NSString class]] ||
        [collection isKindOfClass:[NSURL class]]) {
        return nil;
    }

    if ([collection isKindOfClass:[NSArray class]]) {
        return collection;
    }

    if ([collection isKindOfClass:[NSOrderedSet class]]) {
        return [(NSOrderedSet *)collection array];
    }

    if ([collection isKindOfClass:[NSSet class]]) {
        return [(NSSet *)collection allObjects];
    }

    if ([collection conformsToProtocol:@protocol(NSFastEnumeration)]) {
        NSMutableArray *items = [NSMutableArray array];
        for (id item in collection) {
            [items addObject:item];
        }
        return items;
    }

    return nil;
}

static NSString *const kSPKCacheAutoClearModeKey = @"general_cache_auto_clear";
static NSString *const kSPKCacheLastClearedAtKey = @"general_cache_last_cleared_at";

static UIColor *SPKDynamicInstagramColor(CGFloat lightRed,
                                         CGFloat lightGreen,
                                         CGFloat lightBlue,
                                         CGFloat darkRed,
                                         CGFloat darkGreen,
                                         CGFloat darkBlue) {
    return [UIColor colorWithDynamicProvider:^UIColor *_Nonnull(UITraitCollection *_Nonnull traitCollection) {
        BOOL dark = traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
        CGFloat red = dark ? darkRed : lightRed;
        CGFloat green = dark ? darkGreen : lightGreen;
        CGFloat blue = dark ? darkBlue : lightBlue;
        return [UIColor colorWithRed:red / 255.0 green:green / 255.0 blue:blue / 255.0 alpha:1.0];
    }];
}

static UIColor *SPKInstagramPrimaryAccentColor(void) {
    return [UIColor colorWithDynamicProvider:^UIColor *_Nonnull(UITraitCollection *_Nonnull traitCollection) {
        if (traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) {
            return [UIColor colorWithRed:0.408 green:0.557 blue:1.032 alpha:1.0];
        } else {
            return [UIColor colorWithRed:0.270 green:0.367 blue:1.013 alpha:1.0];
        }
    }];
}

static UIColor *SPKInstagramDestructiveColor(void) {
    return [UIColor colorWithDynamicProvider:^UIColor *_Nonnull(UITraitCollection *_Nonnull traitCollection) {
        if (traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) {
            return [UIColor colorWithRed:0.957 green:0.357 blue:0.420 alpha:1.0];
        } else {
            return [UIColor colorWithRed:0.867 green:0.082 blue:0.208 alpha:1.0];
        }
    }];
}

static NSArray *SPKImageVersionsFromPhoto(IGPhoto *photo) {
    if (!photo)
        return nil;

    return SPKArrayFromCollection([SPKUtils getIvarForObj:photo name:"_originalImageVersions"]);
}

static NSArray *SPKVideoVersionsFromVideo(IGVideo *video) {
    if (!video)
        return nil;

    NSArray *versions = SPKArrayFromCollection(SPKObjectForSelector(video, @"videoVersions"));
    if (versions.count > 0)
        return versions;

    versions = SPKArrayFromCollection([SPKUtils getIvarForObj:video name:"_videoVersions"]);
    return versions.count > 0 ? versions : nil;
}

static NSArray<NSDictionary *> *SPKSortedMediaVariantsFromVersions(NSArray *versions) {
    if (![versions isKindOfClass:[NSArray class]] || versions.count == 0) {
        return @[];
    }

    NSMutableArray<NSDictionary *> *variants = [NSMutableArray array];
    NSMutableSet<NSString *> *seenURLs = [NSMutableSet set];

    for (id version in versions) {
        id rawURL = nil;
        id widthValue = nil;
        id heightValue = nil;
        id bandwidthValue = nil;

        if ([version isKindOfClass:[NSDictionary class]]) {
            NSDictionary *dict = (NSDictionary *)version;
            rawURL = dict[@"url"] ?: dict[@"urlString"];
            widthValue = dict[@"width"];
            heightValue = dict[@"height"];
            bandwidthValue = dict[@"bandwidth"];
        } else {
            rawURL = SPKObjectForSelector(version, @"url");
            if (!rawURL) {
                rawURL = SPKObjectForSelector(version, @"urlString");
            }
            widthValue = SPKNumericValueForSelector(version, @"width");
            heightValue = SPKNumericValueForSelector(version, @"height");
            bandwidthValue = SPKNumericValueForSelector(version, @"bandwidth");
        }

        NSURL *url = SPKURLFromStringOrURL(rawURL);
        if (!url)
            continue;

        NSString *absolute = url.absoluteString;
        if (absolute.length == 0 || [seenURLs containsObject:absolute]) {
            continue;
        }
        [seenURLs addObject:absolute];

        [variants addObject:@{
            @"url" : url,
            @"width" : @(SPKDoubleValue(widthValue)),
            @"height" : @(SPKDoubleValue(heightValue)),
            @"bandwidth" : @(SPKIntegerValue(bandwidthValue))
        }];
    }

    [variants sortUsingComparator:^NSComparisonResult(NSDictionary *lhs, NSDictionary *rhs) {
        double lhsArea = [lhs[@"width"] doubleValue] * [lhs[@"height"] doubleValue];
        double rhsArea = [rhs[@"width"] doubleValue] * [rhs[@"height"] doubleValue];

        if (lhsArea > rhsArea)
            return NSOrderedAscending;
        if (lhsArea < rhsArea)
            return NSOrderedDescending;

        NSInteger lhsBandwidth = [lhs[@"bandwidth"] integerValue];
        NSInteger rhsBandwidth = [rhs[@"bandwidth"] integerValue];
        if (lhsBandwidth > rhsBandwidth)
            return NSOrderedAscending;
        if (lhsBandwidth < rhsBandwidth)
            return NSOrderedDescending;

        return NSOrderedSame;
    }];

    return variants;
}

static NSURL *SPKHighestQualityURLFromVersions(NSArray *versions) {
    NSArray<NSDictionary *> *variants = SPKSortedMediaVariantsFromVersions(versions);
    if (variants.count == 0)
        return nil;

    id value = variants.firstObject[@"url"];
    return [value isKindOfClass:[NSURL class]] ? value : nil;
}

static NSURL *SPKURLFromVideoURLCollection(id collection) {
    if (!collection)
        return nil;

    NSArray *items = SPKArrayFromCollection(collection);

    if (!items) {
        return SPKURLFromStringOrURL(collection);
    }

    for (id item in items) {
        NSURL *url = nil;

        if ([item isKindOfClass:[NSDictionary class]]) {
            NSDictionary *dict = (NSDictionary *)item;
            url = SPKURLFromStringOrURL(dict[@"url"] ?: dict[@"urlString"]);
        } else {
            url = SPKURLFromStringOrURL(item);
        }

        if (url)
            return url;
    }

    return nil;
}

static NSURL *SPKProfilePictureURLFromInfo(id info) {
    if (!info)
        return nil;

    NSURL *url = SPKURLFromStringOrURL(SPKObjectForSelector(info, @"url"));
    if (url)
        return url;

    url = SPKURLFromStringOrURL(SPKObjectForSelector(info, @"urlString"));
    if (url)
        return url;

    if ([info isKindOfClass:[NSDictionary class]]) {
        NSDictionary *infoDictionary = (NSDictionary *)info;
        url = SPKURLFromStringOrURL(infoDictionary[@"url"] ?: infoDictionary[@"urlString"]);
        if (url)
            return url;
    }

    return nil;
}

static NSURL *SPKHDProfilePicURL(id user) {
    if (!user)
        return nil;

    NSURL *url = SPKProfilePictureURLFromInfo(SPKObjectForSelector(user, @"hdProfilePicUrlInfo"));
    if (url)
        return url;

    return SPKURLFromStringOrURL(SPKObjectForSelector(user, @"HDProfilePicURL"));
}

static NSURL *SPKThumbProfilePicURL(id user) {
    if (!user)
        return nil;

    NSURL *url = SPKURLFromStringOrURL(SPKObjectForSelector(user, @"derivedProfilePicURL"));
    if (url)
        return url;

    url = SPKURLFromStringOrURL(SPKObjectForSelector(user, @"profilePicURLString"));
    if (url)
        return url;

    url = SPKURLFromStringOrURL(SPKObjectForSelector(user, @"profilePicURL"));
    if (url)
        return url;

    url = SPKURLFromStringOrURL(SPKObjectForSelector(user, @"profile_pic_url"));
    if (url)
        return url;

    return SPKURLFromStringOrURL(SPKKVCObject(user, @"profile_pic_url"));
}

static BOOL SPKInstagramHostMatchesCanonical(NSString *host) {
    if (host.length == 0)
        return NO;
    NSString *lower = host.lowercaseString;
    return [lower isEqualToString:@"instagram.com"] || [lower isEqualToString:@"www.instagram.com"] || [lower isEqualToString:@"instagr.am"] || [lower hasSuffix:@".instagram.com"];
}

static BOOL SPKInstagramPathUsesSharePrefix(NSArray<NSString *> *segments) {
    if (segments.count < 2)
        return NO;
    NSString *candidate = segments[1].lowercaseString;
    return [candidate isEqualToString:@"p"] || [candidate isEqualToString:@"reel"] || [candidate isEqualToString:@"reels"] || [candidate isEqualToString:@"tv"];
}

static NSArray<NSString *> *SPKSanitizedInstagramPathSegments(NSArray<NSString *> *segments) {
    if (segments.count >= 3 && SPKInstagramPathUsesSharePrefix(segments)) {
        return [segments subarrayWithRange:NSMakeRange(1, segments.count - 1)];
    }
    return segments;
}

// A post, reel, story or profile link only needs its path, so only known parameters are kept.
static BOOL SPKInstagramPathIsShareContent(NSArray<NSString *> *segments) {
    if (segments.count == 0)
        return NO;
    if (segments.count == 1)
        return YES; // profile
    static NSSet<NSString *> *contentPrefixes;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        contentPrefixes = [NSSet setWithArray:@[ @"p", @"reel", @"reels", @"tv", @"stories", @"s", @"share" ]];
    });
    return [contentPrefixes containsObject:segments[0].lowercaseString] || SPKInstagramPathUsesSharePrefix(segments);
}

static NSArray<NSURLQueryItem *> *SPKSanitizedInstagramQueryItems(NSArray<NSURLQueryItem *> *items, BOOL shareContent) {
    if (items.count == 0)
        return nil;

    static NSSet<NSString *> *allowedKeys;
    static NSSet<NSString *> *blockedKeys;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        allowedKeys = [NSSet setWithArray:@[ @"img_index", @"story_media_id", @"comment_id", @"hl" ]];
        blockedKeys = [NSSet setWithArray:@[
            @"igsh", @"igshid", @"igsi", @"ig_rid", @"ig_mid",
            @"utm_source", @"utm_medium", @"utm_campaign", @"utm_term", @"utm_content",
            @"fbclid", @"stkn",
            @"rpxt", @"psln", @"srtk", @"vrfl", @"exln", @"xtok"
        ]];
    });

    NSMutableArray<NSURLQueryItem *> *kept = [NSMutableArray array];
    for (NSURLQueryItem *item in items) {
        NSString *name = item.name.lowercaseString;
        // Other pages, such as sign-in and help, need their parameters to work.
        BOOL keep = shareContent ? [allowedKeys containsObject:name] : ![blockedKeys containsObject:name];
        if (keep) {
            [kept addObject:item];
        }
    }
    return kept.count > 0 ? kept : nil;
}

@interface SPKSettingsNavigationController : SPKChromeNavigationController
@end

@implementation SPKSettingsNavigationController

- (void)viewDidLoad {
    [super viewDidLoad];
    // Measured as soon as the settings open, so the size is ready when the page is reached.
    [SPKUtils cachedFormattedCacheSize];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if (self.isBeingDismissed || self.presentingViewController == nil) {
        [[SPKSettingsLockManager sharedManager] lockSettings];
    }
}

@end

static void SPKPresentSettingsAfterUnlock(UIViewController *presenter, dispatch_block_t presentation) {
    SPKSettingsLockManager *manager = [SPKSettingsLockManager sharedManager];
    if (manager.isLockEnabled && !manager.isUnlocked) {
        [SPKGalleryLockViewController presentUnlockForManager:manager
                                           fromViewController:presenter
                                                   completion:^(BOOL success) {
                                                       if (success && presentation)
                                                           presentation();
                                                   }];
        return;
    }
    if (presentation)
        presentation();
}

@implementation SPKUtils

// Settings that keep working while "Disable All Settings" is on. Every other one is read as its
// default value; the switches still show the saved one.
static NSSet<NSString *> *SPKMasterDisableBypassKeys(void) {
    static NSSet<NSString *> *keys;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        keys = [NSSet setWithArray:@[
            @"tools_disable_all",
            @"tools_settings_shortcut",
            @"gallery_quick_access_tab",
            @"tools_open_settings_on_launch",
            @"app_first_run",
        ]];
    });
    return keys;
}

static BOOL SPKMasterDisableActive(void) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:@"tools_disable_all"];
}

#pragma mark - Per-account preference namespacing

// Read directly: the usual methods depend on this value.
static BOOL SPKPrefPerAccountEnabled(void) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:kSPKPrefPerAccountSettings];
}

// Settings shared by every account: the app icon, the look, the tabs, downloads, the Gallery
// and the tools.
static BOOL SPKPrefIsGlobalKey(NSString *key) {
    static NSSet<NSString *> *globalExact;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        globalExact = [NSSet setWithArray:@[
            kSPKPrefPerAccountSettings,
            @"general_app_icon_identifier",
            @"tools_disable_all",
            // Notification delivery is install-wide, not per-account.
            @"tools_fix_duplicate_notifications",
            @"app_first_run",
            @"app_safe_startup",
            @"interface_disable_liquid_glass",
            @"interface_liquid_glass_tabbar_mode",
            @"interface_scroll_edge_style",
            // Read in %ctor, before any account session exists.
            @"interface_custom_font",
            @"interface_oled_dark_mode",
            @"interface_oled_black_glass",
            @"downloads_adv_encoding",
            // The tabs are built once, at launch.
            @"interface_nav_order",
            @"interface_custom_tab_order",
            @"interface_swipe_tabs",
            @"interface_launch_tab",
            // The bar is assembled during early launch, before the session resolves,
            // so per-account hidden tabs came and went between launches and switches.
            @"interface_hide_feed_tab",
            @"interface_hide_reels_tab",
            @"interface_hide_msgs_tab",
            @"interface_hide_explore_tab",
            @"interface_hide_profile_tab",
            @"interface_hide_create_tab",
            @"interface_hide_tab_bar_in_messages_only",
            @"interface_saved_tab_carrier",
            // The long press is added while the tabs are built, before the account is known.
            @"tools_settings_shortcut",
            // Read at launch, before the account is known.
            @"tools_hide_testflight_popup",
            // Read while the feed is built, before the account is known.
            @"feed_mode",
            // Read at launch, before the account is known.
            @"feed_disable_autoplay",
            // These limits apply to the app as a whole.
            @"reels_prevent_doom_scroll",
            @"reels_doom_scroll_limit",
            @"reels_disable_scrolling",
            // Instagram has one sound state for the whole app.
            @"reels_disable_auto_unmute",
            // The saved places are a shared list. The active place and the switch stay per
            // account.
            @"msgs_fake_location_saved_places",
        ]];
    });
    if ([globalExact containsObject:key])
        return YES;
    if ([key hasPrefix:@"downloads_encoding_"])
        return YES;
#if SPK_DEV
    // Read while hooks are installed, before the account is known.
    if ([key hasPrefix:@"tools_bisect_"])
        return YES;
#endif
    if ([key hasPrefix:@"gallery_"])
        return YES;
    // The hidden tabs, and hiding buttons in screenshots.
    if ([key hasPrefix:@"interface_hide_"])
        return YES;
    return NO;
}

BOOL SPKPerAccountModeActive(void) {
    return SPKPrefPerAccountEnabled() && [SPKAccountManager currentAccountPK].length > 0;
}

BOOL SPKPreferenceKeyIsGlobal(NSString *key) {
    return SPKPrefIsGlobalKey(key);
}

NSString *SPKEffectivePreferenceKey(NSString *key) {
    if (key.length == 0)
        return key;
    if (!SPKPrefPerAccountEnabled())
        return key;
    if (SPKPrefIsGlobalKey(key))
        return key;
    // At launch the account is not known yet, so the last active one is used.
    NSString *pk = [SPKAccountManager preferenceNamespacePK];
    if (pk.length == 0)
        return key; // no known account → use global
    return [NSString stringWithFormat:@"u_%@_%@", pk, key];
}

// For code that reads settings outside the usual methods.
id SPKPreferenceObjectForKey(NSString *key) {
    if (key.length == 0)
        return nil;
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSString *effectiveKey = SPKEffectivePreferenceKey(key);
    if (![effectiveKey isEqualToString:key]) {
        id perAccountValue = [defaults objectForKey:effectiveKey];
        if (perAccountValue != nil)
            return perAccountValue;
    }
    return [defaults objectForKey:key];
}

void SPKPreferenceSetObject(id value, NSString *key) {
    if (key.length == 0)
        return;
    [[NSUserDefaults standardUserDefaults] setObject:value forKey:SPKEffectivePreferenceKey(key)];
}

static id SPKPrefValueWithMasterOverlay(NSString *key) {
    if (key.length == 0)
        return nil;
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if (SPKMasterDisableActive() && ![SPKMasterDisableBypassKeys() containsObject:key]) {
        return SPKCoreRegisteredDefaults()[key];
    }
    NSString *effectiveKey = SPKEffectivePreferenceKey(key);
    if (![effectiveKey isEqualToString:key]) {
        id perAccountValue = [defaults objectForKey:effectiveKey];
        // An account uses the shared value until it has its own.
        if (perAccountValue != nil)
            return perAccountValue;
    }
    return [defaults objectForKey:key];
}

+ (BOOL)getBoolPref:(NSString *)key {
    if (![key length])
        return NO;
    if (!SPKPrefIsAvailable(key))
        return NO;
    id value = SPKPrefValueWithMasterOverlay(key);
    if ([value respondsToSelector:@selector(boolValue)])
        return [value boolValue];
    return NO;
}
+ (double)getDoublePref:(NSString *)key {
    if (![key length])
        return 0;
    id value = SPKPrefValueWithMasterOverlay(key);
    if ([value respondsToSelector:@selector(doubleValue)])
        return [value doubleValue];
    return 0;
}
+ (NSString *)getStringPref:(NSString *)key {
    if (![key length])
        return @"";
    id value = SPKPrefValueWithMasterOverlay(key);
    return [value isKindOfClass:[NSString class]] ? value : @"";
}

// MARK: Misc
+ (BOOL)tabOrderSetTo:(NSString *)ordering {
    return [[[NSUserDefaults standardUserDefaults] stringForKey:@"interface_nav_order"] isEqualToString:ordering];
}

+ (NSString *)IGVersionString {
    return [[[NSBundle mainBundle] infoDictionary] objectForKey:@"CFBundleShortVersionString"];
}

// Instagram's glass switches: NO brings back the solid bars.
+ (_Bool)spk_liquidGlassLauncherPrefKey:(NSString *)key orig:(_Bool)fallback {
    return [SPKUtils spk_isLiquidGlassDisabled] ? NO : fallback;
}

// Read once per launch, so the app never shows half of each look before the restart.
+ (BOOL)spk_isLiquidGlassDisabled {
    static BOOL disabled;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        disabled = [SPKUtils getBoolPref:kSPKPrefInterfaceDisableLiquidGlass] &&
                   !SPKStabilityGuardIsSafeStartupMode();
    });
    return disabled;
}

// MARK: Session / user
+ (id)activeUserSession {
    @try {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]])
                continue;
            for (UIWindow *window in ((UIWindowScene *)scene).windows) {
                id session = nil;
                @try {
                    if ([window respondsToSelector:@selector(userSession)]) {
                        session = [window valueForKey:@"userSession"];
                    }
                } @catch (__unused NSException *e) {
                }
                if (session)
                    return session;
            }
        }
    } @catch (__unused NSException *e) {
    }
    return nil;
}

+ (NSString *)pkFromIGUser:(id)user {
    if (!user)
        return nil;
    @try {
        if ([user respondsToSelector:@selector(pk)]) {
            id pk = ((id (*)(id, SEL))objc_msgSend)(user, @selector(pk));
            if ([pk isKindOfClass:[NSString class]] && [(NSString *)pk length])
                return pk;
            if ([pk respondsToSelector:@selector(stringValue)]) {
                NSString *s = [pk stringValue];
                if (s.length)
                    return s;
            }
            if (pk) {
                NSString *d = [pk description];
                if (d.length)
                    return d;
            }
        }
    } @catch (__unused NSException *e) {
    }

    Ivar pkIvar = NULL;
    for (Class cls = [user class]; cls && !pkIvar; cls = class_getSuperclass(cls)) {
        pkIvar = class_getInstanceVariable(cls, "_pk");
    }
    if (!pkIvar)
        return nil;
    @try {
        id pk = object_getIvar(user, pkIvar);
        if ([pk isKindOfClass:[NSString class]] && [(NSString *)pk length])
            return pk;
        if (pk)
            return [pk description];
    } @catch (__unused NSException *e) {
    }
    return nil;
}

+ (NSString *)currentUserPK {
    id session = [self activeUserSession];
    if (!session)
        return nil;
    @try {
        id user = [session valueForKey:@"user"];
        return [self pkFromIGUser:user];
    } @catch (__unused NSException *e) {
        return nil;
    }
}

+ (NSDictionary<NSString *, NSString *> *)currentUserIdentity {
    id session = [self activeUserSession];
    if (!session)
        return nil;
    id user = nil;
    @try {
        user = [session valueForKey:@"user"];
    } @catch (__unused NSException *e) {
    }
    if (!user)
        return nil;

    NSMutableDictionary<NSString *, NSString *> *info = [NSMutableDictionary dictionary];
    NSString *pk = [self pkFromIGUser:user];
    if (pk.length)
        info[@"pk"] = pk;

    id username = SPKObjectForSelector(user, @"username");
    if ([username isKindOfClass:[NSString class]] && [(NSString *)username length])
        info[@"username"] = username;

    id fullName = SPKObjectForSelector(user, @"fullName");
    if (![fullName isKindOfClass:[NSString class]] || ![(NSString *)fullName length])
        fullName = SPKObjectForSelector(user, @"full_name");
    if ([fullName isKindOfClass:[NSString class]] && [(NSString *)fullName length])
        info[@"full_name"] = fullName;

    NSURL *picURL = [self getBestProfilePictureURLForUser:user];
    if (picURL.absoluteString.length)
        info[@"profile_pic_url"] = picURL.absoluteString;

    return info.count ? info : nil;
}

+ (void)cleanCache {
    NSFileManager *fileManager = [NSFileManager defaultManager];
    NSMutableArray<NSError *> *deletionErrors = [NSMutableArray array];

    // Temporary files
    NSArray *tempFolderContents = [fileManager contentsOfDirectoryAtURL:[NSURL fileURLWithPath:NSTemporaryDirectory()] includingPropertiesForKeys:nil options:NSDirectoryEnumerationSkipsHiddenFiles error:nil];

    for (NSURL *fileURL in tempFolderContents) {
        NSError *cacheItemDeletionError;
        [fileManager removeItemAtURL:fileURL error:&cacheItemDeletionError];

        if (cacheItemDeletionError)
            [deletionErrors addObject:cacheItemDeletionError];
    }

    // Analytics folder
    NSString *analyticsFolder = [[NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES) objectAtIndex:0] stringByAppendingPathComponent:@"Application Support/com.burbn.instagram/analytics"];
    NSArray *analyticsFolderContents = [fileManager contentsOfDirectoryAtURL:[[NSURL alloc] initFileURLWithPath:analyticsFolder] includingPropertiesForKeys:nil options:NSDirectoryEnumerationSkipsHiddenFiles error:nil];

    for (NSURL *fileURL in analyticsFolderContents) {
        NSError *cacheItemDeletionError;
        [fileManager removeItemAtURL:fileURL error:&cacheItemDeletionError];

        if (cacheItemDeletionError)
            [deletionErrors addObject:cacheItemDeletionError];
    }

    // Caches folder
    NSString *cachesFolder = [[NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES) objectAtIndex:0] stringByAppendingPathComponent:@"Caches"];
    NSArray *cachesFolderContents = [fileManager contentsOfDirectoryAtURL:[[NSURL alloc] initFileURLWithPath:cachesFolder] includingPropertiesForKeys:nil options:NSDirectoryEnumerationSkipsHiddenFiles error:nil];

    for (NSURL *fileURL in cachesFolderContents) {
        NSError *cacheItemDeletionError;
        [fileManager removeItemAtURL:fileURL error:&cacheItemDeletionError];

        if (cacheItemDeletionError)
            [deletionErrors addObject:cacheItemDeletionError];
    }

    NSURL *previewCacheURL = [[[SPKMediaCacheManager sharedManager] valueForKey:@"cacheRootURL"] copy];
    if (previewCacheURL) {
        NSError *previewCacheDeletionError = nil;
        [fileManager removeItemAtURL:previewCacheURL error:&previewCacheDeletionError];
        if (previewCacheDeletionError)
            [deletionErrors addObject:previewCacheDeletionError];
    }

    if (deletionErrors.count > 1) {

        for (NSError *error in deletionErrors) {
            SPKLog(@"Storage", @"Could not delete a cached file: %@", error);
        }
    }

    [SPKUtils markCacheClearedNow];
}

// Clearing and measuring can take seconds, so both run on one background queue, one at a time.
static dispatch_queue_t SPKCacheWorkQueue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        queue = dispatch_queue_create("com.sparkle.cache-work", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_UTILITY, 0));
    });
    return queue;
}

static const NSTimeInterval kSPKCacheSizeRefreshInterval = 5.0;

// The last measured size. Main thread only.
static NSString *sSPKCachedCacheSizeText;
static CFAbsoluteTime sSPKCacheSizeMeasuredAt;
static BOOL sSPKCacheSizeRefreshing;
static BOOL sSPKCacheClearing;

static void SPKPublishCacheSize(unsigned long long bytes) {
    NSString *text = [NSByteCountFormatter stringFromByteCount:(long long)bytes countStyle:NSByteCountFormatterCountStyleFile];
    BOOL changed = ![text isEqualToString:sSPKCachedCacheSizeText];
    sSPKCachedCacheSizeText = text;
    sSPKCacheSizeMeasuredAt = CFAbsoluteTimeGetCurrent();
    if (changed)
        [[NSNotificationCenter defaultCenter] postNotificationName:SPKSettingAccessoryTextDidChangeNotification object:nil];
}

+ (void)refreshCacheSize {
    if (sSPKCacheSizeRefreshing)
        return;
    sSPKCacheSizeRefreshing = YES;
    dispatch_async(SPKCacheWorkQueue(), ^{
        unsigned long long bytes = [SPKUtils cacheSizeBytes];
        dispatch_async(dispatch_get_main_queue(), ^{
            sSPKCacheSizeRefreshing = NO;
            SPKPublishCacheSize(bytes);
        });
    });
}

+ (nullable NSString *)cachedFormattedCacheSize {
    NSAssert(NSThread.isMainThread, @"cachedFormattedCacheSize is main-thread only");
    if (!sSPKCacheClearing && (!sSPKCachedCacheSizeText || CFAbsoluteTimeGetCurrent() - sSPKCacheSizeMeasuredAt > kSPKCacheSizeRefreshInterval))
        [self refreshCacheSize];
    return sSPKCachedCacheSizeText;
}

+ (BOOL)cleanCacheInBackgroundWithCompletion:(void (^)(unsigned long long freedBytes))completion {
    NSAssert(NSThread.isMainThread, @"cleanCacheInBackgroundWithCompletion: is main-thread only");
    if (sSPKCacheClearing)
        return NO;
    sSPKCacheClearing = YES;
    dispatch_async(SPKCacheWorkQueue(), ^{
        unsigned long long bytesBefore = [SPKUtils cacheSizeBytes];
        [SPKUtils cleanCache];
        unsigned long long bytesAfter = [SPKUtils cacheSizeBytes];
        unsigned long long freedBytes = bytesBefore > bytesAfter ? bytesBefore - bytesAfter : 0;
        dispatch_async(dispatch_get_main_queue(), ^{
            sSPKCacheClearing = NO;
            SPKPublishCacheSize(bytesAfter);
            if (completion)
                completion(freedBytes);
        });
    });
    return YES;
}

+ (unsigned long long)cacheSizeBytes {
    NSFileManager *fileManager = [NSFileManager defaultManager];
    NSString *libraryFolder = [NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES) firstObject];
    NSArray<NSURL *> *folders = @[
        [NSURL fileURLWithPath:NSTemporaryDirectory()
                   isDirectory:YES],
        [NSURL fileURLWithPath:[libraryFolder stringByAppendingPathComponent:@"Application Support/com.burbn.instagram/analytics"]
                   isDirectory:YES],
        [NSURL fileURLWithPath:[libraryFolder stringByAppendingPathComponent:@"Caches"]
                   isDirectory:YES]
    ];
    NSArray<NSURLResourceKey> *resourceKeys = @[ NSURLIsRegularFileKey, NSURLFileSizeKey ];
    unsigned long long totalBytes = 0;

    for (NSURL *folderURL in folders) {
        NSArray<NSURL *> *folderContents = [fileManager contentsOfDirectoryAtURL:folderURL
                                                      includingPropertiesForKeys:resourceKeys
                                                                         options:NSDirectoryEnumerationSkipsHiddenFiles
                                                                           error:nil];
        for (NSURL *itemURL in folderContents) {
            NSDictionary<NSURLResourceKey, id> *values = [itemURL resourceValuesForKeys:resourceKeys error:nil];
            if ([values[NSURLIsRegularFileKey] boolValue]) {
                totalBytes += [values[NSURLFileSizeKey] unsignedLongLongValue];
            }

            NSDirectoryEnumerator<NSURL *> *enumerator = [fileManager enumeratorAtURL:itemURL
                                                           includingPropertiesForKeys:resourceKeys
                                                                              options:0
                                                                         errorHandler:nil];
            for (NSURL *fileURL in enumerator) {
                values = [fileURL resourceValuesForKeys:resourceKeys error:nil];
                if ([values[NSURLIsRegularFileKey] boolValue]) {
                    totalBytes += [values[NSURLFileSizeKey] unsignedLongLongValue];
                }
            }
        }
    }

    return totalBytes;
}

+ (NSString *)spk_localizedTimeComponent {
    // "j" becomes the hour format of the phone; an "a" in the result means a 12-hour clock.
    NSString *resolved = [NSDateFormatter dateFormatFromTemplate:@"jmm"
                                                         options:0
                                                          locale:[NSLocale currentLocale]];
    BOOL is24Hour = !resolved || [resolved rangeOfString:@"a"].location == NSNotFound;
    return is24Hour ? @"HH:mm" : @"h:mm a";
}

+ (NSString *)spk_localizedDateComponentIncludingYear:(BOOL)includeYear {
    NSString *template = includeYear ? @"yMMMd" : @"MMMd";
    NSString *resolved = [NSDateFormatter dateFormatFromTemplate:template
                                                         options:0
                                                          locale:[NSLocale currentLocale]];
    if (resolved.length)
        return resolved;
    return includeYear ? @"MMM d, yyyy" : @"MMM d";
}

static double SPKTimestampFromValue(id value) {
    if (!value || [value isKindOfClass:[NSNull class]])
        return 0.0;
    if ([value isKindOfClass:[NSDate class]])
        return [(NSDate *)value timeIntervalSince1970];

    double raw = 0.0;
    if ([value respondsToSelector:@selector(doubleValue)]) {
        raw = [value doubleValue];
    }
    if (raw <= 0.0)
        return 0.0;
    if (raw > 1e15)
        raw /= 1000000.0;
    else if (raw > 1e12)
        raw /= 1000.0;
    return raw;
}

static NSDate *SPKDateFromTimestampValue(id value) {
    NSTimeInterval timestamp = SPKTimestampFromValue(value);
    if (timestamp <= 0.0)
        return nil;
    return [NSDate dateWithTimeIntervalSince1970:timestamp];
}

// The same names are used for playback times and durations. A date before 2010 or after
// tomorrow is not a publication date.
static BOOL SPKDateIsPlausiblePostedDate(NSDate *date) {
    if (!date)
        return NO;
    NSTimeInterval t = date.timeIntervalSince1970;
    return t > 1262304000.0 && t < [NSDate date].timeIntervalSince1970 + 86400.0;
}

static id SPKFieldCacheValue(id target, NSString *key) {
    if (!target || key.length == 0)
        return nil;
    id fieldCache = SPKKVCObject(target, @"_fieldCache");
    if ([fieldCache isKindOfClass:[NSDictionary class]]) {
        return fieldCache[key];
    }
    return nil;
}

static NSDate *SPKRecursiveDateForKeys(id target, NSArray<NSString *> *keys, NSInteger depth) {
    if (!target || depth > 3)
        return nil;

    for (NSString *key in keys) {
        id value = SPKObjectForSelector(target, key);
        if (!value)
            value = SPKKVCObject(target, key);
        if (!value)
            value = SPKFieldCacheValue(target, key);
        NSDate *date = SPKDateFromTimestampValue(value);
        if (SPKDateIsPlausiblePostedDate(date))
            return date;
    }

    // A story reply or a view-once message keeps its date in the message around it.
    for (NSString *selectorName in @[ @"media", @"item", @"storyItem", @"visualMessage", @"explorePostInFeed", @"clipsMedia", @"post", @"message", @"metadata", @"visualMediaInfo" ]) {
        id nested = SPKObjectForSelector(target, selectorName);
        if (!nested)
            nested = SPKKVCObject(target, selectorName);
        if (!nested || nested == target)
            continue;
        NSDate *date = SPKRecursiveDateForKeys(nested, keys, depth + 1);
        if (date)
            return date;
    }

    return nil;
}

// YES when a name looks like a publication date.
static BOOL SPKKeyNameLooksLikePostedDate(NSString *name) {
    if (name.length == 0)
        return NO;
    NSString *lower = name.lowercaseString;
    for (NSString *needle in @[ @"timestamp", @"takenat", @"sentdate", @"senttime", @"sentat", @"senddate", @"createdat", @"createdtime", @"createddate", @"publishtime", @"publishedtime", @"uploadtime" ]) {
        if ([lower containsString:needle])
            return YES;
    }
    return NO;
}

// Last resort when no known name has the date: reads the object's own properties whose name
// looks like a date.
static NSDate *SPKScanObjectForPostedDate(id target, NSInteger depth) {
    if (!target || depth > 2)
        return nil;

    id fieldCache = SPKKVCObject(target, @"_fieldCache");
    if ([fieldCache isKindOfClass:[NSDictionary class]]) {
        for (id key in (NSDictionary *)fieldCache) {
            if (![key isKindOfClass:[NSString class]] || !SPKKeyNameLooksLikePostedDate(key))
                continue;
            NSDate *date = SPKDateFromTimestampValue(((NSDictionary *)fieldCache)[key]);
            if (SPKDateIsPlausiblePostedDate(date))
                return date;
        }
    }

    for (Class cls = object_getClass(target); cls && cls != [NSObject class]; cls = class_getSuperclass(cls)) {
        unsigned int count = 0;
        objc_property_t *properties = class_copyPropertyList(cls, &count);
        NSDate *found = nil;
        for (unsigned int i = 0; i < count && !found; i++) {
            NSString *name = @(property_getName(properties[i]));
            if (!SPKKeyNameLooksLikePostedDate(name))
                continue;

            // Reads objects and numbers only; anything else would be misread.
            char *type = property_copyAttributeValue(properties[i], "T");
            BOOL readable = type && (type[0] == '@' || type[0] == 'q' || type[0] == 'Q' ||
                                     type[0] == 'i' || type[0] == 'I' || type[0] == 'l' ||
                                     type[0] == 'L' || type[0] == 'd' || type[0] == 'f');
            free(type);
            if (!readable)
                continue;

            id value = SPKKVCObject(target, name);
            NSDate *date = SPKDateFromTimestampValue(value);
            if (SPKDateIsPlausiblePostedDate(date))
                found = date;
        }
        free(properties);
        if (found)
            return found;
    }

    // A message keeps its date in its metadata.
    for (NSString *selectorName in @[ @"message", @"metadata", @"visualMediaInfo", @"media", @"item" ]) {
        id nested = SPKObjectForSelector(target, selectorName) ?: SPKKVCObject(target, selectorName);
        if (!nested || nested == target)
            continue;
        NSDate *date = SPKScanObjectForPostedDate(nested, depth + 1);
        if (date)
            return date;
    }

    return nil;
}

+ (nullable NSDate *)postedDateFromMediaObject:(nullable id)media {
    if (!media)
        return nil;

    id backingMedia = SPKObjectForSelector(media, @"backingMedia");
    if (!backingMedia)
        backingMedia = SPKKVCObject(media, @"backingMedia");
    if (backingMedia && backingMedia != media)
        media = backingMedia;

    NSDate *date = SPKRecursiveDateForKeys(media, @[
        @"taken_at", @"takenAt", @"takenAtDate", @"device_timestamp", @"deviceTimestamp",
        @"created_at", @"createdAt", @"upload_time", @"uploadTime", @"published_time", @"publishedTime",
        // For a story reply or a view-once message, the date it was sent.
        @"sentDate", @"timestamp", @"timestampInMicroseconds", @"timestampUs", @"timestampMs",
        @"timestampSeconds", @"serverTimestamp", @"sentAt"
    ],
                                           0);
    if (date)
        return date;

    return SPKScanObjectForPostedDate(media, 0);
}

+ (nullable NSString *)spk_formattedDateHeader:(nullable NSDate *)date {
    if (!date)
        return nil;
    static NSDateFormatter *fmt;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        fmt = [[NSDateFormatter alloc] init];
    });
    fmt.dateFormat = [NSString stringWithFormat:@"%@ 'at' %@",
                      [SPKUtils spk_localizedDateComponentIncludingYear:YES],
                      [SPKUtils spk_localizedTimeComponent]];
    return [fmt stringFromDate:date];
}


+ (NSString *)cacheAutoClearMode {
    NSString *mode = [SPKUtils getStringPref:kSPKCacheAutoClearModeKey];
    return mode.length > 0 ? mode : @"never";
}

+ (BOOL)shouldAutomaticallyClearCacheNow {
    NSString *mode = [self cacheAutoClearMode];
    if ([mode isEqualToString:@"never"])
        return NO;
    if ([mode isEqualToString:@"always"])
        return YES;

    NSDate *lastClearedAt = [[NSUserDefaults standardUserDefaults] objectForKey:kSPKCacheLastClearedAtKey];
    if (![lastClearedAt isKindOfClass:[NSDate class]])
        return YES;

    NSTimeInterval interval = 0.0;
    if ([mode isEqualToString:@"daily"])
        interval = 24.0 * 60.0 * 60.0;
    else if ([mode isEqualToString:@"weekly"])
        interval = 7.0 * 24.0 * 60.0 * 60.0;
    else if ([mode isEqualToString:@"monthly"])
        interval = 30.0 * 24.0 * 60.0 * 60.0;
    else
        return NO;

    return [[NSDate date] timeIntervalSinceDate:lastClearedAt] >= interval;
}

+ (void)markCacheClearedNow {
    [[NSUserDefaults standardUserDefaults] setObject:[NSDate date] forKey:kSPKCacheLastClearedAtKey];
}

+ (void)evaluateAutomaticCacheClearIfNeeded {
    if (![self shouldAutomaticallyClearCacheNow])
        return;
    dispatch_async(SPKCacheWorkQueue(), ^{
        [SPKUtils cleanCache];
    });
}

// MARK: Display View Controllers
+ (void)showShareVC:(id)item {
    UIActivityViewController *acVC = [[UIActivityViewController alloc] initWithActivityItems:@[ item ] applicationActivities:nil];
    if (is_iPad()) {
        acVC.popoverPresentationController.sourceView = topMostController().view;
        acVC.popoverPresentationController.sourceRect = CGRectMake(topMostController().view.bounds.size.width / 2.0, topMostController().view.bounds.size.height / 2.0, 1.0, 1.0);
    }
    [topMostController() presentViewController:acVC animated:true completion:nil];
}
// Opens the settings from the screen that holds the button. The window cannot do it while that
// screen is open.
+ (void)showSettingsFromController:(UIViewController *)controller {
    UIViewController *presenter = controller;
    while (presenter.presentedViewController)
        presenter = presenter.presentedViewController;

    if (!presenter) {
        [self showSettingsVC:UIApplication.sharedApplication.keyWindow];
        return;
    }

    SPKPresentSettingsAfterUnlock(presenter, ^{
        SPKSettingsViewController *settingsViewController = [SPKSettingsViewController new];
        UINavigationController *navigationController = [[SPKSettingsNavigationController alloc] initWithRootViewController:settingsViewController];
        navigationController.modalPresentationStyle = UIModalPresentationFullScreen;
        [presenter presentViewController:navigationController animated:YES completion:nil];
    });
}

+ (void)showSettingsVC:(UIWindow *)window {
    // Opens from the screen on top: a screen already showing another one cannot open a second.
    UIViewController *rootController = topMostController() ?: [window rootViewController];
    SPKPresentSettingsAfterUnlock(rootController, ^{
        SPKSettingsViewController *settingsViewController = [SPKSettingsViewController new];
        UINavigationController *navigationController = [[SPKSettingsNavigationController alloc] initWithRootViewController:settingsViewController];
        navigationController.modalPresentationStyle = UIModalPresentationFullScreen;
        [rootController presentViewController:navigationController animated:YES completion:nil];
    });
}

+ (void)showSettingsForTopicTitle:(NSString *)title {
    NSArray *rootSections = [SPKTweakSettings sections];
    SPKSetting *matchedRow = nil;
    for (NSDictionary *section in rootSections) {
        NSArray *rows = section[@"rows"];
        for (SPKSetting *row in rows) {
            if (![row isKindOfClass:[SPKSetting class]])
                continue;
            if ([row.title isEqualToString:title]) {
                matchedRow = row;
                break;
            }
        }
        if (matchedRow)
            break;
    }

    UIViewController *settingsViewController = nil;
    if (matchedRow) {
        if (matchedRow.navViewController) {
            settingsViewController = matchedRow.navViewController;
        } else if (matchedRow.navSections.count > 0) {
            settingsViewController = [[SPKSettingsViewController alloc] initWithTitle:title sections:matchedRow.navSections];
            settingsViewController.title = title;
        }
    }

    if (!settingsViewController) {
        settingsViewController = [SPKSettingsViewController new];
    }

    UIViewController *presenter = topMostController();
    SPKPresentSettingsAfterUnlock(presenter, ^{
        UINavigationController *navigationController = [[SPKSettingsNavigationController alloc] initWithRootViewController:settingsViewController];
        navigationController.modalPresentationStyle = UIModalPresentationPageSheet;
        UIUserInterfaceStyle interfaceStyle = presenter.view.window.traitCollection.userInterfaceStyle;
        if (interfaceStyle == UIUserInterfaceStyleUnspecified) {
            interfaceStyle = presenter.traitCollection.userInterfaceStyle;
        }
        if (interfaceStyle != UIUserInterfaceStyleUnspecified) {
            navigationController.overrideUserInterfaceStyle = interfaceStyle;
            settingsViewController.overrideUserInterfaceStyle = interfaceStyle;
        }
        UISheetPresentationController *sheet = navigationController.sheetPresentationController;
        sheet.detents = @[
            [UISheetPresentationControllerDetent mediumDetent],
            [UISheetPresentationControllerDetent largeDetent]
        ];
        sheet.selectedDetentIdentifier = UISheetPresentationControllerDetentIdentifierLarge;

        [presenter presentViewController:navigationController animated:YES completion:nil];
    });
}

static const void *kSPKRevealKeyAssociation = &kSPKRevealKeyAssociation;

+ (void)setRevealKey:(NSString *)key forViewController:(UIViewController *)viewController {
    if (viewController)
        objc_setAssociatedObject(viewController, kSPKRevealKeyAssociation, key, OBJC_ASSOCIATION_COPY_NONATOMIC);
}

+ (BOOL)revealViewControllerWithKey:(NSString *)key {
    if (key.length == 0)
        return NO;
    return [self revealViewControllerMatching:^BOOL(UIViewController *viewController) {
        return [objc_getAssociatedObject(viewController, kSPKRevealKeyAssociation) isEqualToString:key];
    }];
}

+ (BOOL)revealViewControllerMatching:(BOOL (^)(UIViewController *))match {
    if (!match)
        return NO;
    UIViewController *host = UIApplication.sharedApplication.keyWindow.rootViewController;
    for (; host; host = host.presentedViewController) {
        // A screen that is closing cannot be brought back, so a new one opens.
        if (host.isBeingDismissed)
            return NO;
        UINavigationController *nav = [host isKindOfClass:UINavigationController.class] ? (UINavigationController *)host : nil;
        UIViewController *found = match(host) ? host : nil;
        for (UIViewController *child in nav.viewControllers) {
            if (!found && match(child))
                found = child;
        }
        if (!found)
            continue;
        BOOL covered = host.presentedViewController != nil;
        if (nav && found != nav && nav.topViewController != found)
            [nav popToViewController:found animated:!covered];
        if (covered)
            [host dismissViewControllerAnimated:YES completion:nil];
        return YES;
    }
    return NO;
}

+ (void)presentViewControllerInSheet:(UIViewController *)vc revealKey:(NSString *)revealKey {
    if (!vc || [self revealViewControllerWithKey:revealKey])
        return;
    [self setRevealKey:revealKey forViewController:vc];
    [self presentViewControllerInSheet:vc];
}

+ (void)presentViewControllerInSheet:(UIViewController *)vc {
    if (!vc)
        return;
    UIViewController *presenter = topMostController();
    SPKPresentSettingsAfterUnlock(presenter, ^{
        UINavigationController *navigationController = [[SPKSettingsNavigationController alloc] initWithRootViewController:vc];
        navigationController.modalPresentationStyle = UIModalPresentationPageSheet;
        UIUserInterfaceStyle interfaceStyle = presenter.view.window.traitCollection.userInterfaceStyle;
        if (interfaceStyle == UIUserInterfaceStyleUnspecified) {
            interfaceStyle = presenter.traitCollection.userInterfaceStyle;
        }
        if (interfaceStyle != UIUserInterfaceStyleUnspecified) {
            navigationController.overrideUserInterfaceStyle = interfaceStyle;
            vc.overrideUserInterfaceStyle = interfaceStyle;
        }
        UISheetPresentationController *sheet = navigationController.sheetPresentationController;
        sheet.detents = @[
            [UISheetPresentationControllerDetent mediumDetent],
            [UISheetPresentationControllerDetent largeDetent]
        ];
        sheet.selectedDetentIdentifier = UISheetPresentationControllerDetentIdentifierLarge;

        [presenter presentViewController:navigationController animated:YES completion:nil];
    });
}

// MARK: Colours
+ (UIColor *)SPKColor_InstagramBlue {
    return SPKInstagramPrimaryAccentColor();
}

+ (UIColor *)SPKColor_InstagramBackground {
    return SPKDynamicInstagramColor(255.0, 255.0, 255.0, 11.0, 16.0, 20.0);
}

+ (UIColor *)SPKColor_InstagramSecondaryBackground {
    return SPKDynamicInstagramColor(240.0, 241.0, 245.0, 42.0, 48.0, 55.0);
}

+ (UIColor *)SPKColor_InstagramTertiaryBackground {
    return SPKDynamicInstagramColor(232.0, 234.0, 238.0, 58.0, 64.0, 72.0);
}

+ (UIColor *)SPKColor_InstagramGroupedBackground {
    return [self SPKColor_InstagramBackground];
}

+ (UIColor *)SPKColor_InstagramPrimaryText {
    return SPKDynamicInstagramColor(15.0, 20.0, 25.0, 244.0, 247.0, 251.0);
}

+ (UIColor *)SPKColor_InstagramSecondaryText {
    return SPKDynamicInstagramColor(99.0, 108.0, 118.0, 177.0, 185.0, 194.0);
}

+ (UIColor *)SPKColor_InstagramTertiaryText {
    return SPKDynamicInstagramColor(130.0, 138.0, 147.0, 130.0, 138.0, 147.0);
}

+ (UIColor *)SPKColor_InstagramSeparator {
    return SPKDynamicInstagramColor(220.0, 223.0, 228.0, 52.0, 59.0, 67.0);
}

+ (UIColor *)SPKColor_InstagramFavorite {
    return [UIColor colorWithRed:255.0 / 255.0 green:48.0 / 255.0 blue:64.0 / 255.0 alpha:1.0];
}

+ (UIColor *)SPKColor_InstagramDestructive {
    return SPKInstagramDestructiveColor();
}

+ (UIColor *)SPKColor_InstagramSuccess {
    return [UIColor colorWithRed:28.0 / 255.0 green:209.0 / 255.0 blue:79.0 / 255.0 alpha:1.0];
}

+ (UIColor *)SPKColor_InstagramPressedBackground {
    return SPKDynamicInstagramColor(232.0, 233.0, 238.0, 51.0, 60.0, 69.0);
}

+ (UIColor *)SPKColor_ListRowPressedOverlay {
    // The light highlight of a pressed row in the Gallery and similar lists.
    return [[SPKUtils SPKColor_InstagramPrimaryText] colorWithAlphaComponent:0.06];
}

+ (UIColor *)SPKColor_SettingsSwitchOnTintForTraitCollection:(UITraitCollection *)traitCollection {
    BOOL isDark = traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    return isDark ? UIColor.whiteColor : UIColor.blackColor;
}

+ (UIColor *)SPKColor_SettingsSwitchThumbTintForTraitCollection:(UITraitCollection *)traitCollection {
    BOOL isDark = traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    return isDark ? UIColor.blackColor : UIColor.whiteColor;
}

// MARK: Errors
+ (NSError *)errorWithDescription:(NSString *)errorDesc {
    return [self errorWithDescription:errorDesc code:1];
}
+ (NSError *)errorWithDescription:(NSString *)errorDesc code:(NSInteger)errorCode {
    NSError *error = [NSError errorWithDomain:@"com.sparkle.sparkle" code:errorCode userInfo:@{NSLocalizedDescriptionKey : errorDesc}];
    return error;
}
+ (BOOL)openURL:(NSURL *)url {
    if (!url)
        return NO;
    [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
    return YES;
}

+ (BOOL)openURLThroughApplicationDelegate:(NSURL *)url {
    if (!url)
        return NO;
    UIApplication *application = [UIApplication sharedApplication];
    id<UIApplicationDelegate> delegate = application.delegate;
    if ([delegate respondsToSelector:@selector(application:openURL:options:)]) {
        [delegate application:application openURL:url options:@{}];
        return YES;
    }
    return NO;
}

+ (void)dismissPresentedViewControllers {
    UIViewController *rootVC = nil;
    for (UIWindowScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (scene.activationState == UISceneActivationStateForegroundActive) {
            for (UIWindow *window in scene.windows) {
                if (window.isKeyWindow) {
                    rootVC = window.rootViewController;
                    break;
                }
            }
        }
        if (rootVC)
            break;
    }
    if (!rootVC) {
        rootVC = [UIApplication sharedApplication].keyWindow.rootViewController;
    }
    if (!rootVC)
        return;

    Class galleryManagerClass = NSClassFromString(@"SPKGalleryManager");
    if (galleryManagerClass) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
        id manager = [galleryManagerClass performSelector:@selector(sharedManager)];
#pragma clang diagnostic pop
        if (manager) {
            BOOL isLockEnabled = NO;
            @try {
                isLockEnabled = [[manager valueForKey:@"isLockEnabled"] boolValue];
            } @catch (NSException *exception) {
            }
            if (isLockEnabled) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
                [manager performSelector:@selector(lockGallery)];
#pragma clang diagnostic pop
            }
        }
    }

    if (rootVC.presentedViewController) {
        [rootVC dismissViewControllerAnimated:YES completion:nil];
    }
}

// The case that holds a full user object. Any other value opens a profile that says "User not
// found".
static const unsigned long long kSPKUserReferenceSubtypeUser = 2;

+ (id)spk_userReferenceForUser:(id)user username:(NSString *)username pk:(NSString *)pk {
    Class userRefClass = objc_getClass("IGUserReference");
    if (!userRefClass || !user)
        return nil;

    Ivar userIvar = class_getInstanceVariable(userRefClass, "_user");
    Ivar subtypeIvar = class_getInstanceVariable(userRefClass, "_subtype");
    if (!userIvar || !subtypeIvar) {
        return nil;
    }

    id ref = nil;
    @try {
        ref = [[userRefClass alloc] init];
    } @catch (NSException *e) {
        return nil;
    }
    if (!ref)
        return nil;

    object_setIvar(ref, userIvar, user);
    *(unsigned long long *)((char *)(__bridge void *)ref + ivar_getOffset(subtypeIvar)) = kSPKUserReferenceSubtypeUser;

    // Checks that the user can be read back. An empty reference opens an error page.
    NSString *readBackPK = nil;
    @try {
        if ([ref respondsToSelector:@selector(pk)])
            readBackPK = [ref performSelector:@selector(pk)];
    } @catch (NSException *e) {}
    if (readBackPK.length == 0) {
        return nil;
    }

    return ref;
}

// Instagram's own object for an account. The username is needed for an account it never loaded.
+ (id)spk_canonicalUserForPK:(NSString *)pk username:(NSString *)username session:(id)session {
    if (pk.length == 0 || !session)
        return nil;

    id userMap = nil;
    @try {
        if ([session respondsToSelector:@selector(userMap)])
            userMap = [session valueForKey:@"userMap"];
    } @catch (NSException *e) {}
    if (!userMap || ![userMap respondsToSelector:@selector(userWithDict:)])
        return nil;

    NSMutableDictionary *dict = [NSMutableDictionary dictionaryWithObject:pk forKey:@"pk"];
    if (username.length > 0)
        dict[@"username"] = username;

    @try {
        return [userMap performSelector:@selector(userWithDict:) withObject:dict];
    } @catch (NSException *e) {
        return nil;
    }
}

// Builds Instagram's profile page. nil when a step fails; the profile then opens through a
// link.
+ (UIViewController *)spk_nativeProfileViewControllerForUser:(id)user session:(id)session {
    Class configClass = objc_getClass("IGProfileConfig");
    Class profileVCClass = objc_getClass("IGProfileViewController");
    if (!user || !session || !configClass || !profileVCClass)
        return nil;

    @try {
        id ref = [self spk_userReferenceForUser:user username:nil pk:nil];
        if (!ref)
            return nil;

        id config = nil;
        if ([configClass instancesRespondToSelector:@selector(initWithUserReference:userSession:)])
            config = [[configClass alloc] initWithUserReference:ref userSession:session];
        else if ([configClass instancesRespondToSelector:@selector(initWithUserReference:userSession:previousAnalyticsModule:)])
            config = [[configClass alloc] initWithUserReference:ref userSession:session previousAnalyticsModule:@"profile"];
        if (!config)
            return nil;

        if (![profileVCClass instancesRespondToSelector:@selector(initWithConfiguration:accountSwitcherPresenter:isMainProfileSurface:)])
            return nil;
        id vc = [[profileVCClass alloc] initWithConfiguration:config accountSwitcherPresenter:nil isMainProfileSurface:NO];
        return [vc isKindOfClass:[UIViewController class]] ? vc : nil;
    } @catch (NSException *e) {
        return nil;
    }
}

+ (BOOL)pushViewControllerOnNativeHost:(UIViewController *)viewController
                    fromViewController:(UIViewController *)presentingVC
                             onDismiss:(void (^)(void))onDismiss {
    if (!viewController || !presentingVC)
        return NO;

    Class igNavClass = SPKProfilePushNavigationClass();
    if (!igNavClass || ![igNavClass instancesRespondToSelector:@selector(initWithRootViewController:)])
        return NO;

    SPKProfilePushHostViewController *host = [SPKProfilePushHostViewController new];
    host.onDismiss = onDismiss;
    UINavigationController *nav = [[igNavClass alloc] initWithRootViewController:host];
    if (!nav)
        return NO;

    nav.modalPresentationStyle = UIModalPresentationOverFullScreen;
    nav.view.backgroundColor = UIColor.clearColor;
    nav.view.opaque = NO;
    // The invisible screen comes first, without animation. The profile is then pushed by
    // Instagram.
    [presentingVC presentViewController:nav
                              animated:NO
                            completion:^{
                                host.didPush = YES;
                                [nav pushViewController:viewController animated:YES];
                            }];
    return YES;
}

+ (void)spk_hydrateCanonicalUserForPK:(NSString *)pk session:(id)session {
    if (pk.length == 0 || !session)
        return;
    [SPKInstagramAPI sendRequestWithMethod:@"GET"
                                      path:[NSString stringWithFormat:@"users/%@/info/", pk]
                                      body:nil
                                completion:^(NSDictionary *response, NSError *error) {
                                    NSDictionary *user = [response[@"user"] isKindOfClass:[NSDictionary class]] ? response[@"user"] : nil;
                                    if (!user)
                                        return;
                                    NSMutableDictionary *dict = [user mutableCopy];
                                    dict[@"pk"] = pk;
                                    dispatch_async(dispatch_get_main_queue(), ^{
                                        id userMap = nil;
                                        @try {
                                            if ([session respondsToSelector:@selector(userMap)])
                                                userMap = [session valueForKey:@"userMap"];
                                        } @catch (NSException *e) {}
                                        if (!userMap || ![userMap respondsToSelector:@selector(userWithDict:)])
                                            return;
                                        @try {
                                            [userMap performSelector:@selector(userWithDict:) withObject:dict];
                                        } @catch (NSException *e) {}
                                    });
                                }];
}

static NSString *SPKValidatedUsername(NSString *clean) {
    if (clean.length == 0 || clean.length > 30)
        return nil;
    NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyz0123456789._"];
    if ([[clean stringByTrimmingCharactersInSet:allowed] length] > 0)
        return nil;
    return clean;
}

// The username in a profile or story link, with or without https.
static NSString *SPKUsernameFromProfileLink(NSString *text) {
    NSString *lower = text.lowercaseString;
    if ([lower rangeOfString:@"instagram.com/"].location == NSNotFound && [lower rangeOfString:@"instagr.am/"].location == NSNotFound)
        return nil;
    NSString *urlString = [lower containsString:@"://"] ? text : [@"https://" stringByAppendingString:text];
    NSURLComponents *components = [NSURLComponents componentsWithString:urlString];
    NSString *host = components.host.lowercaseString;
    if (!([host isEqualToString:@"instagram.com"] || [host hasSuffix:@".instagram.com"] || [host isEqualToString:@"instagr.am"]))
        return nil;
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    for (NSString *part in [components.path componentsSeparatedByString:@"/"]) {
        if (part.length > 0)
            [parts addObject:part];
    }
    if (parts.count == 0)
        return nil;
    NSString *first = parts[0].lowercaseString;
    if ([first isEqualToString:@"_u"] || [first isEqualToString:@"stories"])
        return parts.count > 1 ? parts[1] : nil;
    static NSSet<NSString *> *routes;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        routes = [NSSet setWithArray:@[ @"p", @"reel", @"reels", @"tv", @"explore", @"direct", @"accounts", @"s", @"share" ]];
    });
    return [routes containsObject:first] ? nil : parts[0];
}

+ (NSString *)sanitizedInstagramUsername:(NSString *)rawUsername {
    if (!rawUsername || ![rawUsername isKindOfClass:[NSString class]])
        return nil;
    NSString *clean = [[rawUsername stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
    while ([clean hasPrefix:@"@"]) {
        clean = [clean substringFromIndex:1];
    }
    if (clean.length == 0 || clean.length > 30)
        return nil;

    static NSSet<NSString *> *dummyUsernames;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dummyUsernames = [NSSet setWithArray:@[
            @"audio", @"audio_page", @"thumbnail", @"unknown", @"null", @"nil", @"undefined",
            @"none", @"file details", @"original audio", @"system", @"instagram"
        ]];
    });

    if ([dummyUsernames containsObject:clean])
        return nil;

    return SPKValidatedUsername(clean);
}

// Accepts a profile link and removes invisible characters.
+ (NSString *)usernameFromUserInput:(NSString *)input {
    if (![input isKindOfClass:[NSString class]])
        return nil;
    // Invisible characters.
    NSString *clean = [[input componentsSeparatedByCharactersInSet:[NSCharacterSet controlCharacterSet]] componentsJoinedByString:@""];
    clean = [clean stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];

    NSString *fromLink = SPKUsernameFromProfileLink(clean);
    if (fromLink)
        clean = fromLink;

    clean = clean.lowercaseString;
    while ([clean hasPrefix:@"@"])
        clean = [clean substringFromIndex:1];
    return SPKValidatedUsername(clean);
}

// Account numbers already found, by username, until the app closes. Main thread only.
static NSMutableDictionary<NSString *, NSString *> *SPKUsernamePKCache(void) {
    static NSMutableDictionary<NSString *, NSString *> *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        cache = [NSMutableDictionary dictionary];
    });
    return cache;
}

static NSString *SPKResolvedPKForUsername(NSString *username) {
    return username.length ? SPKUsernamePKCache()[username.lowercaseString] : nil;
}

static void SPKSetResolvedPKForUsername(NSString *username, NSString *pk) {
    if (username.length == 0 || pk.length == 0)
        return;
    SPKUsernamePKCache()[username.lowercaseString] = pk;
}

+ (void)resolvePKForUsername:(NSString *)username
                  completion:(void (^)(NSString *_Nullable pk, NSString *_Nullable fullName))completion {
    NSString *clean = [self sanitizedInstagramUsername:username] ?: username;
    if (clean.length == 0) {
        if (completion)
            completion(nil, nil);
        return;
    }

    NSString *memoised = SPKResolvedPKForUsername(clean);
    if (memoised.length > 0) {
        if (completion)
            completion(memoised, nil);
        return;
    }

    // The search takes a moment, so a small banner shows it. Cancelling opens nothing.
    __block BOOL cancelled = NO;
    [[SPKNotificationCenter shared] beginTransientProgressWithTitle:@"Opening profile..."
                                                           onCancel:^{
                                                               cancelled = YES;
                                                               [[SPKNotificationCenter shared] dismissTransientProgressPill];
                                                           }];
    [SPKInstagramAPI resolveUserForUsername:clean
                                 completion:^(NSDictionary *userDict, NSError *error) {
                                     NSString *resolvedPK = [userDict[@"pk"] description];
                                     NSString *resolvedName = [userDict[@"full_name"] description];
                                     dispatch_async(dispatch_get_main_queue(), ^{
                                         if (resolvedPK.length > 0)
                                             SPKSetResolvedPKForUsername(clean, resolvedPK);
                                         if (cancelled)
                                             return;
                                         [[SPKNotificationCenter shared] dismissTransientProgressPill];
                                         if (completion)
                                             completion(resolvedPK.length > 0 ? resolvedPK : nil,
                                                        resolvedName.length > 0 ? resolvedName : nil);
                                     });
                                 }];
}

+ (BOOL)openInstagramProfileForUser:(id)user pk:(NSString *)pk username:(NSString *)username fromViewController:(UIViewController *)presentingVC {
    if (![NSThread isMainThread]) {
        __block BOOL result = NO;
        dispatch_sync(dispatch_get_main_queue(), ^{
            result = [self openInstagramProfileForUser:user pk:pk username:username fromViewController:presentingVC];
        });
        return result;
    }

    username = [self sanitizedInstagramUsername:username];

    if (!user && pk.length == 0 && username.length == 0)
        return NO;

    id session = [self activeUserSession];
    if (!session) {
        return NO;
    }

    // Every later step needs the account number.
    if (pk.length == 0 && user)
        pk = [self pkFromIGUser:user];

    // With only a username, the account number is searched first, then this method runs again.
    if (pk.length == 0 && username.length > 0)
        pk = SPKResolvedPKForUsername(username);

    if (pk.length == 0) {
        if (username.length == 0)
            return NO;
        NSString *resolvedUsername = username;
        UIViewController *weakTarget = presentingVC;
        [self resolvePKForUsername:resolvedUsername
                        completion:^(NSString *resolvedPK, __unused NSString *fullName) {
                            if (resolvedPK.length > 0) {
                                [SPKUtils openInstagramProfileForUser:nil pk:resolvedPK username:resolvedUsername fromViewController:weakTarget];
                            } else {
                                [SPKUtils spk_openProfileViaURLHandlerForUsername:resolvedUsername session:session];
                            }
                        }];
        return YES;
    }

    if (!user)
        user = spkDirectUserResolverUserForPK(pk);
    if (!user)
        user = [self spk_canonicalUserForPK:pk username:username session:session];

    UIViewController *targetVC = presentingVC ?: topMostController();
    UIViewController *profileVC = [self spk_nativeProfileViewControllerForUser:user session:session];
    if (!profileVC) {
        return [self spk_openProfileViaURLHandlerForUsername:username session:session];
    }

    if (!targetVC)
        return NO;

    // The profile opens on its own full-screen stack. A sheet such as the story mentions would
    // make it too small.
    // A player under the profile is told when it closes, so it can resume.
    void (^onDismiss)(void) = nil;
    if ([targetVC respondsToSelector:@selector(resumeAfterNavigationBack)]) {
        __weak UIViewController *weakTarget = targetVC;
        onDismiss = ^{
            [(id)weakTarget resumeAfterNavigationBack];
        };
    }
    if (![self pushViewControllerOnNativeHost:profileVC fromViewController:targetVC onDismiss:onDismiss])
        return [self spk_openProfileViaURLHandlerForUsername:username session:session];
    [self spk_hydrateCanonicalUserForPK:pk session:session];
    return YES;
}

// Last resort: opens the profile as a link, which replaces the current screen.
+ (BOOL)spk_openProfileViaURLHandlerForUsername:(NSString *)username session:(id)session {
    if (username.length == 0)
        return NO;
    SPKOpenPostArmRouterHomeGuard();
    NSURL *profileURL = [NSURL URLWithString:[NSString stringWithFormat:@"https://instagram.com/%@", username]];
    Class urlHandlerClass = objc_getClass("IGURLHandler");
    if (!profileURL || !urlHandlerClass)
        return NO;

    if ([urlHandlerClass respondsToSelector:@selector(openInternalURL:presentationConfig:controller:animated:userSession:annotation:)]) {
        typedef BOOL (*OpenURLFunc)(Class, SEL, id, id, id, BOOL, id, id);
        OpenURLFunc fn = (OpenURLFunc)objc_msgSend;
        if (fn(urlHandlerClass, @selector(openInternalURL:presentationConfig:controller:animated:userSession:annotation:), profileURL, nil, topMostController(), YES, session, nil))
            return YES;
    }
    if ([urlHandlerClass respondsToSelector:@selector(openURL:userSession:completionHandler:)]) {
        [urlHandlerClass openURL:profileURL userSession:session completionHandler:nil];
        return YES;
    }
    return NO;
}

+ (BOOL)openInstagramProfileForUsername:(NSString *)username fromViewController:(UIViewController *)presentingVC {
    return [self openInstagramProfileForUser:nil pk:nil username:username fromViewController:presentingVC];
}

+ (BOOL)openInstagramMediaURL:(NSURL *)url {
    return [self openInstagramMediaURL:url dismissingPresentedViewControllers:YES];
}

// A post or reel link opens inside the Home feed. Every other link opens its own page.
static BOOL SPKInstagramRouteLandsInHomeFeed(NSURL *url) {
    NSString *scheme = url.scheme.lowercaseString ?: @"";
    if (![scheme isEqualToString:@"http"] && ![scheme isEqualToString:@"https"])
        return NO;
    NSMutableArray<NSString *> *segments = [NSMutableArray array];
    for (NSString *segment in [url.path componentsSeparatedByString:@"/"]) {
        if (segment.length > 0)
            [segments addObject:segment.lowercaseString];
    }
    // An audio link opens its own page.
    if (segments.count >= 2 && [segments[0] isEqualToString:@"reels"] && [segments[1] isEqualToString:@"audio"])
        return NO;
    // The same post link, with the author in front.
    if (segments.count >= 3 && [@[ @"p", @"reel", @"reels", @"tv" ] containsObject:segments[1]])
        return YES;
    return segments.count >= 2 && [@[ @"p", @"reel", @"reels", @"tv" ] containsObject:segments[0]];
}

+ (BOOL)openInstagramMediaURL:(NSURL *)url dismissingPresentedViewControllers:(BOOL)dismiss {
    if (!url)
        return NO;
    if (!SPKInstagramRouteLandsInHomeFeed(url))
        SPKOpenPostArmRouterHomeGuard();
    NSString *scheme = url.scheme.lowercaseString ?: @"";
    UIApplication *application = [UIApplication sharedApplication];
    id<UIApplicationDelegate> delegate = application.delegate;

    // A page opened by Instagram would stay hidden behind an open screen, so it is closed
    // first.
    if (dismiss)
        [self dismissPresentedViewControllers];

    if ([scheme isEqualToString:@"http"] || [scheme isEqualToString:@"https"]) {
        NSUserActivity *activity = [[NSUserActivity alloc] initWithActivityType:NSUserActivityTypeBrowsingWeb];
        activity.webpageURL = url;
        SEL continueSelector = @selector(application:continueUserActivity:restorationHandler:);
        if ([delegate respondsToSelector:continueSelector]) {
            BOOL handled = [delegate application:application
                            continueUserActivity:activity
                              restorationHandler:^(__unused NSArray<id<UIUserActivityRestoring>> *restorableObjects){
                              }];
            if (handled)
                return YES;
        }
        if ([self openURLThroughApplicationDelegate:url])
            return YES;
    } else if ([scheme isEqualToString:@"instagram"]) {
        if ([self openURLThroughApplicationDelegate:url])
            return YES;
    }

    return [self openURL:url];
}

// The link without its tracking parameters. nil when the text is not an Instagram link, and
// must then be left as it was.
+ (NSURL *)sanitizedInstagramShareURL:(NSURL *)url {
    if (!url)
        return nil;
    if (![url isKindOfClass:[NSURL class]])
        return nil;

    if (![url.scheme.lowercaseString isEqualToString:@"http"] && ![url.scheme.lowercaseString isEqualToString:@"https"]) {
        return nil;
    }
    if (!SPKInstagramHostMatchesCanonical(url.host)) {
        return nil;
    }

    NSURLComponents *components = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
    if (!components) {
        return nil;
    }

    NSArray<NSString *> *rawSegments = [components.path componentsSeparatedByString:@"/"];
    NSMutableArray<NSString *> *segments = [NSMutableArray array];
    for (NSString *segment in rawSegments) {
        if (segment.length > 0) {
            [segments addObject:segment];
        }
    }

    NSArray<NSString *> *sanitizedSegments = SPKSanitizedInstagramPathSegments(segments);
    NSString *path = sanitizedSegments.count > 0 ? [@"/" stringByAppendingString:[sanitizedSegments componentsJoinedByString:@"/"]] : @"/";
    if (![path hasSuffix:@"/"]) {
        path = [path stringByAppendingString:@"/"];
    }

    components.scheme = @"https";
    components.host = @"www.instagram.com";
    components.path = path;
    components.queryItems = SPKSanitizedInstagramQueryItems(components.queryItems, SPKInstagramPathIsShareContent(segments));
    components.fragment = nil;

    return components.URL ?: url;
}

+ (NSString *)appendImgIndex:(NSInteger)imgIndex toURLString:(NSString *)urlString {
    if (urlString.length == 0 || imgIndex <= 0)
        return urlString;
    NSURL *url = [NSURL URLWithString:urlString];
    if (!url)
        return urlString;

    NSURLComponents *components = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
    if (!components)
        return urlString;

    NSMutableArray<NSURLQueryItem *> *queryItems = [components.queryItems mutableCopy] ?: [NSMutableArray array];
    for (NSURLQueryItem *item in [queryItems copy]) {
        if ([item.name isEqualToString:@"img_index"]) {
            [queryItems removeObject:item];
        }
    }
    [queryItems addObject:[NSURLQueryItem queryItemWithName:@"img_index" value:[NSString stringWithFormat:@"%ld", (long)imgIndex]]];
    components.queryItems = queryItems;
    return components.URL.absoluteString ?: urlString;
}

+ (NSString *)instagramShortcodeForMediaPK:(NSString *)mediaPK {
    if (mediaPK.length == 0)
        return nil;

    // The number can be followed by the author's; only the first part is used.
    NSString *identifier = [mediaPK componentsSeparatedByString:@"_"].firstObject ?: mediaPK;
    if (identifier.length == 0)
        return nil;
    if ([identifier rangeOfCharacterFromSet:[[NSCharacterSet decimalDigitCharacterSet] invertedSet]].location != NSNotFound)
        return nil;

    unsigned long long value = 0;
    NSScanner *scanner = [NSScanner scannerWithString:identifier];
    if (![scanner scanUnsignedLongLong:&value] || !scanner.isAtEnd || value == 0)
        return nil;

    static NSString *alphabet = @"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
    NSMutableString *shortcode = [NSMutableString string];
    while (value > 0) {
        NSUInteger index = (NSUInteger)(value % 64);
        unichar character = [alphabet characterAtIndex:index];
        [shortcode insertString:[NSString stringWithCharacters:&character length:1] atIndex:0];
        value /= 64;
    }
    return shortcode.length > 0 ? shortcode : nil;
}

+ (BOOL)openPhotosApp {
    NSURL *url = [NSURL URLWithString:@"photos-redirect://"];
    if (url && [[UIApplication sharedApplication] canOpenURL:url]) {
        return [self openURL:url];
    }
    return NO;
}

// MARK: Media
+ (NSURL *)getPhotoUrl:(IGPhoto *)photo {
    if (!photo)
        return nil;

    NSURL *photoUrl = SPKHighestQualityURLFromVersions(SPKImageVersionsFromPhoto(photo));
    if (photoUrl)
        return photoUrl;

    if ([photo respondsToSelector:@selector(imageURLForWidth:)]) {
        photoUrl = [photo imageURLForWidth:100000.00];
        if (photoUrl)
            return photoUrl;
    }

    photoUrl = SPKURLFromStringOrURL(SPKObjectForSelector(photo, @"thumbnailURL"));

    return photoUrl;
}
+ (NSURL *)getPhotoUrlForMedia:(IGMedia *)media {
    if (!media)
        return nil;

    IGPhoto *photo = SPKObjectForSelector(media, @"photo");
    if (!photo)
        return nil;

    return [SPKUtils getPhotoUrl:photo];
}
+ (NSURL *)getBestProfilePictureURLForUser:(id)user {
    return SPKHDProfilePicURL(user) ?: SPKThumbProfilePicURL(user);
}
+ (NSURL *)getVideoUrl:(IGVideo *)video {
    if (!video)
        return nil;

    NSURL *videoURL = SPKHighestQualityURLFromVersions(SPKVideoVersionsFromVideo(video));
    if (videoURL)
        return videoURL;

    if ([video respondsToSelector:@selector(allVideoURLs)]) {
        videoURL = SPKURLFromVideoURLCollection([video allVideoURLs]);
        if (videoURL)
            return videoURL;
    }

    return nil;
}
+ (NSURL *)getVideoUrlForMedia:(IGMedia *)media {
    if (!media)
        return nil;

    IGVideo *video = SPKObjectForSelector(media, @"video");
    if (!video)
        return nil;

    return [SPKUtils getVideoUrl:video];
}

// MARK: Scroll Views
+ (void)updateScrollingForFittedContent:(UIScrollView *)scrollView {
    if (![scrollView isKindOfClass:[UIScrollView class]])
        return;

    CGFloat viewportHeight = CGRectGetHeight(scrollView.bounds);
    if (viewportHeight <= 0.0)
        return;

    // Before the first layout the size is zero, which does not mean that the content fits.
    UIEdgeInsets insets = scrollView.adjustedContentInset;
    if (scrollView.contentSize.height <= 0.0)
        return;

    CGFloat contentHeight = scrollView.contentSize.height + insets.top + insets.bottom;
    BOOL overflows = contentHeight > viewportHeight + 1.0;

    if (scrollView.isDragging || scrollView.isDecelerating)
        return;

    if (!overflows && scrollView.contentOffset.y != -insets.top) {
        [scrollView setContentOffset:CGPointMake(scrollView.contentOffset.x, -insets.top) animated:NO];
    }

    // Only the bounce changes: a list that cannot scroll would move the sheet instead.
    scrollView.bounces = overflows;
    scrollView.alwaysBounceVertical = overflows;
}

+ (CGFloat)sheetHeightFittingContentOfScrollView:(UIScrollView *)scrollView {
    if (![scrollView isKindOfClass:[UIScrollView class]])
        return 0.0;

    CGFloat contentHeight = scrollView.contentSize.height;
    if (contentHeight <= 0.0)
        return 0.0;

    UIEdgeInsets insets = scrollView.adjustedContentInset;
    CGFloat height = contentHeight + insets.top + insets.bottom - scrollView.safeAreaInsets.bottom;
    return ceil(MAX(height, 0.0));
}

+ (UIViewController *)viewControllerForView:(UIView *)view {
    NSString *viewDelegate = @"viewDelegate";
    if ([view respondsToSelector:NSSelectorFromString(viewDelegate)]) {
        return [view valueForKey:viewDelegate];
    }

    return nil;
}

+ (UIViewController *)viewControllerForAncestralView:(UIView *)view {
    NSString *_viewControllerForAncestor = @"_viewControllerForAncestor";
    if ([view respondsToSelector:NSSelectorFromString(_viewControllerForAncestor)]) {
        return [view valueForKey:_viewControllerForAncestor];
    }

    return nil;
}

+ (UIViewController *)nearestViewControllerForView:(UIView *)view {
    return [self viewControllerForView:view] ?: [self viewControllerForAncestralView:view];
}

// MARK: Alerts

+ (BOOL)showConfirmation:(void (^)(void))okHandler title:(NSString *)title message:(NSString *)message {
    return [self showConfirmation:okHandler cancelHandler:nil title:title message:message];
}

+ (BOOL)showConfirmation:(void (^)(void))okHandler cancelHandler:(void (^)(void))cancelHandler title:(NSString *)title message:(NSString *)message {
    [SPKDialog presentFromController:topMostController()
                                                  title:title ?: @"Confirm action"
                                                message:message ?: @"This cannot be undone."
                                                actions:@[
                                                    [SPKDialogAction actionWithTitle:@"Cancel"
                                                                                style:SPKDialogActionStyleCancel
                                                                              handler:^{
                                                                                  if (cancelHandler)
                                                                                      cancelHandler();
                                                                              }],
                                                    [SPKDialogAction actionWithTitle:@"Confirm"
                                                                                style:SPKDialogActionStyleDefault
                                                                              handler:^{
                                                                                  if (okHandler)
                                                                                      okHandler();
                                                                              }],
                                                ]];
    return YES;
};

;

+ (void)showRestartConfirmation {
    // PrimeGram's own dialog, since the question comes from the tweak.
    UIWindow *window = topMostController().view.window ?: UIApplication.sharedApplication.keyWindow;
    [SPKDialog presentInWindow:window
                         title:@"Restart to apply"
                       message:@"Your changes take effect the next time Instagram starts."
                       actions:@[
                           [SPKDialogAction actionWithTitle:@"Later"
                                                      style:SPKDialogActionStyleCancel
                                                    handler:nil],
                           [SPKDialogAction actionWithTitle:@"Restart"
                                                      style:SPKDialogActionStyleDefault
                                                    handler:^{
                                                        exit(0);
                                                    }],
                       ]];
}

+ (NSUInteger)decimalPlacesInDouble:(double)value {
    NSNumberFormatter *formatter = [[NSNumberFormatter alloc] init];
    [formatter setNumberStyle:NSNumberFormatterDecimalStyle];
    [formatter setMaximumFractionDigits:15];
    [formatter setMinimumFractionDigits:0];
    [formatter setDecimalSeparator:@"."];

    NSString *stringValue = [formatter stringFromNumber:@(value)];

    NSRange decimalRange = [stringValue rangeOfString:formatter.decimalSeparator];

    if (decimalRange.location == NSNotFound) {
        return 0;
    } else {
        return stringValue.length - (decimalRange.location + decimalRange.length);
    }
}

// Ivars
+ (NSNumber *)numericValueForObj:(id)obj selectorName:(NSString *)selectorName {
    return SPKNumericValueForSelector(obj, selectorName);
}

+ (id)getIvarForObj:(id)obj name:(const char *)name {
    Ivar ivar = class_getInstanceVariable(object_getClass(obj), name);
    if (!ivar)
        return nil;

    return object_getIvar(obj, ivar);
}
+ (void)setIvarForObj:(id)obj name:(const char *)name value:(id)value {
    Ivar ivar = class_getInstanceVariable(object_getClass(obj), name);
    if (!ivar)
        return;

    object_setIvarWithStrongDefault(obj, ivar, value);
}

+ (NSString *)igImageNameForImage:(UIImage *)image {
    if (![image isKindOfClass:UIImage.class])
        return nil;
    // Instagram keeps the icon's name on the image.
    SEL sel = NSSelectorFromString(@"ig_imageName");
    if (![image respondsToSelector:sel])
        return nil;
    @try {
        id name = [image valueForKey:@"ig_imageName"];
        return [name isKindOfClass:NSString.class] ? name : nil;
    }
    @catch (NSException *exception) {
        return nil;
    }
}

+ (BOOL)control:(UIControl *)control hasTapActionContaining:(NSString *)needle {
    if (![control isKindOfClass:UIControl.class] || needle.length == 0)
        return NO;
    @try {
        for (id target in [control allTargets]) {
            id realTarget = (target == [NSNull null]) ? nil : target;
            NSArray<NSString *> *actions = [control actionsForTarget:realTarget
                                                     forControlEvent:UIControlEventTouchUpInside];
            for (NSString *action in actions) {
                if ([action rangeOfString:needle options:NSCaseInsensitiveSearch].location != NSNotFound) {
                    return YES;
                }
            }
        }
    }
    @catch (NSException *exception) {
    }
    return NO;
}

@end
