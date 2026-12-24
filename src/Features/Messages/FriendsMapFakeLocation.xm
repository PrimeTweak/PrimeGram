// Gives Instagram the chosen place instead of the real one. The page that picks a place still
// sees the real position.

#import "../../AssetUtils.h"
#import "../../Shared/Location/SPKFakeLocation.h"
#import "../../Shared/Location/SPKFakeLocationPickerViewController.h"
#import "../../Shared/Location/SPKFakeLocationSettingsViewController.h"
#import "../../Shared/UI/SPKChrome.h"
#import "../../Utils.h"
#import <objc/runtime.h>

static Class SPKIGThreadedLocationManagerClass(void) {
    static Class cls;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        cls = NSClassFromString(@"IGThreadedLocationManager");
    });
    return cls;
}

static NSArray<CLLocation *> *SPKFakeLocationSubstitutedFixes(NSArray<CLLocation *> *locations) {
    CLLocation *fake = [SPKFakeLocation spoofedLocation];
    return fake ? @[ fake ] : locations;
}

#pragma mark - Location stack

%group SPKFakeLocationStackHooks

// Only for Instagram's own location objects.
%hook CLLocationManager
- (CLLocation *)location {
    CLLocation *fake = [SPKFakeLocation spoofedLocation];
    if (fake) {
        Class threaded = SPKIGThreadedLocationManagerClass();
        if (threaded && [self.delegate isKindOfClass:threaded])
            return fake;
    }
    return %orig;
}
%end

%hook IGThreadedLocationManager
- (CLLocation *)location {
    return [SPKFakeLocation spoofedLocation] ?: %orig;
}

- (void)locationManager:(CLLocationManager *)manager didUpdateLocations:(NSArray<CLLocation *> *)locations {
    %orig(manager, SPKFakeLocationSubstitutedFixes(locations));
}
%end

%hook IGLocationManager
- (CLLocation *)lastLocation {
    return [SPKFakeLocation spoofedLocation] ?: %orig;
}

- (void)locationManager:(id)manager didUpdateLocations:(NSArray<CLLocation *> *)locations {
    %orig(manager, SPKFakeLocationSubstitutedFixes(locations));
}
%end

%end

extern "C" void SPKInstallFakeLocationHooksIfNeeded(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        // Always installed, since the switch depends on the account and is read each time.
        [SPKFakeLocation reloadCache];
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification
                                                          object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:^(__unused NSNotification *note) {
                                                          [SPKFakeLocation reloadCache];
                                                      }];
        %init(SPKFakeLocationStackHooks);
    });
}

#pragma mark - Friends Map button

static const NSInteger kSPKFakeLocationMapButtonTag = 0x5F4C4D42;
static const CGFloat kSPKFakeLocationMapButtonFallbackSize = 44.0;
static const CGFloat kSPKFakeLocationMapButtonFallbackSpacing = 12.0;
static const CGFloat kSPKFakeLocationMapButtonGlyphRatio = 0.5;
static const void *kSPKFakeLocationMapButtonSignatureKey = &kSPKFakeLocationMapButtonSignatureKey;

static NSHashTable<UIView *> *SPKFakeLocationMapStacks(void) {
    static NSHashTable *stacks;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        stacks = [NSHashTable weakObjectsHashTable];
    });
    return stacks;
}

static void SPKFakeLocationPresentPicker(UIView *source, NSString *title, void (^completion)(SPKFakeLocationPlace *place)) {
    [SPKFakeLocationPickerViewController presentFromViewController:[SPKUtils nearestViewControllerForView:source]
                                                      initialPlace:[SPKFakeLocation currentPlace]
                                                             title:title
                                                        completion:completion];
}

static void SPKFakeLocationNotifyApplied(SPKFakeLocationPlace *place) {
    SPKNotify(kSPKNotificationFakeLocation, @"Location updated", place.name, @"location_filled", SPKNotificationToneSuccess);
}

