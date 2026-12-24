#import "../../Utils.h"
#import "../../App/SPKStabilityGuard.h"
#import "../../AssetUtils.h"
#import "../../Shared/Account/SPKAccountManager.h"
#import "../../Shared/Navigation/SPKTabConfiguration.h"
#import <objc/message.h>
#import <objc/runtime.h>

static const void *kSPKSavedTabIntentPendingKey = &kSPKSavedTabIntentPendingKey;
static const void *kSPKSavedTabFallbackHostKey = &kSPKSavedTabFallbackHostKey;
static const void *kSPKSavedTabButtonKey = &kSPKSavedTabButtonKey;
static const void *kSPKSavedTabButtonIdentityKey = &kSPKSavedTabButtonIdentityKey;
static const void *kSPKSavedTabOriginalImagesKey = &kSPKSavedTabOriginalImagesKey;
static const void *kSPKSavedTabOriginalLabelKey = &kSPKSavedTabOriginalLabelKey;
static const void *kSPKSavedTabSuppressedOverlaysKey = &kSPKSavedTabSuppressedOverlaysKey;

static NSUInteger spk_savedTabRoutingBypassGeneration = 0;
static NSTimeInterval spk_savedTabRoutingBypassDeadline = 0;

static BOOL SPKSavedTabRoutingBypassActive(void) {
    return spk_savedTabRoutingBypassDeadline > NSDate.timeIntervalSinceReferenceDate;
}

extern "C" void SPKBeginSavedTabRoutingBypass(void) {
    NSUInteger generation = ++spk_savedTabRoutingBypassGeneration;
    spk_savedTabRoutingBypassDeadline = NSDate.timeIntervalSinceReferenceDate + 2.5;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (spk_savedTabRoutingBypassGeneration == generation) {
            spk_savedTabRoutingBypassDeadline = 0;
        }
    });
}

extern "C" void SPKEndSavedTabRoutingBypass(void) {
    ++spk_savedTabRoutingBypassGeneration;
    spk_savedTabRoutingBypassDeadline = 0;
}

static NSString *SPKSavedCarrierIdentifier(void) {
    if (SPKStabilityGuardIsSafeStartupMode())
        return SPKTabSavedCarrierNone;
    return SPKEffectiveSavedCarrier();
}

// The Classic layout has no switch for Messages, so a value left by another layout is ignored.
static BOOL SPKMessagesTabHidden(void) {
    if (SPKStabilityGuardIsSafeStartupMode())
        return NO;
    NSString *layout = SPKNormalizedTabLayout([SPKUtils getStringPref:SPKPrefTabLayout]);
    if (!SPKTabOccupiesBarSlot(SPKTabIdentifierDirect, layout))
        return NO;
    return [SPKUtils getBoolPref:SPKTabHidePreferenceKey(SPKTabIdentifierDirect)];
}

