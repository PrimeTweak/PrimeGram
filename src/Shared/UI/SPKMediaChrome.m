#import "SPKMediaChrome.h"
#import "../../AssetUtils.h"
#import "../../Utils.h"
#import "../../Settings/SPKPreferences.h"
#import <objc/message.h>


static CGFloat const kSPKMediaChromeTopIconPointSize = 24.0;
static CGFloat const kSPKMediaChromeBottomIconPointSize = 24.0;

// The color of the bars before iOS 26, the same as the page.
static UIColor *SPKMediaChromeSolidBarColor(void) {
    return [SPKUtils SPKColor_InstagramGroupedBackground];
}

void SPKApplyMediaChromeNavigationBar(UINavigationBar *bar) {
    if (!bar) {
        return;
    }

    // Never blue.
    bar.tintColor = [SPKUtils SPKColor_InstagramPrimaryText];

    // The tweak's own back arrow.
    UIImage *chevron = [SPKAssetUtils instagramIconNamed:@"chevron_left"
                                               pointSize:24.0
                                           renderingMode:UIImageRenderingModeAlwaysTemplate];

    if (@available(iOS 26.0, *)) {
        // Since iOS 26, only the arrow changes.
        UINavigationBarAppearance *standard = [bar.standardAppearance copy] ?: [[UINavigationBarAppearance alloc] init];
        UINavigationBarAppearance *scrollEdge = [(bar.scrollEdgeAppearance ?: bar.standardAppearance) copy] ?: standard;
        UINavigationBarAppearance *compact = [(bar.compactAppearance ?: bar.standardAppearance) copy] ?: standard;
        if (chevron) {
            [standard setBackIndicatorImage:chevron transitionMaskImage:chevron];
            [scrollEdge setBackIndicatorImage:chevron transitionMaskImage:chevron];
            [compact setBackIndicatorImage:chevron transitionMaskImage:chevron];
        }
        bar.standardAppearance = standard;
        bar.scrollEdgeAppearance = scrollEdge;
        bar.compactAppearance = compact;
        return;
    }

    // Before iOS 26, the color of the page.
    UINavigationBarAppearance *solid = [[UINavigationBarAppearance alloc] init];
    [solid configureWithOpaqueBackground];
    solid.backgroundColor = SPKMediaChromeSolidBarColor();
    // A line, once the page has scrolled.
    solid.shadowColor = [SPKUtils SPKColor_InstagramSeparator];
    if (chevron) {
        [solid setBackIndicatorImage:chevron transitionMaskImage:chevron];
    }

    UINavigationBarAppearance *solidScrollEdge = [solid copy];
    solidScrollEdge.shadowColor = UIColor.clearColor;

    bar.standardAppearance = solid;
    bar.compactAppearance = solid;
    bar.scrollEdgeAppearance = solidScrollEdge;
}

// The back button has no title.
static void SPKApplyMediaChromeBackButtonDisplayMode(UIViewController *viewController) {
    if (@available(iOS 26.0, *))
        return;
    viewController.navigationItem.backButtonDisplayMode = UINavigationItemBackButtonDisplayModeMinimal;
}

@implementation SPKChromeNavigationController

- (void)viewDidLoad {
    [super viewDidLoad];
    SPKApplyMediaChromeNavigationBar(self.navigationBar);
    for (UIViewController *viewController in self.viewControllers) {
        SPKApplyMediaChromeBackButtonDisplayMode(viewController);
    }
}

- (void)pushViewController:(UIViewController *)viewController animated:(BOOL)animated {
    SPKApplyMediaChromeBackButtonDisplayMode(viewController);
    [super pushViewController:viewController animated:animated];
}

- (void)setViewControllers:(NSArray<UIViewController *> *)viewControllers animated:(BOOL)animated {
    for (UIViewController *viewController in viewControllers) {
        SPKApplyMediaChromeBackButtonDisplayMode(viewController);
    }
    [super setViewControllers:viewControllers animated:animated];
}

@end

UIImage *SPKMediaChromeTopIcon(NSString *resourceName) {
    return [SPKAssetUtils instagramIconNamed:(resourceName.length > 0 ? resourceName : @"more")
                                   pointSize:kSPKMediaChromeTopIconPointSize];
}

UIImage *SPKMediaChromeBottomIcon(NSString *resourceName) {
    return [SPKAssetUtils instagramIconNamed:(resourceName.length > 0 ? resourceName : @"more")
                                   pointSize:kSPKMediaChromeBottomIconPointSize];
}