static NSArray<UIMenuElement *> *SPKFakeLocationMapMenuElements(UIView *source) {
    __weak UIView *weakSource = source;
    BOOL active = [SPKFakeLocation isActive];
    SPKFakeLocationPlace *current = [SPKFakeLocation currentPlace];

    UIAction *toggle = [UIAction actionWithTitle:@"Use fake location"
                                           image:[SPKAssetUtils menuIconNamed:@"location"]
                                      identifier:nil
                                         handler:^(__unused UIAction *action) {
                                             if (active) {
                                                 [SPKFakeLocation setEnabled:NO];
                                                 SPKNotify(kSPKNotificationFakeLocation, @"Fake location off", nil, @"location_filled", SPKNotificationToneInfo);
                                                 return;
                                             }
                                             if ([SPKFakeLocation setEnabled:YES]) {
                                                 SPKNotify(kSPKNotificationFakeLocation, @"Fake location on", [SPKFakeLocation currentPlace].name, @"location_filled", SPKNotificationToneSuccess);
                                                 return;
                                             }
                                             SPKFakeLocationPresentPicker(weakSource, @"Choose location", ^(SPKFakeLocationPlace *place) {
                                                 [SPKFakeLocation applyPlace:place enable:YES];
                                                 SPKFakeLocationNotifyApplied(place);
                                             });
                                         }];
    toggle.state = active ? UIMenuElementStateOn : UIMenuElementStateOff;
    if (@available(iOS 15.0, *))
        toggle.subtitle = current.name;

    UIAction *choose = [UIAction actionWithTitle:@"Choose location"
                                           image:[SPKAssetUtils menuIconNamed:@"map_pin"]
                                      identifier:nil
                                         handler:^(__unused UIAction *action) {
                                             SPKFakeLocationPresentPicker(weakSource, @"Choose location", ^(SPKFakeLocationPlace *place) {
                                                 [SPKFakeLocation applyPlace:place enable:YES];
                                                 SPKFakeLocationNotifyApplied(place);
                                             });
                                         }];

    NSMutableArray<UIMenuElement *> *savedItems = [NSMutableArray array];
    BOOL currentIsSaved = NO;
    for (SPKFakeLocationPlace *place in [SPKFakeLocation savedPlaces]) {
        BOOL matches = [SPKFakeLocation savedPlaceMatchesCurrent:place];
        currentIsSaved = currentIsSaved || matches;
        UIAction *item = [UIAction actionWithTitle:place.name.length ? place.name : [place displaySubtitle]
                                             image:[SPKAssetUtils menuIconNamed:@"location"]
                                        identifier:nil
                                           handler:^(__unused UIAction *action) {
                                               [SPKFakeLocation applyPlace:place enable:YES];
                                               SPKFakeLocationNotifyApplied(place);
                                           }];
        item.state = (active && matches) ? UIMenuElementStateOn : UIMenuElementStateOff;
        [savedItems addObject:item];
    }
    // Saved places have their own menu, so the main actions stay visible.
    NSMutableArray<UIMenuElement *> *savedChildren = [NSMutableArray array];
    if (savedItems.count)
        [savedChildren addObject:[UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:savedItems]];
    if (current && !currentIsSaved) {
        UIAction *saveCurrent = [UIAction actionWithTitle:@"Save current location"
                                                    image:[SPKAssetUtils menuIconNamed:@"location_add"]
                                               identifier:nil
                                                  handler:^(__unused UIAction *action) {
                                                      SPKFakeLocationPromptToSavePlace([SPKUtils nearestViewControllerForView:weakSource], [SPKFakeLocation currentPlace]);
                                                  }];
        [savedChildren addObject:[UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:@[ saveCurrent ]]];
    }
    UIMenu *saved = savedChildren.count
                        ? [UIMenu menuWithTitle:@"Saved places" image:[SPKAssetUtils menuIconNamed:@"save"] identifier:nil options:0 children:savedChildren]
                        : nil;

    UIAction *settings = [UIAction actionWithTitle:@"Fake location settings"
                                             image:[SPKAssetUtils menuIconNamed:@"settings"]
                                        identifier:nil
                                           handler:^(__unused UIAction *action) {
                                               [SPKUtils presentViewControllerInSheet:[SPKFakeLocationSettingsViewController new]];
                                           }];

    NSMutableArray<UIMenuElement *> *sections = [NSMutableArray array];
    [sections addObject:[UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:@[ toggle, choose ]]];
    if (saved)
        [sections addObject:[UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:@[ saved ]]];
    [sections addObject:[UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:@[ settings ]]];
    return sections;
}

// Built each time it opens; replacing it from the layout would break its animation.
static UIMenu *SPKFakeLocationMapMenu(UIView *source) {
    __weak UIView *weakSource = source;
    UIDeferredMenuElement *deferred = [UIDeferredMenuElement elementWithUncachedProvider:^(void (^completion)(NSArray<UIMenuElement *> *)) {
        completion(SPKFakeLocationMapMenuElements(weakSource));
    }];
    return [UIMenu menuWithTitle:@"" children:@[ deferred ]];
}