// The Create button has no name, so its number is used.
static BOOL SPKIsCreateSurface(IGMainAppSurfaceIntent *surface) {
    if (!surface)
        return NO;
    @try {
        return [(NSNumber *)[surface valueForKey:@"_subtype"] unsignedIntegerValue] == 3;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

static BOOL SPKHasSavedTabDestination(void) {
    return ![SPKSavedCarrierIdentifier() isEqualToString:SPKTabSavedCarrierNone];
}

static BOOL SPKSavedTabPreferenceMayEnable(void) {
    NSString *baseKey = SPKPrefSavedTabCarrier;
    NSDictionary<NSString *, id> *preferences = NSUserDefaults.standardUserDefaults.dictionaryRepresentation;
    for (NSString *key in preferences) {
        if (([key isEqualToString:baseKey] || [key hasSuffix:[@"_" stringByAppendingString:baseKey]]) &&
            ![SPKNormalizedSavedCarrier(preferences[key]) isEqualToString:SPKTabSavedCarrierNone]) {
            return YES;
        }
    }
    return NO;
}

static NSString *SPKTabIdentifierForSurface(IGMainAppSurfaceIntent *surface) {
    if (![surface isKindOfClass:%c(IGMainAppSurfaceIntent)]) return nil;
    NSString *tab = [surface tabStringFromSurfaceIntent];
    if ([tab isEqualToString:@"FEED"]) return SPKTabIdentifierFeed;
    if ([tab isEqualToString:@"CLIPS"]) return SPKTabIdentifierClips;
    if ([tab isEqualToString:@"DIRECT"]) return SPKTabIdentifierDirect;
    if ([tab isEqualToString:@"SEARCH"]) return SPKTabIdentifierSearch;
    if ([tab isEqualToString:@"PROFILE"]) return SPKTabIdentifierProfile;
    return nil;
}

static BOOL SPKIsSavedCarrierSurface(IGMainAppSurfaceIntent *surface) {
    NSString *carrier = SPKSavedCarrierIdentifier();
    if ([carrier isEqualToString:SPKTabSavedCarrierNone])
        return NO;
    NSString *identifier = SPKTabIdentifierForSurface(surface);
    return identifier && [identifier isEqualToString:carrier];
}

static BOOL SPKIsSavedViewController(UIViewController *controller) {
    NSString *className = NSStringFromClass(controller.class);
    return [className containsString:@"SavedMediaCollectionsViewController"] ||
           [className containsString:@"IGSavedMediaViewController"];
}

static UINavigationController *SPKNativeSavedNavigationController(IGTabBarController *controller) {
    id manager = [SPKUtils getIvarForObj:controller name:"_viewControllerManager"];
    SEL selector = NSSelectorFromString(@"savedCollectionsNavigationController");
    if (!manager || ![manager respondsToSelector:selector])
        return nil;

    id candidate = ((id (*)(id, SEL))objc_msgSend)(manager, selector);
    return [candidate isKindOfClass:[UINavigationController class]] ? candidate : nil;
}

// Runs at every layout, so the answer is kept with the button.
static NSString *SPKTabIdentifierForButton(IGTabBarButton *button) {
    id cachedIdentity = objc_getAssociatedObject(button, kSPKSavedTabButtonIdentityKey);
    if ([cachedIdentity isKindOfClass:[NSString class]])
        return cachedIdentity;
    if ([cachedIdentity isKindOfClass:[NSNull class]])
        return nil;

    NSString *identifier = button.accessibilityIdentifier;
    if (identifier.length == 0)
        return nil;

    NSString *normalized = identifier.lowercaseString;
    NSString *resolved = nil;
    if ([normalized containsString:@"reels"] || [normalized containsString:@"clips"])
        resolved = SPKTabIdentifierClips;
    else if ([normalized containsString:@"direct"] || [normalized containsString:@"inbox"])
        resolved = SPKTabIdentifierDirect;
    else if ([normalized containsString:@"explore"] || [normalized containsString:@"search"])
        resolved = SPKTabIdentifierSearch;
    else if ([normalized containsString:@"profile"])
        resolved = SPKTabIdentifierProfile;
    else if ([normalized containsString:@"feed"] || [normalized containsString:@"timeline"] ||
             [normalized containsString:@"home"])
        resolved = SPKTabIdentifierFeed;
    else if ([normalized containsString:@"camera"] || [normalized containsString:@"create"])
        resolved = SPKTabIdentifierCreate;

    // "Unknown" is kept too, so the search is not repeated.
    objc_setAssociatedObject(button, kSPKSavedTabButtonIdentityKey, resolved ?: (id)[NSNull null],
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return resolved;
}

static UIImage *SPKSavedTabImage(BOOL filledImage) {
    static UIImage *outline;
    static UIImage *filled;
    if (filledImage) {
        if (!filled) {
            filled = [[SPKAssetUtils instagramIconNamed:@"save_filled" pointSize:24.0]
                imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        }
        return filled;
    }

    if (!outline) {
        outline = [[SPKAssetUtils instagramIconNamed:@"save" pointSize:24.0]
            imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    }
    return outline;
}

static void SPKRememberOriginalTabImage(UIButton *button, UIControlState state, UIImage *image) {
    if (!image || image == SPKSavedTabImage(NO) || image == SPKSavedTabImage(YES))
        return;

    NSMutableDictionary<NSNumber *, UIImage *> *originalImages = objc_getAssociatedObject(button, kSPKSavedTabOriginalImagesKey);
    if (!originalImages) {
        originalImages = [NSMutableDictionary dictionary];
        objc_setAssociatedObject(button, kSPKSavedTabOriginalImagesKey, originalImages, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    originalImages[@(state)] = image;
}

static NSString *const kSPKSavedTabAccessibilityLabel = @"Saved";

static void SPKConfigureSavedTabButtonInstance(UIButton *button) {
    if (![button isKindOfClass:[UIButton class]])
        return;

    NSString *identifier = SPKTabIdentifierForButton((IGTabBarButton *)button);
    BOOL shouldDisplaySaved = identifier && [identifier isEqualToString:SPKSavedCarrierIdentifier()];

    UIControlState states[] = {
        UIControlStateNormal,
        UIControlStateHighlighted,
        UIControlStateSelected,
        UIControlStateSelected | UIControlStateHighlighted,
    };

    // Hides what is drawn over the button, such as the profile picture. Only the Saved icon
    // stays.
    NSHashTable<UIView *> *suppressed = objc_getAssociatedObject(button, kSPKSavedTabSuppressedOverlaysKey);
    if (shouldDisplaySaved) {
        if (!suppressed) {
            suppressed = [NSHashTable weakObjectsHashTable];
            objc_setAssociatedObject(button, kSPKSavedTabSuppressedOverlaysKey, suppressed, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        NSMutableArray<UIView *> *candidates = [NSMutableArray array];
        for (NSString *ivar in @[ @"_customView", @"_customOverlayView" ]) {
            UIView *overlay = [SPKUtils getIvarForObj:button name:ivar.UTF8String];
            if ([overlay isKindOfClass:[UIView class]])
                [candidates addObject:overlay];
        }
        // On the profile tab, everything but the icon is hidden. Elsewhere, only images: dots
        // and badges stay.
        BOOL drawsAvatar = [identifier isEqualToString:SPKTabIdentifierProfile];
        for (UIView *subview in button.subviews) {
            if (subview == button.imageView || subview == button.titleLabel)
                continue;
            if (drawsAvatar || [subview isKindOfClass:[UIImageView class]])
                [candidates addObject:subview];
        }
        // Remembers what was hidden here, so only that is shown again.
        for (UIView *view in candidates) {
            if (view.hidden)
                continue;
            view.hidden = YES;
            [suppressed addObject:view];
        }
        // The button may not have been using its own image.
        if (button.imageView.hidden)
            button.imageView.hidden = NO;
    } else if (suppressed) {
        for (UIView *view in suppressed.allObjects)
            view.hidden = NO;
        objc_setAssociatedObject(button, kSPKSavedTabSuppressedOverlaysKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    if (!shouldDisplaySaved) {
        NSDictionary<NSNumber *, UIImage *> *originalImages = objc_getAssociatedObject(button, kSPKSavedTabOriginalImagesKey);
        for (NSUInteger index = 0; index < sizeof(states) / sizeof(states[0]); index++) {
            UIControlState state = states[index];
            UIImage *originalImage = originalImages[@(state)];
            if (originalImage && [button imageForState:state] != originalImage) {
                [button setImage:originalImage forState:state];
            }
        }
        NSString *originalLabel = objc_getAssociatedObject(button, kSPKSavedTabOriginalLabelKey);
        if (originalLabel && [button.accessibilityLabel isEqualToString:kSPKSavedTabAccessibilityLabel]) {
            button.accessibilityLabel = originalLabel;
        }
        return;
    }

    objc_setAssociatedObject(button, kSPKSavedTabButtonKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(button, kSPKSavedTabButtonIdentityKey, identifier, OBJC_ASSOCIATION_COPY_NONATOMIC);

    if (!objc_getAssociatedObject(button, kSPKSavedTabOriginalLabelKey) &&
        button.accessibilityLabel.length > 0 &&
        ![button.accessibilityLabel isEqualToString:kSPKSavedTabAccessibilityLabel]) {
        objc_setAssociatedObject(button, kSPKSavedTabOriginalLabelKey, button.accessibilityLabel, OBJC_ASSOCIATION_COPY_NONATOMIC);
    }

    for (NSUInteger index = 0; index < sizeof(states) / sizeof(states[0]); index++) {
        UIControlState state = states[index];
        SPKRememberOriginalTabImage(button, state, [button imageForState:state]);
    }

    UIImage *outline = SPKSavedTabImage(NO);
    UIImage *filled = SPKSavedTabImage(YES);

    if (outline && [button imageForState:UIControlStateNormal] != outline) {
        [button setImage:outline forState:UIControlStateNormal];
    }
    if (outline && [button imageForState:UIControlStateHighlighted] != outline) {
        [button setImage:outline forState:UIControlStateHighlighted];
    }
    if (filled && [button imageForState:UIControlStateSelected] != filled) {
        [button setImage:filled forState:UIControlStateSelected];
    }
    if (filled && [button imageForState:UIControlStateSelected | UIControlStateHighlighted] != filled) {
        [button setImage:filled forState:UIControlStateSelected | UIControlStateHighlighted];
    }
    // Only when it changes, or the button would lay itself out forever.
    if (![button.accessibilityLabel isEqualToString:kSPKSavedTabAccessibilityLabel]) {
        button.accessibilityLabel = kSPKSavedTabAccessibilityLabel;
    }
}

// The button on screen for a tab.
static UIButton *SPKBarButtonForIdentifier(IGTabBarController *controller, NSString *identifier) {
    if (!identifier || [identifier isEqualToString:SPKTabSavedCarrierNone] ||
        ![controller respondsToSelector:@selector(_buttonForTabBarSurface:)])
        return nil;
    NSArray *surfaces = [SPKUtils getIvarForObj:controller name:"_tabBarSurfaces"];
    if (![surfaces isKindOfClass:[NSArray class]])
        return nil;
    for (IGMainAppSurfaceIntent *surface in surfaces) {
        if (![identifier isEqualToString:SPKTabIdentifierForSurface(surface)])
            continue;
        id button = [controller _buttonForTabBarSurface:surface];
        return [button isKindOfClass:[UIButton class]] ? button : nil;
    }
    return nil;
}

// Gives each tab button its name.
static void SPKStampTabButtonIdentities(IGTabBarController *controller) {
    NSDictionary<NSString *, NSString *> *identifiersByIvar = @{
        @"_timelineButton" : SPKTabIdentifierFeed,
        @"_discoverVideoButton" : SPKTabIdentifierClips,
        @"_directInboxButton" : SPKTabIdentifierDirect,
        @"_exploreButton" : SPKTabIdentifierSearch,
        @"_profileButton" : SPKTabIdentifierProfile,
        @"_cameraButton" : SPKTabIdentifierCreate,
    };
    for (NSString *ivar in identifiersByIvar) {
        UIButton *button = [SPKUtils getIvarForObj:controller name:ivar.UTF8String];
        if (button)
            objc_setAssociatedObject(button, kSPKSavedTabButtonIdentityKey, identifiersByIvar[ivar], OBJC_ASSOCIATION_COPY_NONATOMIC);
    }
}

// The tab used for Saved gets its icon; the others get their own back.
static void SPKConfigureSavedTabButton(IGTabBarController *controller) {
    SPKStampTabButtonIdentities(controller);
    for (NSString *ivar in @[ @"_timelineButton", @"_discoverVideoButton", @"_directInboxButton",
                              @"_exploreButton", @"_profileButton", @"_cameraButton" ])
        SPKConfigureSavedTabButtonInstance([SPKUtils getIvarForObj:controller name:ivar.UTF8String]);

    // Asks the bar itself which button is on screen.
    NSString *carrier = SPKSavedCarrierIdentifier();
    UIButton *carrierButton = SPKBarButtonForIdentifier(controller, carrier);
    if (carrierButton) {
        objc_setAssociatedObject(carrierButton, kSPKSavedTabButtonIdentityKey, carrier, OBJC_ASSOCIATION_COPY_NONATOMIC);
        SPKConfigureSavedTabButtonInstance(carrierButton);
    }
}

// Searches the inner screens only, since the tab bar is never inside a sheet.
static IGTabBarController *SPKFindTabBarController(UIViewController *controller) {
    if (!controller)
        return nil;
    if ([controller isKindOfClass:%c(IGTabBarController)])
        return (IGTabBarController *)controller;

    for (UIViewController *child in controller.childViewControllers) {
        IGTabBarController *childMatch = SPKFindTabBarController(child);
        if (childMatch)
            return childMatch;
    }
    return nil;
}

static void SPKConfigureExistingSavedTabButton(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]])
            continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            IGTabBarController *controller = SPKFindTabBarController(window.rootViewController);
            if (controller) {
                SPKConfigureSavedTabButton(controller);
                return;
            }
        }
    }

    IGTabBarController *controller = SPKFindTabBarController(UIApplication.sharedApplication.keyWindow.rootViewController);
    SPKConfigureSavedTabButton(controller);
}

static void SPKScheduleSavedTabButtonReconciliation(void) {
    SPKConfigureExistingSavedTabButton();
    for (NSNumber *delay in @[ @0.25, @1.0 ]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            SPKConfigureExistingSavedTabButton();
        });
    }
}

static void SPKFinishSavedTabIntent(UINavigationController *navigationController, NSUInteger attempt) {
    UIViewController *top = navigationController.topViewController;
    if (SPKIsSavedViewController(top)) {
        if (objc_getAssociatedObject(navigationController, kSPKSavedTabFallbackHostKey) &&
            navigationController.viewControllers.count != 1) {
            [navigationController setViewControllers:@[ top ] animated:NO];
        }
        objc_setAssociatedObject(navigationController, kSPKSavedTabIntentPendingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }

    if (attempt >= 12) {
        objc_setAssociatedObject(navigationController, kSPKSavedTabIntentPendingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        SPKFinishSavedTabIntent(navigationController, attempt + 1);
    });
}

static void SPKOpenSavedInFallbackNavigationController(IGTabBarController *tabBarController,
                                                        UINavigationController *navigationController) {
    if (!navigationController || SPKIsSavedViewController(navigationController.topViewController))
        return;
    if (objc_getAssociatedObject(navigationController, kSPKSavedTabIntentPendingKey))
        return;

    SEL openSelector = @selector(openInternalURL:presentationConfig:controller:animated:userSession:annotation:);
    Class urlHandlerClass = NSClassFromString(@"IGURLHandler");
    if (![urlHandlerClass respondsToSelector:openSelector])
        return;
    id userSession = [SPKUtils getIvarForObj:tabBarController name:"_userSession"];
    BOOL opened = ((BOOL (*)(id, SEL, id, id, id, BOOL, id, id))objc_msgSend)(urlHandlerClass,
                                                                               openSelector,
                                                                               [NSURL URLWithString:@"instagram://saved"],
                                                                               nil,
                                                                               navigationController,
                                                                               NO,
                                                                               userSession,
                                                                               nil);
    if (!opened)
        return;
    objc_setAssociatedObject(navigationController, kSPKSavedTabIntentPendingKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(navigationController, kSPKSavedTabFallbackHostKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    SPKFinishSavedTabIntent(navigationController, 0);
}

static void SPKEnsureSavedTabDestination(IGTabBarController *controller) {
    if (!SPKHasSavedTabDestination())
        return;

    UINavigationController *nativeSavedNavigationController = SPKNativeSavedNavigationController(controller);
    if (nativeSavedNavigationController)
        return;

    UIViewController *selected = controller.selectedViewController;
    UINavigationController *navigationController = [selected isKindOfClass:[UINavigationController class]]
                                                       ? (UINavigationController *)selected
                                                       : nil;
    // Reels has its own way to be reached; any other tab is the selected one.
    if (!navigationController && [SPKSavedCarrierIdentifier() isEqualToString:SPKTabIdentifierClips])
        navigationController = [controller discoverVideoNavigationController];
    SPKOpenSavedInFallbackNavigationController(controller, navigationController);
}

// One tab change goes through two methods, so the work is done once, for the outer one.
typedef struct {
    BOOL bypassesSaved;
    BOOL selectsSaved;
    BOOL isOutermost;
} SPKSavedTabSelection;

static NSUInteger spk_savedTabSelectionDepth = 0;

static SPKSavedTabSelection SPKBeginSavedTabSelection(IGMainAppSurfaceIntent *surface) {
    BOOL isSavedCarrier = SPKIsSavedCarrierSurface(surface);
    BOOL bypassesSaved = isSavedCarrier && SPKSavedTabRoutingBypassActive();
    SPKSavedTabSelection selection = {
        .bypassesSaved = bypassesSaved,
        .selectsSaved = isSavedCarrier && !bypassesSaved,
        .isOutermost = (spk_savedTabSelectionDepth == 0),
    };
    spk_savedTabSelectionDepth++;
    return selection;
}

static void SPKFinishSavedTabSelection(IGTabBarController *controller, SPKSavedTabSelection selection) {
    if (spk_savedTabSelectionDepth > 0) {
        spk_savedTabSelectionDepth--;
    }
    if (!selection.isOutermost)
        return;

    if (selection.bypassesSaved) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            SPKEndSavedTabRoutingBypass();
        });
    }
    if (selection.selectsSaved) {
        dispatch_async(dispatch_get_main_queue(), ^{
            SPKConfigureSavedTabButton(controller);
            SPKEnsureSavedTabDestination(controller);
        });
    }
}

static BOOL SPKHandleSavedCarrierButtonPress(IGTabBarController *controller, NSString *identifier) {
    if (!identifier || ![SPKSavedCarrierIdentifier() isEqualToString:identifier])
        return NO;
    NSArray *surfaces = [SPKUtils getIvarForObj:controller name:"_tabBarSurfaces"];
    for (IGMainAppSurfaceIntent *surface in surfaces) {
        NSString *surfaceIdentifier = SPKTabIdentifierForSurface(surface);
        if (surfaceIdentifier && [surfaceIdentifier isEqualToString:identifier]) {
            [controller setSelectedTabBarSurface:surface animated:YES];
            SPKConfigureSavedTabButton(controller);
            dispatch_async(dispatch_get_main_queue(), ^{ SPKEnsureSavedTabDestination(controller); });
            return YES;
        }
    }
    return NO;
}

static NSString *SPKSelectorForLaunchTabPreference(NSString *preference) {
    if ([preference isEqualToString:@"feed"])
        return @"_timelineButtonPressed";
    if ([preference isEqualToString:@"reels"])
        return @"_discoverVideoButtonPressed";
    if ([preference isEqualToString:@"inbox"])
        return @"_directInboxButtonPressed";
    if ([preference isEqualToString:@"explore"])
        return @"_exploreButtonPressed";
    if ([preference isEqualToString:@"profile"])
        return @"_profileButtonPressed";
    return nil;
}

static NSString *SPKSelectorForSurfaceIntent(IGMainAppSurfaceIntent *surface) {
    if (!surface || ![surface isKindOfClass:%c(IGMainAppSurfaceIntent)])
        return nil;
    NSString *tab = [surface tabStringFromSurfaceIntent];
    if ([tab isEqualToString:@"FEED"])
        return @"_timelineButtonPressed";
    if ([tab isEqualToString:@"CLIPS"])
        return @"_discoverVideoButtonPressed";
    if ([tab isEqualToString:@"DIRECT"])
        return @"_directInboxButtonPressed";
    if ([tab isEqualToString:@"SEARCH"])
        return @"_exploreButtonPressed";
    if ([tab isEqualToString:@"PROFILE"])
        return @"_profileButtonPressed";
    return nil;
}

BOOL isSurfaceShown(IGMainAppSurfaceIntent *surface) {
    if (SPKStabilityGuardIsSafeStartupMode()) {
        return YES;
    }
    NSString *identifier = SPKTabIdentifierForSurface(surface);
    NSString *carrier = SPKSavedCarrierIdentifier();
    // Saved uses the place of a hidden tab, which must therefore stay.
    if (identifier && [identifier isEqualToString:carrier])
        return YES;
    NSString *hideKey = identifier ? SPKTabHidePreferenceKey(identifier) : nil;
    if (hideKey.length > 0 && [SPKUtils getBoolPref:hideKey])
        return NO;
    if (SPKIsCreateSurface(surface) && [SPKUtils getBoolPref:@"interface_hide_create_tab"])
        return NO;
    return YES;
}

// The bar always needs one tab.
static id SPKFallbackDestinationSurface(NSDictionary<NSString *, id> *knownSurfaces) {
    id fallback = knownSurfaces[SPKTabIdentifierFeed];
    if (fallback)
        return fallback;
    for (NSString *identifier in SPKCanonicalTabIdentifiers()) {
        if (knownSurfaces[identifier])
            return knownSurfaces[identifier];
    }
    return nil;
}

NSArray *filterSurfacesArray(NSArray *surfaces) {
    if (![surfaces isKindOfClass:[NSArray class]] || SPKStabilityGuardIsSafeStartupMode())
        return surfaces ?: @[];

    NSMutableDictionary<NSString *, id> *knownSurfaces = [NSMutableDictionary dictionary];
    NSMutableArray *unknownSurfaces = [NSMutableArray array];
    for (id surface in surfaces) {
        NSString *identifier = SPKTabIdentifierForSurface(surface);
        if (identifier.length > 0 && !knownSurfaces[identifier])
            knownSurfaces[identifier] = surface;
        else if (!identifier)
            [unknownSurfaces addObject:surface];
    }

    NSMutableArray *filtered = [NSMutableArray array];
    NSString *layout = SPKNormalizedTabLayout([SPKUtils getStringPref:SPKPrefTabLayout]);
    if (![layout isEqualToString:SPKTabLayoutCustom]) {
        // Default and Classic keep Instagram's order: hidden tabs are only removed.
        for (id surface in surfaces) {
            if (isSurfaceShown(surface))
                [filtered addObject:surface];
        }
    } else {
        NSString *savedCarrier = SPKSavedCarrierIdentifier();
        for (NSString *identifier in SPKNormalizeTabOrder([NSUserDefaults.standardUserDefaults objectForKey:SPKPrefCustomTabOrder])) {
            // Saved is shown in place of another tab, which is skipped at its own place.
            BOOL isSavedEntry = [identifier isEqualToString:SPKTabIdentifierSaved];
            if (isSavedEntry && !SPKHasSavedTabDestination())
                continue;
            if (!isSavedEntry && [identifier isEqualToString:savedCarrier])
                continue;
            id surface = knownSurfaces[isSavedEntry ? savedCarrier : identifier];
            if (surface && isSurfaceShown(surface))
                [filtered addObject:surface];
        }
        // Unknown tabs stay, so an Instagram update never loses one.
        for (id surface in unknownSurfaces) {
            if (isSurfaceShown(surface))
                [filtered addObject:surface];
        }
    }

    for (id surface in filtered) {
        if (SPKTabIdentifierForSurface(surface))
            return filtered;
    }
    id fallback = SPKFallbackDestinationSurface(knownSurfaces);
    if (fallback)
        [filtered insertObject:fallback atIndex:0];
    return filtered;
}

// The buttons are given to the bar again in the chosen order.
static void SPKApplyCustomTabButtonOrder(IGTabBarController *controller) {
    if (SPKStabilityGuardIsSafeStartupMode())
        return;
    if (![SPKNormalizedTabLayout([SPKUtils getStringPref:SPKPrefTabLayout]) isEqualToString:SPKTabLayoutCustom])
        return;

    id<SPKTabBarViewRepresentable> bar = (id<SPKTabBarViewRepresentable>)controller.tabBar;
    if (![bar respondsToSelector:@selector(addTabButton:)] ||
        ![bar respondsToSelector:@selector(clearTabButtons)] ||
        ![bar respondsToSelector:@selector(buttons)] ||
        ![controller respondsToSelector:@selector(_buttonForTabBarSurface:)])
        return;

    NSArray *surfaces = [SPKUtils getIvarForObj:controller name:"_tabBarSurfaces"];
    if (![surfaces isKindOfClass:[NSArray class]] || surfaces.count == 0)
        return;

    id selectedSurface = [controller respondsToSelector:@selector(selectedTabBarSurface)]
                             ? [controller selectedTabBarSurface]
                             : nil;
    NSMutableArray<UIView *> *desired = [NSMutableArray array];
    NSInteger selectedIndex = NSNotFound;
    for (id surface in surfaces) {
        id button = [controller _buttonForTabBarSurface:surface];
        if (![button isKindOfClass:[UIView class]])
            continue;
        if (selectedSurface && surface == selectedSurface)
            selectedIndex = (NSInteger)desired.count;
        [desired addObject:button];
    }
    if (desired.count == 0)
        return;

    NSArray *current = bar.buttons;
    if ([current isKindOfClass:[NSArray class]] && [current isEqualToArray:desired])
        return;

    [bar clearTabButtons];
    for (UIView *button in desired)
        [bar addTabButton:button];
    if (selectedIndex != NSNotFound && [bar respondsToSelector:@selector(setSelectedTabBarItemIndex:)])
        [bar setSelectedTabBarItemIndex:selectedIndex];
    [controller.tabBar setNeedsLayout];
}

// Instagram sometimes writes its full list again, which would highlight the wrong button.
static void SPKFilterTabBarSurfacesIvar(IGTabBarController *controller) {
    NSArray *surfaces = [SPKUtils getIvarForObj:controller name:"_tabBarSurfaces"];
    if ([surfaces isKindOfClass:[NSArray class]])
        [SPKUtils setIvarForObj:controller name:"_tabBarSurfaces" value:filterSurfacesArray(surfaces)];
}

static void SPKSyncTabBarSelectionIndex(IGTabBarController *controller) {
    if (SPKStabilityGuardIsSafeStartupMode())
        return;
    id<SPKTabBarViewRepresentable> bar = (id<SPKTabBarViewRepresentable>)controller.tabBar;
    if (![bar respondsToSelector:@selector(setSelectedTabBarItemIndex:)] ||
        ![controller respondsToSelector:@selector(selectedTabBarSurface)])
        return;
    id selectedSurface = [controller selectedTabBarSurface];
    NSArray *surfaces = [SPKUtils getIvarForObj:controller name:"_tabBarSurfaces"];
    if (!selectedSurface || ![surfaces isKindOfClass:[NSArray class]])
        return;
    NSUInteger index = [surfaces indexOfObject:selectedSurface];
    if (index != NSNotFound)
        [bar setSelectedTabBarItemIndex:(NSInteger)index];
}

// Only for Messages, whose header has a button for the tweak.
static BOOL SPKShouldHideTabBarForSingleTab(void) {
    return [SPKUtils getBoolPref:SPKPrefHideTabBarWhenSingle] && SPKTabConfigurationIsMessagesOnly();
}

// Installed only when Saved is used. Instagram puts its own icon back, so it is replaced after
// each layout.
%group SPKSavedTabButtonHooks

%hook IGTabBarButton
- (void)layoutSubviews {
    %orig;
    SPKConfigureSavedTabButtonInstance(self);
}
%end

%end

%group SPKNavigationHooks

%hook IGTabBarControllerSwipeCoordinator
- (id)initWithSurfaces:(id)surfaces parentViewController:(id)controller enableHaptics:(_Bool)haptics launcherSet:(id)set {
    // Removes a hidden tab from the swipe
    NSArray *filtered = filterSurfacesArray(surfaces);
    return %orig(filtered, controller, haptics, set);
}

// Without this, hidden tabs would come back in the swipe.
- (void)updateSurfaces:(id)surfaces {
    %orig(filterSurfacesArray(surfaces));
}
%end

%hook IGTabBarController
- (void)viewDidLoad {
    %orig;
    NSArray *surfaces = [SPKUtils getIvarForObj:self name:"_tabBarSurfaces"];
    if (surfaces) {
        [SPKUtils setIvarForObj:self name:"_tabBarSurfaces" value:filterSurfacesArray(surfaces)];
    }
    SPKConfigureSavedTabButton(self);
}

- (void)_createAndConfigureReelsButtonIfNeeded {
    %orig;
    SPKConfigureSavedTabButton(self);
}

- (id)navigationViewControllerForAppSurfaceIntent:(IGMainAppSurfaceIntent *)surface {
    if (SPKHasSavedTabDestination() &&
        !SPKSavedTabRoutingBypassActive() &&
        SPKIsSavedCarrierSurface(surface)) {
        UINavigationController *savedNavigationController = SPKNativeSavedNavigationController(self);
        if (savedNavigationController)
            return savedNavigationController;
    }
    return %orig;
}

// Changes nothing unless this tab shows Saved.
- (void)_timelineButtonPressed {
    if (!SPKHandleSavedCarrierButtonPress(self, SPKTabIdentifierFeed)) %orig;
}

- (void)_discoverVideoButtonPressed {
    if (!SPKHandleSavedCarrierButtonPress(self, SPKTabIdentifierClips)) %orig;
}

- (void)_directInboxButtonPressed {
    if (!SPKHandleSavedCarrierButtonPress(self, SPKTabIdentifierDirect)) %orig;
}

- (void)_exploreButtonPressed {
    if (!SPKHandleSavedCarrierButtonPress(self, SPKTabIdentifierSearch)) %orig;
}

- (void)_profileButtonPressed {
    if (!SPKHandleSavedCarrierButtonPress(self, SPKTabIdentifierProfile)) %orig;
}

- (void)_setSelectedTabBarSurface:(IGMainAppSurfaceIntent *)surface
                   isTabBarAction:(BOOL)isTabBarAction
                         animated:(BOOL)animated
                 navigationAction:(NSUInteger)navigationAction
                skipMainFeedFetch:(BOOL)skipMainFeedFetch {
    SPKFilterTabBarSurfacesIvar(self);
    SPKSavedTabSelection selection = SPKBeginSavedTabSelection(surface);
    %orig;
    SPKFinishSavedTabSelection(self, selection);
}

// Instagram calls one or the other, so both do the same work.
- (void)_setSelectedTabBarSurface:(IGMainAppSurfaceIntent *)surface
                   isTabBarAction:(BOOL)isTabBarAction
                         animated:(BOOL)animated
                 navigationAction:(NSUInteger)navigationAction
                skipMainFeedFetch:(BOOL)skipMainFeedFetch
                  animateIndicator:(BOOL)animateIndicator {
    SPKFilterTabBarSurfacesIvar(self);
    SPKSavedTabSelection selection = SPKBeginSavedTabSelection(surface);
    %orig;
    SPKFinishSavedTabSelection(self, selection);
}

- (void)viewDidLayoutSubviews {
    %orig;
    if (SPKStabilityGuardIsSafeStartupMode()) {
        return;
    }
    if (SPKShouldHideTabBarForSingleTab()) {
        self.tabBar.hidden = YES;
    }
}

- (void)viewWillAppear:(BOOL)animated {
    %orig;
    if (SPKStabilityGuardIsSafeStartupMode())
        return;

    static BOOL appliedLaunchTab = NO;
    if (appliedLaunchTab)
        return;
    appliedLaunchTab = YES;

    NSString *launchPref = [SPKUtils getStringPref:@"interface_launch_tab"];
    NSString *selectorName = SPKSelectorForLaunchTabPreference(launchPref);

    NSArray *rawSurfaces = [SPKUtils getIvarForObj:self name:"_tabBarSurfaces"];
    NSArray *enabledSurfaces = filterSurfacesArray(rawSurfaces);

    BOOL feedHidden = [SPKUtils getBoolPref:@"interface_hide_feed_tab"];

    BOOL usesCustomOrder = [SPKNormalizedTabLayout([SPKUtils getStringPref:SPKPrefTabLayout])
        isEqualToString:SPKTabLayoutCustom];

    if ([launchPref isEqualToString:@"default"]) {
        BOOL feedIsEnabled = NO;
        for (IGMainAppSurfaceIntent *s in enabledSurfaces) {
            if ([[s tabStringFromSurfaceIntent] isEqualToString:@"FEED"]) {
                feedIsEnabled = YES;
                break;
            }
        }
        if (usesCustomOrder && enabledSurfaces.count > 0) {
            // Instagram opens on the feed, even when another tab is first. The first tab opens
            // instead.
            selectorName = SPKSelectorForSurfaceIntent(enabledSurfaces.firstObject);
        } else if ((!feedIsEnabled || feedHidden) && enabledSurfaces.count > 0) {
            selectorName = SPKSelectorForSurfaceIntent(enabledSurfaces.firstObject);
        } else if (feedHidden) {
            // When the list cannot be read
            if (![SPKUtils getBoolPref:@"interface_hide_msgs_tab"]) {
                selectorName = @"_directInboxButtonPressed";
            } else if (![SPKUtils getBoolPref:@"interface_hide_reels_tab"]) {
                selectorName = @"_discoverVideoButtonPressed";
            } else if (![SPKUtils getBoolPref:@"interface_hide_explore_tab"]) {
                selectorName = @"_exploreButtonPressed";
            } else if (![SPKUtils getBoolPref:@"interface_hide_profile_tab"]) {
                selectorName = @"_profileButtonPressed";
            }
        }
    } else if (selectorName.length > 0) {
        BOOL chosenIsEnabled = NO;
        for (IGMainAppSurfaceIntent *s in enabledSurfaces) {
            NSString *sel = SPKSelectorForSurfaceIntent(s);
            if ([sel isEqualToString:selectorName]) {
                chosenIsEnabled = YES;
                break;
            }
        }
        if (!chosenIsEnabled && enabledSurfaces.count > 0) {
            selectorName = SPKSelectorForSurfaceIntent(enabledSurfaces.firstObject);
        }
    }

    SEL selector = selectorName.length > 0 ? NSSelectorFromString(selectorName) : nil;
    if (selector && [self respondsToSelector:selector]) {
        ((void (*)(id, SEL))objc_msgSend)(self, selector);
        SPKFilterTabBarSurfacesIvar(self);
        SPKSyncTabBarSelectionIndex(self);
    }

    if (!SPKStabilityGuardIsSafeStartupMode()) {
        if ([self respondsToSelector:@selector(_updateTabBarVisibilityForController:)] && self.selectedViewController) {
            [self _updateTabBarVisibilityForController:self.selectedViewController];
        }
    }
}

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    SPKConfigureSavedTabButton(self);
    if (SPKStabilityGuardIsSafeStartupMode()) {
        return;
    }
    if (SPKShouldHideTabBarForSingleTab()) {
        if ([self respondsToSelector:@selector(_updateTabBarVisibilityForController:)] && self.selectedViewController) {
            [self _updateTabBarVisibilityForController:self.selectedViewController];
        }
    }
}

- (void)_layoutTabBar {
    // Keeps the right icon highlighted
    NSArray *_tabBarSurfaces = [SPKUtils getIvarForObj:self name:"_tabBarSurfaces"];

    [SPKUtils setIvarForObj:self name:"_tabBarSurfaces" value:filterSurfacesArray(_tabBarSurfaces)];

    %orig;
    SPKConfigureSavedTabButton(self);
    SPKApplyCustomTabButtonOrder(self);
}

- (id)_buttonForTabBarSurface:(id)surface {
    // Leaves a hidden tab out of the bar
    id button = %orig(surface);

    if (!isSurfaceShown(surface)) {
        return nil;
    }

    return button;
}

- (BOOL)_shouldTabBarBeHiddenForController:(id)controller {
    if (SPKStabilityGuardIsSafeStartupMode()) {
        return %orig;
    }
    if (SPKShouldHideTabBarForSingleTab()) {
        return YES;
    }
    return %orig;
}
%end

%hook _TtC18IGNavConfiguration18IGNavConfiguration
- (NSInteger)tabOrdering {
    if (SPKStabilityGuardIsSafeStartupMode())
        return %orig;
    NSString *layout = SPKNormalizedTabLayout([SPKUtils getStringPref:SPKPrefTabLayout]);
    if ([layout isEqualToString:SPKTabLayoutClassic])
        return 0;
    // Only the Custom layout changes the order.
    if ([layout isEqualToString:SPKTabLayoutCustom])
        return 1;
    return %orig;
}
- (BOOL)isTabSwipingEnabled {
    if (SPKStabilityGuardIsSafeStartupMode())
        return %orig;

    if ([[SPKUtils getStringPref:@"interface_swipe_tabs"] isEqualToString:@"enabled"])
        return YES;
    else if ([[SPKUtils getStringPref:@"interface_swipe_tabs"] isEqualToString:@"disabled"])
        return NO;

    return %orig;
}
- (void)setIsTabSwipingEnabled:(BOOL)arg1 {
    if (SPKStabilityGuardIsSafeStartupMode() ||
        [[SPKUtils getStringPref:@"interface_swipe_tabs"] isEqualToString:@"default"]) {
        %orig;
    }
}
%end

%hook IGHomeFeedHeaderView
- (void)didMoveToWindow {
    %orig;

    if (SPKStabilityGuardIsSafeStartupMode())
        return;

    if (SPKMessagesTabHidden()) {
        // The Messages button of the feed header.
        UIView *messagesButton = [self respondsToSelector:@selector(directButton)] ? ((id (*)(id, SEL))objc_msgSend)(self, @selector(directButton)) : nil;
        if ([messagesButton isKindOfClass:UIView.class])
            [messagesButton removeFromSuperview];
    }
}
%end

%hook IGMainAppScrollingContainerViewController
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture {
    if (SPKStabilityGuardIsSafeStartupMode())
        return %orig;
    if (![gesture isKindOfClass:[UIPanGestureRecognizer class]])
        return %orig;

    UIPanGestureRecognizer *pan = (UIPanGestureRecognizer *)gesture;
    CGPoint velocity = [pan velocityInView:pan.view];
    CGPoint translation = [pan translationInView:pan.view];
    UIViewController *activeVC = [SPKUtils getIvarForObj:self name:"_activeViewController"];

    // Swiping right opens the camera.
    if ([SPKUtils getBoolPref:@"interface_hide_feed_tab"] && (velocity.x > 0 || translation.x > 0)) {
        UIViewController *creationVC = [SPKUtils getIvarForObj:self name:"_creationViewController"];
        if (activeVC && creationVC && activeVC != creationVC)
            return NO;
    }

    // Swiping left opens the inbox, unless Messages is hidden.
    if (SPKMessagesTabHidden() && (velocity.x < 0 || translation.x < 0)) {
        UIViewController *inboxVC = [SPKUtils getIvarForObj:self name:"_directInboxNavController"];
        if (activeVC && inboxVC && activeVC != inboxVC)
            return NO;
    }
    return %orig;
}
%end

%end

// Nothing to do when every tab setting has its default value.
static BOOL SPKTabConfigurationIsCustomized(void) {
    if (SPKSavedTabPreferenceMayEnable())
        return YES;
    if (![SPKNormalizedTabLayout([SPKUtils getStringPref:SPKPrefTabLayout]) isEqualToString:SPKTabLayoutDefault])
        return YES;
    if (![[SPKUtils getStringPref:SPKPrefLaunchTab] isEqualToString:@"default"] ||
        ![[SPKUtils getStringPref:SPKPrefSwipeTabs] isEqualToString:@"default"])
        return YES;
    for (NSString *identifier in SPKTabEditableIdentifiers()) {
        if ([SPKUtils getBoolPref:SPKTabHidePreferenceKey(identifier)])
            return YES;
    }
    return [SPKUtils getBoolPref:SPKPrefHideTabBarWhenSingle];
}

extern "C" void SPKInstallNavigationHooksIfNeeded(void) {
    if (!SPKTabConfigurationIsCustomized())
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKNavigationHooks,
                       IGHomeFeedHeaderView = SPKResolveIGClass(@"IGHomeFeedHeader.IGHomeFeedHeaderView"));
        if (SPKSavedTabPreferenceMayEnable()) {
            %init(SPKSavedTabButtonHooks);
            [[NSNotificationCenter defaultCenter] addObserverForName:SPKAccountDidChangeNotification
                                                              object:nil
                                                               queue:NSOperationQueue.mainQueue
                                                          usingBlock:^(__unused NSNotification *notification) {
                SPKScheduleSavedTabButtonReconciliation();
            }];
            dispatch_async(dispatch_get_main_queue(), ^{
                SPKScheduleSavedTabButtonReconciliation();
            });
        }
    });
}