static UIImage *SPKMediaChromeNormalizedTopIcon(NSString *resourceName) {
    UIImage *source = SPKMediaChromeTopIcon(resourceName);
    if (!source) {
        return nil;
    }

    CGSize canvasSize = CGSizeMake(kSPKMediaChromeTopIconPointSize, kSPKMediaChromeTopIconPointSize);
    CGSize sourceSize = source.size;
    if (sourceSize.width <= 0.0 || sourceSize.height <= 0.0) {
        return [source imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    }

    CGFloat scale = MIN(canvasSize.width / sourceSize.width, canvasSize.height / sourceSize.height);
    CGSize drawSize = CGSizeMake(sourceSize.width * scale, sourceSize.height * scale);
    CGRect drawRect = CGRectMake((canvasSize.width - drawSize.width) / 2.0,
                                 (canvasSize.height - drawSize.height) / 2.0,
                                 drawSize.width,
                                 drawSize.height);

    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:canvasSize];
    UIImage *normalized = [renderer imageWithActions:^(UIGraphicsImageRendererContext *_Nonnull context) {
        [source drawInRect:CGRectIntegral(drawRect)];
    }];
    return [normalized imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

UIImage *SPKMediaChromeTopBarIcon(NSString *resourceName) {
    return SPKMediaChromeNormalizedTopIcon(resourceName);
}

UIBarButtonItem *SPKMediaChromeTopBarButtonItem(NSString *resourceName, id target, SEL action) {
    return SPKMediaChromeTopBarButtonItemWithStyle(resourceName,
                                                   target,
                                                   action,
                                                   UIBarButtonItemStylePlain,
                                                   [SPKUtils SPKColor_InstagramPrimaryText],
                                                   nil);
}

UIBarButtonItem *SPKMediaChromeTopBarButtonItemWithTint(NSString *resourceName, id target, SEL action, UIColor *tintColor, NSString *accessibilityLabel) {
    return SPKMediaChromeTopBarButtonItemWithStyle(resourceName, target, action, UIBarButtonItemStylePlain, tintColor, accessibilityLabel);
}

UIBarButtonItem *SPKMediaChromeTopBarButtonItemWithStyle(NSString *resourceName, id target, SEL action, UIBarButtonItemStyle style, UIColor *tintColor, NSString *accessibilityLabel) {
    UIBarButtonItem *item = [[UIBarButtonItem alloc] initWithImage:SPKMediaChromeTopBarIcon(resourceName)
                                                             style:style
                                                            target:target
                                                            action:action];
    item.tintColor = tintColor ?: [SPKUtils SPKColor_InstagramPrimaryText];
    item.accessibilityLabel = accessibilityLabel;
    return item;
}

UIBarButtonItem *SPKMediaChromeTopBarMenuButtonItem(NSString *resourceName, UIMenu *menu, NSString *accessibilityLabel) {
    return SPKMediaChromeTopBarMenuButtonItemWithTint(resourceName, menu, [SPKUtils SPKColor_InstagramPrimaryText], accessibilityLabel);
}

UIBarButtonItem *SPKMediaChromeTopBarMenuButtonItemWithTint(NSString *resourceName, UIMenu *menu, UIColor *tintColor, NSString *accessibilityLabel) {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *config = [UIButtonConfiguration plainButtonConfiguration];
    config.image = SPKMediaChromeTopBarIcon(resourceName);
    config.baseForegroundColor = tintColor ?: [SPKUtils SPKColor_InstagramPrimaryText];
    config.contentInsets = NSDirectionalEdgeInsetsMake(0.0, 6.0, 0.0, 6.0);
    button.configuration = config;
    button.menu = menu;
    button.showsMenuAsPrimaryAction = YES;
    // In the order given, or iOS would change it.
    if (@available(iOS 16.0, *)) {
        button.preferredMenuElementOrder = UIContextMenuConfigurationElementOrderFixed;
    }
    button.accessibilityLabel = accessibilityLabel;
    UIBarButtonItem *item = [[UIBarButtonItem alloc] initWithCustomView:button];
    item.accessibilityLabel = accessibilityLabel;
    return item;
}

void SPKMediaChromeSetLeadingTopBarItems(UINavigationItem *navigationItem, NSArray<UIBarButtonItem *> *items) {
    if (!navigationItem) {
        return;
    }
    if (@available(iOS 16.0, *)) {
        navigationItem.leftBarButtonItems = nil;
        navigationItem.leftBarButtonItem = nil;
        navigationItem.leadingItemGroups = items.count > 0
                                               ? @[ [UIBarButtonItemGroup fixedGroupWithRepresentativeItem:nil items:items] ]
                                               : @[];
        return;
    }
    // Emptied first, or it would erase the list on iOS 15.
    navigationItem.leftBarButtonItem = nil;
    navigationItem.leftBarButtonItems = items.count > 0 ? items : nil;
}

void SPKMediaChromeSetTrailingTopBarItems(UINavigationItem *navigationItem, NSArray<UIBarButtonItem *> *items) {
    if (!navigationItem) {
        return;
    }
    if (@available(iOS 16.0, *)) {
        navigationItem.rightBarButtonItems = nil;
        navigationItem.rightBarButtonItem = nil;
        navigationItem.trailingItemGroups = items.count > 0
                                                ? @[ [UIBarButtonItemGroup fixedGroupWithRepresentativeItem:nil items:items] ]
                                                : @[];
        return;
    }
    // Same as above.
    navigationItem.rightBarButtonItem = nil;
    navigationItem.rightBarButtonItems = items.count > 0 ? items : nil;
}

void SPKMediaChromeSetTrailingTopBarItemGroups(UINavigationItem *navigationItem, NSArray<NSArray<UIBarButtonItem *> *> *groups) {
    if (!navigationItem) {
        return;
    }
    if (@available(iOS 16.0, *)) {
        NSMutableArray<UIBarButtonItemGroup *> *itemGroups = [NSMutableArray arrayWithCapacity:groups.count];
        for (NSArray<UIBarButtonItem *> *items in groups) {
            if (items.count == 0)
                continue;
            // A space keeps the groups apart.
            if (itemGroups.count > 0) {
                SEL fixedSpaceSelector = NSSelectorFromString(@"groupWithFixedSpace");
                if ([UIBarButtonItemGroup respondsToSelector:fixedSpaceSelector]) {
                    UIBarButtonItemGroup *separator = ((UIBarButtonItemGroup *(*)(id, SEL))objc_msgSend)(UIBarButtonItemGroup.class, fixedSpaceSelector);
                    if (separator)
                        [itemGroups addObject:separator];
                }
            }
            [itemGroups addObject:[UIBarButtonItemGroup fixedGroupWithRepresentativeItem:nil items:items]];
        }
        navigationItem.rightBarButtonItems = nil;
        navigationItem.rightBarButtonItem = nil;
        navigationItem.trailingItemGroups = itemGroups;
        return;
    }
    // iOS 15 has no groups. Its list goes from right to left.
    NSMutableArray<UIBarButtonItem *> *flat = [NSMutableArray array];
    for (NSArray<UIBarButtonItem *> *items in groups) {
        [flat addObjectsFromArray:items];
    }
    flat = [[[flat reverseObjectEnumerator] allObjects] mutableCopy];
    navigationItem.rightBarButtonItem = nil;
    navigationItem.rightBarButtonItems = flat.count > 0 ? flat : nil;
}

#pragma mark - Bottom Toolbar

UIImage *SPKMediaChromeBottomBarIcon(NSString *resourceName) {
    UIImage *icon = SPKMediaChromeBottomIcon(resourceName);
    return [icon imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

UIBarButtonItem *SPKMediaChromeBottomBarButtonItem(NSString *resourceName, NSString *accessibilityLabel, id target, SEL action) {
    UIBarButtonItem *item = [[UIBarButtonItem alloc] initWithImage:SPKMediaChromeBottomBarIcon(resourceName)
                                                             style:UIBarButtonItemStylePlain
                                                            target:target
                                                            action:action];
    item.tintColor = [SPKUtils SPKColor_InstagramPrimaryText];
    item.accessibilityLabel = accessibilityLabel;
    return item;
}

static UIBarButtonItem *SPKMediaChromeFlexibleSpace(void) {
    return [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil];
}

static UIBarButtonItem *SPKMediaChromeFixedSpace(CGFloat width) {
    UIBarButtonItem *space = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFixedSpace target:nil action:nil];
    space.width = width;
    return space;
}

NSArray<UIBarButtonItem *> *SPKMediaChromeBottomToolbarItems(NSArray<UIBarButtonItem *> *contentItems) {
    if (contentItems.count == 0) {
        return @[];
    }

    NSMutableArray<UIBarButtonItem *> *items = [NSMutableArray array];

    if (@available(iOS 26.0, *)) {
        // Together, in the center.
        [items addObject:SPKMediaChromeFlexibleSpace()];
        [items addObjectsFromArray:contentItems];
        [items addObject:SPKMediaChromeFlexibleSpace()];
        return items;
    }

    // Spread over the bar.
    [items addObject:SPKMediaChromeFlexibleSpace()];
    for (UIBarButtonItem *item in contentItems) {
        [items addObject:item];
        [items addObject:SPKMediaChromeFlexibleSpace()];
    }
    return items;
}

NSArray<UIBarButtonItem *> *SPKMediaChromeBottomToolbarItemsWithTrailingGroup(NSArray<UIBarButtonItem *> *primaryItems, NSArray<UIBarButtonItem *> *trailingItems) {
    return SPKMediaChromeBottomToolbarItemsWithGroups(@[ primaryItems ?: @[], trailingItems ?: @[] ]);
}

NSArray<UIBarButtonItem *> *SPKMediaChromeBottomToolbarItemsWithGroups(NSArray<NSArray<UIBarButtonItem *> *> *groups) {
    NSMutableArray<NSArray<UIBarButtonItem *> *> *nonEmpty = [NSMutableArray array];
    for (NSArray<UIBarButtonItem *> *group in groups) {
        if (group.count > 0)
            [nonEmpty addObject:group];
    }
    if (nonEmpty.count <= 1) {
        return SPKMediaChromeBottomToolbarItems(nonEmpty.firstObject ?: @[]);
    }

    NSMutableArray<UIBarButtonItem *> *items = [NSMutableArray array];

    if (@available(iOS 26.0, *)) {
        // In the center, with a space between them.
        [items addObject:SPKMediaChromeFlexibleSpace()];
        [nonEmpty enumerateObjectsUsingBlock:^(NSArray<UIBarButtonItem *> *group, NSUInteger idx, BOOL *stop) {
            if (idx > 0)
                [items addObject:SPKMediaChromeFixedSpace(8.0)];
            [items addObjectsFromArray:group];
        }];
        [items addObject:SPKMediaChromeFlexibleSpace()];
        return items;
    }

    // One bar with everything.
    NSMutableArray<UIBarButtonItem *> *combined = [NSMutableArray array];
    for (NSArray<UIBarButtonItem *> *group in nonEmpty)
        [combined addObjectsFromArray:group];
    return SPKMediaChromeBottomToolbarItems(combined);
}

#pragma mark - Glass Title

// Without a dark edge, the title could be over a bright image.
static BOOL SPKMediaChromeWantsGlassTitle(void) {
    if (@available(iOS 26.0, *)) {
        if (!NSClassFromString(@"UIGlassEffect"))
            return NO;
        NSString *style = [SPKUtils getStringPref:kSPKPrefInterfaceScrollEdgeStyle];
        if ([style isEqualToString:@"soft"] || [style isEqualToString:@"off"])
            return YES;
        // Soft on iOS 26, hard since iOS 27.
        if ([style isEqualToString:@"default"])
            return ![NSProcessInfo.processInfo isOperatingSystemAtLeastVersion:(NSOperatingSystemVersion){27, 0, 0}];
    }
    return NO;
}

@interface SPKMediaChromeGlassTitleView : UIView
@property (nonatomic, strong, readonly) UILabel *label;
@end

@implementation SPKMediaChromeGlassTitleView {
    UIVisualEffectView *_glassView;
}

static CGFloat const kSPKGlassTitleHorizontalPadding = 14.0;
static CGFloat const kSPKGlassTitleHeight = 36.0;

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        UIVisualEffect *effect = nil;
        Class glassClass = NSClassFromString(@"UIGlassEffect");
        if (glassClass)
            effect = [[glassClass alloc] init];
        // The glass moves under the finger.
        if ([effect respondsToSelector:@selector(setInteractive:)])
            ((void (*)(id, SEL, BOOL))objc_msgSend)(effect, @selector(setInteractive:), YES);
        if (![effect isKindOfClass:[UIVisualEffect class]])
            effect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial];
        _glassView = [[UIVisualEffectView alloc] initWithEffect:effect];
        _glassView.layer.cornerRadius = kSPKGlassTitleHeight / 2.0;
        _glassView.layer.cornerCurve = kCACornerCurveContinuous;
        _glassView.clipsToBounds = YES;
        [self addSubview:_glassView];

        _label = [[UILabel alloc] init];
        _label.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
        _label.adjustsFontForContentSizeCategory = YES;
        _label.textColor = [UIColor labelColor];
        _label.textAlignment = NSTextAlignmentCenter;
        [_glassView.contentView addSubview:_label];
    }
    return self;
}