// Same colors as Instagram's map buttons.
static UIColor *SPKFakeLocationDynamicColor(CGFloat lightR, CGFloat lightG, CGFloat lightB, CGFloat darkR, CGFloat darkG, CGFloat darkB) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        if (traits.userInterfaceStyle == UIUserInterfaceStyleDark)
            return [UIColor colorWithRed:darkR green:darkG blue:darkB alpha:1.0];
        return [UIColor colorWithRed:lightR green:lightG blue:lightB alpha:1.0];
    }];
}

static UIColor *SPKFakeLocationMapButtonFill(void) {
    return SPKFakeLocationDynamicColor(1.0, 1.0, 1.0, 0.0952, 0.1103, 0.1229);
}

static UIColor *SPKFakeLocationMapButtonGlyphColor(void) {
    return SPKFakeLocationDynamicColor(0.0430, 0.0633, 0.0801, 0.9717, 0.9766, 0.9765);
}

static const void *kSPKFakeLocationHolderButtonKey = &kSPKFakeLocationHolderButtonKey;

// The shadow belongs to the button, so it follows the menu's animation and disappears from
// screenshots with it.
static UIButton *SPKFakeLocationMakeMapButton(CGFloat diameter) {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.frame = CGRectMake(0.0, 0.0, diameter, diameter);
    button.adjustsImageWhenHighlighted = NO;
    button.accessibilityLabel = @"Fake location";
    button.showsMenuAsPrimaryAction = YES;
    button.menu = SPKFakeLocationMapMenu(button);
    button.backgroundColor = SPKFakeLocationMapButtonFill();

    CALayer *layer = button.layer;
    layer.cornerRadius = diameter / 2.0;
    layer.cornerCurve = kCACornerCurveCircular;
    layer.masksToBounds = NO;
    layer.shadowColor = [UIColor colorWithRed:0.0430 green:0.0633 blue:0.0801 alpha:1.0].CGColor;
    layer.shadowOpacity = 0.15;
    layer.shadowOffset = CGSizeMake(0.0, 2.0);
    layer.shadowRadius = 5.0;
    layer.shadowPath = [UIBezierPath bezierPathWithOvalInRect:button.bounds].CGPath;
    return button;
}