- (CGSize)intrinsicContentSize {
    CGSize text = [_label intrinsicContentSize];
    return CGSizeMake(ceil(text.width) + 2.0 * kSPKGlassTitleHorizontalPadding,
                      MAX(kSPKGlassTitleHeight, ceil(text.height) + 12.0));
}

- (CGSize)sizeThatFits:(CGSize)size {
    return [self intrinsicContentSize];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _glassView.frame = self.bounds;
    _glassView.layer.cornerRadius = CGRectGetHeight(self.bounds) / 2.0;
    _label.frame = CGRectInset(_glassView.contentView.bounds, kSPKGlassTitleHorizontalPadding, 0.0);
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (previousTraitCollection.preferredContentSizeCategory != self.traitCollection.preferredContentSizeCategory)
        [self invalidateIntrinsicContentSize];
}

@end

void SPKMediaChromeSetGlassTitle(UIViewController *viewController, NSString *_Nullable title) {
    if (!viewController)
        return;
    UINavigationItem *navigationItem = viewController.navigationItem;
    if (title.length == 0 || !SPKMediaChromeWantsGlassTitle()) {
        if ([navigationItem.titleView isKindOfClass:[SPKMediaChromeGlassTitleView class]])
            navigationItem.titleView = nil;
        viewController.title = title;
        return;
    }

    SPKMediaChromeGlassTitleView *titleView = (SPKMediaChromeGlassTitleView *)navigationItem.titleView;
    if (![titleView isKindOfClass:[SPKMediaChromeGlassTitleView class]]) {
        titleView = [[SPKMediaChromeGlassTitleView alloc] initWithFrame:CGRectZero];
        navigationItem.titleView = titleView;
    }
    // VoiceOver and the back menu still use it.
    viewController.title = title;
    if ([titleView.label.text isEqualToString:title])
        return;
    titleView.label.text = title;
    [titleView invalidateIntrinsicContentSize];
    titleView.bounds = (CGRect){CGPointZero, [titleView intrinsicContentSize]};
    [titleView setNeedsLayout];
}

void SPKMediaChromeConfigureBottomToolbar(UIToolbar *toolbar) {
    if (!toolbar) {
        return;
    }
    toolbar.tintColor = [SPKUtils SPKColor_InstagramPrimaryText];
    toolbar.translucent = YES;

    // iOS 26 draws it itself.
    if (@available(iOS 26.0, *)) {
        return;
    }

    // Before iOS 26, the color of the page.
    UIToolbarAppearance *solid = [[UIToolbarAppearance alloc] init];
    [solid configureWithOpaqueBackground];
    solid.backgroundColor = SPKMediaChromeSolidBarColor();
    // A line, once the page has scrolled.
    solid.shadowColor = [SPKUtils SPKColor_InstagramSeparator];

    UIToolbarAppearance *solidScrollEdge = [solid copy];
    solidScrollEdge.shadowColor = UIColor.clearColor;

    toolbar.standardAppearance = solid;
    toolbar.compactAppearance = solid;
    toolbar.scrollEdgeAppearance = solidScrollEdge;
}

void SPKMediaChromeSetBarsMaterialActive(UINavigationController *navigationController, BOOL active) {
    if (!navigationController) {
        return;
    }
    // iOS 26 does it itself.
    if (@available(iOS 26.0, *)) {
        return;
    }

    UIColor *tint = [SPKUtils SPKColor_InstagramPrimaryText];

    UINavigationBarAppearance *navAppearance = [[UINavigationBarAppearance alloc] init];
    if (active) {
        [navAppearance configureWithDefaultBackground];
        navAppearance.shadowColor = [SPKUtils SPKColor_InstagramSeparator];
    } else {
        [navAppearance configureWithTransparentBackground];
    }
    UINavigationBar *navBar = navigationController.navigationBar;
    navBar.standardAppearance = navAppearance;
    navBar.scrollEdgeAppearance = navAppearance;
    navBar.compactAppearance = navAppearance;
    navBar.tintColor = tint;

    UIToolbarAppearance *toolbarAppearance = [[UIToolbarAppearance alloc] init];
    if (active) {
        [toolbarAppearance configureWithDefaultBackground];
        toolbarAppearance.shadowColor = [SPKUtils SPKColor_InstagramSeparator];
    } else {
        [toolbarAppearance configureWithTransparentBackground];
    }
    UIToolbar *toolbar = navigationController.toolbar;
    toolbar.standardAppearance = toolbarAppearance;
    toolbar.scrollEdgeAppearance = toolbarAppearance;
    toolbar.compactAppearance = toolbarAppearance;
    toolbar.tintColor = tint;
}