static SPKChromeCanvas *SPKFakeLocationMakeMapHolder(CGFloat diameter) {
    SPKChromeCanvas *holder = [[SPKChromeCanvas alloc] initWithFrame:CGRectMake(0.0, 0.0, diameter, diameter)];
    // Placed by hand, or it would end up over Instagram's first button.
    holder.translatesAutoresizingMaskIntoConstraints = YES;
    holder.tag = kSPKFakeLocationMapButtonTag;
    UIButton *button = SPKFakeLocationMakeMapButton(diameter);
    [holder.contentContainer addSubview:button];
    objc_setAssociatedObject(holder, kSPKFakeLocationHolderButtonKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return holder;
}

static UIButton *SPKFakeLocationHolderButton(UIView *holder) {
    return holder ? objc_getAssociatedObject(holder, kSPKFakeLocationHolderButtonKey) : nil;
}

static void SPKFakeLocationConfigureGlyph(UIButton *button) {
    BOOL active = [SPKFakeLocation isActive];
    NSString *signature = active ? @"on" : @"off";
    if (!button || [signature isEqualToString:objc_getAssociatedObject(button, kSPKFakeLocationMapButtonSignatureKey)])
        return;
    CGFloat glyph = CGRectGetWidth(button.bounds) * kSPKFakeLocationMapButtonGlyphRatio;
    [button setImage:[SPKAssetUtils instagramIconNamed:active ? @"location_filled" : @"location"
                                             pointSize:glyph
                                         renderingMode:UIImageRenderingModeAlwaysTemplate]
            forState:UIControlStateNormal];
    button.tintColor = active ? [SPKUtils SPKColor_InstagramBlue] : SPKFakeLocationMapButtonGlyphColor();
    button.accessibilityValue = active ? @"On" : @"Off";
    objc_setAssociatedObject(button, kSPKFakeLocationMapButtonSignatureKey, signature, OBJC_ASSOCIATION_COPY_NONATOMIC);
}

static UIView *SPKFakeLocationExistingMapHolder(UIView *stack) {
    for (UIView *subview in stack.subviews) {
        if (subview.tag == kSPKFakeLocationMapButtonTag && [subview isKindOfClass:[SPKChromeCanvas class]])
            return subview;
    }
    return nil;
}

// Under Instagram's last button, with the same size and spacing.
static void SPKFakeLocationLayoutMapButton(UIView *stack) {
    [SPKFakeLocationMapStacks() addObject:stack];
    UIView *holder = SPKFakeLocationExistingMapHolder(stack);
    if (![SPKUtils getBoolPref:kSPKFakeLocationMapButtonKey]) {
        holder.hidden = YES;
        return;
    }

    NSMutableArray<UIView *> *items = [NSMutableArray array];
    for (UIView *subview in stack.subviews) {
        if (subview.tag == kSPKFakeLocationMapButtonTag || subview.hidden || subview.alpha < 0.01)
            continue;
        if (CGRectGetWidth(subview.frame) < 1.0 || CGRectGetHeight(subview.frame) < 1.0)
            continue;
        [items addObject:subview];
    }
    if (items.count == 0) {
        holder.hidden = YES;
        return;
    }

    // There is free space under the buttons, and the status bar above them.
    UIView *bottomItem = items.firstObject;
    for (UIView *item in items) {
        if (CGRectGetMaxY(item.frame) > CGRectGetMaxY(bottomItem.frame))
            bottomItem = item;
    }
    CGFloat spacing = kSPKFakeLocationMapButtonFallbackSpacing;
    CGFloat nearestAbove = -CGFLOAT_MAX;
    for (UIView *item in items) {
        CGFloat maxY = CGRectGetMaxY(item.frame);
        if (item != bottomItem && maxY <= CGRectGetMinY(bottomItem.frame) && maxY > nearestAbove)
            nearestAbove = maxY;
    }
    if (nearestAbove != -CGFLOAT_MAX)
        spacing = MAX(4.0, CGRectGetMinY(bottomItem.frame) - nearestAbove);

    // The same size as Instagram's buttons.
    CGFloat diameter = MIN(CGRectGetWidth(bottomItem.frame), CGRectGetHeight(bottomItem.frame));
    if (diameter < 1.0)
        diameter = kSPKFakeLocationMapButtonFallbackSize;

    if (!holder) {
        holder = SPKFakeLocationMakeMapHolder(diameter);
        [stack addSubview:holder];
    }
    SPKFakeLocationConfigureGlyph(SPKFakeLocationHolderButton(holder));

    // Given a size by hand, since its container starts empty.
    UIButton *button = SPKFakeLocationHolderButton(holder);
    CGRect buttonFrame = CGRectMake(0.0, 0.0, diameter, diameter);
    if (!CGRectEqualToRect(button.frame, buttonFrame)) {
        button.frame = buttonFrame;
        button.layer.cornerRadius = diameter / 2.0;
        button.layer.shadowPath = [UIBezierPath bezierPathWithOvalInRect:buttonFrame].CGPath;
    }

    CGRect expected = CGRectMake(CGRectGetMidX(bottomItem.frame) - diameter / 2.0,
                                 CGRectGetMaxY(bottomItem.frame) + spacing,
                                 diameter, diameter);
    // Moved only when needed, or it would flash while its menu opens.
    if (!holder.hidden && CGRectEqualToRect(holder.frame, expected))
        return;
    holder.hidden = NO;
    holder.frame = expected;
}

%group SPKFakeLocationMapButtonHooks

%hook IGFriendsMapSecondaryButtonsStackView
- (void)layoutSubviews {
    %orig;
    SPKFakeLocationLayoutMapButton(self);
}

// The button can be outside of its container, which must still receive its touches.
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    if (%orig)
        return YES;
    UIView *holder = SPKFakeLocationExistingMapHolder(self);
    return holder && !holder.hidden && holder.alpha > 0.01 && CGRectContainsPoint(holder.frame, point);
}
%end

%end

extern "C" void SPKInstallFriendsMapFakeLocationButtonHooksIfNeeded(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        Class stackClass = SPKResolveIGClass(@"IGFriendsMapSecondaryButtonsStackController.IGFriendsMapSecondaryButtonsStackView");
        if (!stackClass) {
            return;
        }
        [[NSNotificationCenter defaultCenter] addObserverForName:SPKFakeLocationDidChangeNotification
                                                          object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:^(__unused NSNotification *note) {
                                                          for (UIView *stack in SPKFakeLocationMapStacks().allObjects) {
                                                              SPKFakeLocationConfigureGlyph(SPKFakeLocationHolderButton(SPKFakeLocationExistingMapHolder(stack)));
                                                              [stack setNeedsLayout];
                                                          }
                                                      }];
        %init(SPKFakeLocationMapButtonHooks, IGFriendsMapSecondaryButtonsStackView = stackClass);
    });
}
