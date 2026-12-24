#import "SPKToggleMenu.h"

#import "../Utils.h"
#import "SPKTopicSettingsSupport.h"

@interface SPKToggleMenuItem ()
- (BOOL)isEnabled;
@end

// Same width as the action menu.
static CGFloat const kSPKToggleMenuWidth = 240.0;
// Options of a picture have longer titles than the items of a row.
static CGFloat const kSPKToggleMenuElementWidth = 302.0;
static CGFloat const kSPKToggleMenuItemHeight = 44.0;
static CGFloat const kSPKToggleMenuTitleHeight = 32.0;
static CGFloat const kSPKToggleMenuCornerRadius = 13.0;
static CGFloat const kSPKToggleMenuIconSize = 22.0;
static CGFloat const kSPKToggleMenuHPad = 14.0;
static CGFloat const kSPKToggleMenuMargin = 20.0;
static CGFloat const kSPKToggleMenuContentPadding = 6.0;   // space above and below the items
// Lower than the items: it only closes the menu.
static CGFloat const kSPKToggleMenuFooterHeight = 38.0;
static CGFloat const kSPKToggleMenuFooterGap = 0.0;   // space above Done
static CGFloat const kSPKToggleMenuAnchorGap = 6.0;

#pragma mark - Item

@implementation SPKToggleMenuItem

+ (instancetype)itemWithTitle:(NSString *)title
                     iconName:(NSString *)iconName
                  defaultsKey:(NSString *)defaultsKey {
    SPKToggleMenuItem *item = [self new];
    item->_title = [title copy];
    item->_iconName = [iconName copy];
    item->_defaultsKey = [defaultsKey copy];
    return item;
}

- (BOOL)isEnabled {
    return self.enabledProvider == nil || self.enabledProvider();
}

- (BOOL)isHidden {
    return self.hiddenProvider != nil && self.hiddenProvider();
}

@end

NSArray<SPKToggleMenuItem *> *SPKToggleMenuVisibleItems(NSArray<SPKToggleMenuItem *> *items) {
    NSMutableArray<SPKToggleMenuItem *> *visible = [NSMutableArray arrayWithCapacity:items.count];
    for (SPKToggleMenuItem *item in items) {
        if (![item isHidden])
            [visible addObject:item];
    }
    return [visible copy];
}

#pragma mark - Deferred restart

// YES once an option that needs a restart has changed.
static BOOL gSPKToggleMenuRestartNeeded = NO;

static void SPKToggleMenuNoteRestartNeeded(void) {
    gSPKToggleMenuRestartNeeded = YES;
}

static void SPKToggleMenuAskForRestartIfNeeded(void) {
    if (!gSPKToggleMenuRestartNeeded)
        return;
    gSPKToggleMenuRestartNeeded = NO;
    [SPKUtils showRestartConfirmation];
}

#pragma mark - Control

@interface SPKToggleMenuItemControl : UIControl
/// Closes the menu after a choice.
@property (nonatomic, copy, nullable) void (^dismissHandler)(void);
@property (nonatomic, strong) SPKToggleMenuItem *item;
- (void)refreshAnimated:(BOOL)animated;
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIImageView *checkView;
/// When some items have an icon, the others leave the same space.
@property (nonatomic, assign) BOOL reservesIconColumn;
@end

@implementation SPKToggleMenuItemControl

- (instancetype)initWithItem:(SPKToggleMenuItem *)item {
    if ((self = [super initWithFrame:CGRectZero])) {
        _item = item;

        // A name that matches no icon gives a placeholder, so the icon is only created for a
        // real name.
        UIImage *iconImage = item.icon ?: (item.iconName.length > 0 ? SPKSettingsIcon(item.iconName) : nil);
        iconImage = [iconImage imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        _iconView = [[UIImageView alloc] initWithImage:iconImage];
        _iconView.tintColor = UIColor.labelColor;
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        [self addSubview:_iconView];

        _titleLabel = [UILabel new];
        _titleLabel.text = item.title;
        _titleLabel.font = [UIFont systemFontOfSize:16.0];
        _titleLabel.textColor = UIColor.labelColor;
        [self addSubview:_titleLabel];

        _checkView = [[UIImageView alloc] initWithImage:
            [UIImage systemImageNamed:@"checkmark"
                    withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:14.0
                                                                                      weight:UIImageSymbolWeightSemibold]]];
        _checkView.tintColor = UIColor.labelColor;
        _checkView.contentMode = UIViewContentModeScaleAspectFit;
        [self addSubview:_checkView];

        [self refreshAnimated:NO];
        [self addTarget:self action:@selector(didTap) forControlEvents:UIControlEventTouchUpInside];

        self.isAccessibilityElement = YES;
        self.accessibilityLabel = item.title;
        self.accessibilityTraits = UIAccessibilityTraitButton;
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat h = self.bounds.size.height;
    CGFloat w = self.bounds.size.width;
    // Without an icon, the title starts at the margin.
    BOOL hasIcon = (self.iconView.image != nil);
    BOOL reserves = hasIcon || self.reservesIconColumn;
    self.iconView.hidden = !hasIcon;
    self.iconView.frame = hasIcon
        ? CGRectMake(kSPKToggleMenuHPad, (h - kSPKToggleMenuIconSize) / 2.0,
                     kSPKToggleMenuIconSize, kSPKToggleMenuIconSize)
        : CGRectMake(kSPKToggleMenuHPad, h / 2.0, 0.0, 0.0);
    CGFloat checkW = 18.0;
    self.checkView.frame = CGRectMake(w - kSPKToggleMenuHPad - checkW,
                                      (h - checkW) / 2.0, checkW, checkW);
    CGFloat titleX = reserves
        ? kSPKToggleMenuHPad + kSPKToggleMenuIconSize + 12.0
        : kSPKToggleMenuHPad;
    self.titleLabel.frame = CGRectMake(titleX, 0,
                                       CGRectGetMinX(self.checkView.frame) - 8.0 - titleX, h);
}

- (void)refreshAnimated:(BOOL)animated {
    BOOL enabled = [self.item isEnabled];
    BOOL on;
    if (self.item.selectedProvider)
        on = self.item.selectedProvider();
    else if (self.item.pickValue.length > 0)
        on = [[SPKUtils getStringPref:self.item.defaultsKey] isEqualToString:self.item.pickValue];
    else
        on = enabled ? [SPKUtils getBoolPref:self.item.defaultsKey] : NO;
    self.alpha = enabled ? 1.0 : 0.35;
    self.accessibilityValue = on ? @"On" : @"Off";

    void (^apply)(void) = ^{
        self.checkView.alpha = on ? 1.0 : 0.0;
        self.checkView.transform = on ? CGAffineTransformIdentity
                                      : CGAffineTransformMakeScale(0.6, 0.6);
    };
    if (animated) {
        [UIView animateWithDuration:0.2 animations:apply];
    } else {
        apply();
    }
}

- (void)didTap {
    if (![self.item isEnabled])
        return;

    // A choice is saved, then the menu closes. A switch leaves it open.
    if (self.item.pickValue.length > 0) {
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
        if (self.item.pickHandler)
            self.item.pickHandler();
        if (self.dismissHandler)
            self.dismissHandler();
        return;
    }

    if (self.item.pickHandler) {
        self.item.pickHandler();
    } else {
        BOOL next = ![SPKUtils getBoolPref:self.item.defaultsKey];
        SPKPreferenceSetObject(@(next), self.item.defaultsKey);
        if (self.item.changeHandler)
            self.item.changeHandler(next);
    }
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];

    // One option can lock the others, so they all refresh.
    for (UIView *sibling in self.superview.subviews) {
        if ([sibling isKindOfClass:[SPKToggleMenuItemControl class]])
            [(SPKToggleMenuItemControl *)sibling refreshAnimated:(sibling == self)];
    }

    // The restart is asked once, when the menu closes.
    if (self.item.requiresRestart)
        SPKToggleMenuNoteRestartNeeded();
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    if (![self.item isEnabled])
        return;
    self.backgroundColor = highlighted
        ? [UIColor.labelColor colorWithAlphaComponent:0.08]
        : UIColor.clearColor;
}

@end

#pragma mark - Menu

@interface SPKToggleMenuOverlay : UIControl
@property (nonatomic, strong) UIView *menuContainer;
@property (nonatomic, copy) void (^onDismiss)(void);
@end

@implementation SPKToggleMenuOverlay

- (void)spk_dismissFromDone {
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    [self dismiss];
}

- (void)dismiss {
    [UIView animateWithDuration:0.22
        delay:0
        options:UIViewAnimationOptionCurveEaseOut
        animations:^{
            self.menuContainer.alpha = 0.0;
            self.menuContainer.transform = CGAffineTransformMakeScale(0.90, 0.90);
            self.backgroundColor = UIColor.clearColor;
        }
        completion:^(__unused BOOL finished) {
            [self removeFromSuperview];
            if (self.onDismiss)
                self.onDismiss();
            SPKToggleMenuAskForRestartIfNeeded();
        }];
}

@end

@implementation SPKToggleMenu

+ (void)presentWithChoices:(NSArray<SPKToggleMenuItem *> *)items
                  fromView:(UIView *)anchorView
          inViewController:(UIViewController *)viewController
                 onDismiss:(void (^)(void))onDismiss {
    [self spk_presentItems:items title:nil fromView:anchorView inViewController:viewController
                 showsDone:NO isElement:NO onDismiss:onDismiss];
}

+ (void)presentWithItems:(NSArray<SPKToggleMenuItem *> *)items
                fromView:(UIView *)anchorView
        inViewController:(UIViewController *)viewController
               onDismiss:(void (^)(void))onDismiss {
    [self spk_presentItems:items title:nil fromView:anchorView inViewController:viewController
                 showsDone:YES isElement:NO onDismiss:onDismiss];
}

+ (void)presentWithItems:(NSArray<SPKToggleMenuItem *> *)items
                   title:(NSString *)title
             fromElement:(UIView *)element
        inViewController:(UIViewController *)viewController {
    [self spk_presentItems:items title:title fromView:element inViewController:viewController
                 showsDone:items.firstObject.pickValue.length == 0 isElement:YES onDismiss:nil];
}

+ (void)spk_presentItems:(NSArray<SPKToggleMenuItem *> *)items
                   title:(NSString *)title
                fromView:(UIView *)anchorView
        inViewController:(UIViewController *)viewController
               showsDone:(BOOL)showsDone
               isElement:(BOOL)isElement
               onDismiss:(void (^)(void))onDismiss {
    UIWindow *window = viewController.view.window ?: anchorView.window;
    items = SPKToggleMenuVisibleItems(items);
    if (window == nil || items.count == 0)
        return;

    CGFloat width = isElement ? kSPKToggleMenuElementWidth : kSPKToggleMenuWidth;
    CGFloat hairline = 1.0 / MAX(UIScreen.mainScreen.scale, 1.0);
    CGFloat titleHeight = title.length > 0 ? kSPKToggleMenuTitleHeight + hairline : 0.0;
    CGFloat menuHeight = 2.0 * kSPKToggleMenuContentPadding + titleHeight
        + items.count * kSPKToggleMenuItemHeight + (items.count - 1) * hairline
        + (showsDone ? kSPKToggleMenuFooterGap + kSPKToggleMenuFooterHeight : 0.0);

    SPKToggleMenuOverlay *overlay = [[SPKToggleMenuOverlay alloc] initWithFrame:window.bounds];
    overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    overlay.backgroundColor = UIColor.clearColor;
    overlay.onDismiss = onDismiss;
    [overlay addTarget:overlay action:@selector(dismiss) forControlEvents:UIControlEventTouchUpInside];

    // The rounded background and its shadow. Positions are set by hand.
    UIView *container = [UIView new];
    container.layer.cornerRadius = kSPKToggleMenuCornerRadius;
    container.layer.cornerCurve = kCACornerCurveContinuous;
    container.layer.shadowColor = UIColor.blackColor.CGColor;
    container.layer.shadowOpacity = 0.22;
    container.layer.shadowRadius = 24.0;
    container.layer.shadowOffset = CGSizeMake(0, 10);
    overlay.menuContainer = container;

    // Glass since iOS 26, a blurred background before.
    UIVisualEffect *menuEffect;
    Class glassEffectClass = NSClassFromString(@"UIGlassEffect");
    if (glassEffectClass) {
        menuEffect = [[glassEffectClass alloc] init];
    } else {
        menuEffect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
    }
    // The glass reacts to the finger, where iOS supports it.
    if ([menuEffect respondsToSelector:NSSelectorFromString(@"setInteractive:")])
        [menuEffect setValue:@YES forKey:@"interactive"];
    UIVisualEffectView *blurView = [[UIVisualEffectView alloc] initWithEffect:menuEffect];
    blurView.frame = CGRectMake(0, 0, width, menuHeight);
    blurView.layer.cornerRadius = kSPKToggleMenuCornerRadius;
    blurView.layer.cornerCurve = kCACornerCurveContinuous;
    blurView.clipsToBounds = YES;
    [container addSubview:blurView];

    // One item with an icon makes them all leave space for it.
    BOOL menuHasAnyIcon = NO;
    for (SPKToggleMenuItem *candidate in items) {
        if (candidate.icon || candidate.iconName.length > 0) {
            menuHasAnyIcon = YES;
            break;
        }
    }

    CGFloat y = kSPKToggleMenuContentPadding;
    if (title.length > 0) {
        UILabel *titleLabel = [[UILabel alloc] initWithFrame:CGRectMake(kSPKToggleMenuHPad, y, width - 2.0 * kSPKToggleMenuHPad, kSPKToggleMenuTitleHeight)];
        titleLabel.text = title;
        titleLabel.font = [UIFont systemFontOfSize:13.0];
        titleLabel.textColor = UIColor.secondaryLabelColor;
        [blurView.contentView addSubview:titleLabel];
        y += kSPKToggleMenuTitleHeight;
        UIView *separator = [[UIView alloc] initWithFrame:CGRectMake(0, y, width, hairline)];
        separator.backgroundColor = UIColor.separatorColor;
        [blurView.contentView addSubview:separator];
        y += hairline;
    }
    for (NSUInteger i = 0; i < items.count; i++) {
        if (i > 0) {
            UIView *separator = [UIView new];
            separator.backgroundColor = UIColor.separatorColor;
            separator.frame = CGRectMake(0, y, width, hairline);
            [blurView.contentView addSubview:separator];
            y += hairline;
        }
        SPKToggleMenuItemControl *control = [[SPKToggleMenuItemControl alloc] initWithItem:items[i]];
        control.reservesIconColumn = menuHasAnyIcon;
        if (!showsDone) {
            __weak SPKToggleMenuOverlay *weakOverlay = overlay;
            control.dismissHandler = ^{
                [weakOverlay spk_dismissFromDone];
            };
        }
        control.frame = CGRectMake(0, y, width, kSPKToggleMenuItemHeight);
        [blurView.contentView addSubview:control];
        y += kSPKToggleMenuItemHeight;
    }

    if (showsDone) {
        // "Done", under a thin line.
        UIView *gapBand = [[UIView alloc] initWithFrame:CGRectMake(0, y, width, kSPKToggleMenuFooterGap)];
        gapBand.backgroundColor = UIColor.clearColor;
        UIView *gapTop = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, hairline)];
        gapTop.backgroundColor = UIColor.separatorColor;
        [gapBand addSubview:gapTop];
        [blurView.contentView addSubview:gapBand];
        y += kSPKToggleMenuFooterGap;

        UIControl *doneControl = [[UIControl alloc] initWithFrame:CGRectMake(0, y, width, kSPKToggleMenuFooterHeight)];
        UILabel *doneLabel = [[UILabel alloc] initWithFrame:doneControl.bounds];
        doneLabel.text = @"Done";
        doneLabel.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightSemibold];
        doneLabel.textColor = UIColor.labelColor;
        doneLabel.textAlignment = NSTextAlignmentCenter;
        doneLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [doneControl addSubview:doneLabel];
        [doneControl addTarget:overlay action:@selector(spk_dismissFromDone) forControlEvents:UIControlEventTouchUpInside];
        [blurView.contentView addSubview:doneControl];
        y += kSPKToggleMenuFooterHeight;
    }

    // Below the row when it fits, above otherwise, and always inside the screen.
    CGRect anchorFrame = [anchorView convertRect:anchorView.bounds toView:overlay];
    UIEdgeInsets safe = window.safeAreaInsets;
    CGFloat minX = safe.left + kSPKToggleMenuMargin;
    CGFloat maxX = window.bounds.size.width - safe.right - kSPKToggleMenuMargin - width;
    CGFloat minY = safe.top + kSPKToggleMenuMargin;
    CGFloat maxY = window.bounds.size.height - safe.bottom - kSPKToggleMenuMargin - menuHeight;

    CGFloat x = isElement ? CGRectGetMidX(anchorFrame) - width / 2.0
                          : CGRectGetMaxX(anchorFrame) - width - kSPKToggleMenuMargin;
    x = MAX(minX, MIN(x, maxX));

    CGFloat belowY = CGRectGetMaxY(anchorFrame) + kSPKToggleMenuAnchorGap;
    BOOL fitsBelow = belowY <= maxY;
    CGFloat menuY = fitsBelow ? belowY
                              : CGRectGetMinY(anchorFrame) - kSPKToggleMenuAnchorGap - menuHeight;
    menuY = MAX(minY, MIN(menuY, maxY));

    // Set before the position, since it moves the view.
    CGFloat originX = isElement ? MAX(0.0, MIN((CGRectGetMidX(anchorFrame) - x) / width, 1.0)) : 1.0;
    container.layer.anchorPoint = CGPointMake(originX, fitsBelow ? 0.0 : 1.0);
    container.frame = CGRectMake(x, menuY, width, menuHeight);
    [overlay addSubview:container];
    [window addSubview:overlay];

    // Grows out of the row.
    container.alpha = 0.0;
    container.transform = CGAffineTransformMakeScale(0.82, 0.82);
    UISpringTimingParameters *openTiming =
        [[UISpringTimingParameters alloc] initWithMass:1.0
                                             stiffness:200.0
                                               damping:17.5
                                       initialVelocity:CGVectorMake(0.0, 6.0)];
    UIViewPropertyAnimator *openAnimator =
        [[UIViewPropertyAnimator alloc] initWithDuration:0.0 timingParameters:openTiming];
    [openAnimator addAnimations:^{
        overlay.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:0.08];
        container.alpha = 1.0;
        container.transform = CGAffineTransformIdentity;
    }];
    [openAnimator startAnimation];
}

@end

#pragma mark - Gate row

SPKSetting *SPKToggleMenuRowSetting(NSString *title,
                                    NSString *iconName,
                                    NSArray<SPKToggleMenuItem *> *items) {
    SPKSetting *row = [SPKSetting buttonCellWithTitle:title
                                             subtitle:nil
                                                 icon:SPKSettingsIcon(iconName)
                                               action:^{
                                                   // The settings page opens the menu itself.
                                               }];
    row.userInfo = @{@"spk_toggleMenuItems" : [items copy]};

    // "Off" or "2 on".
    row.accessoryTextProvider = ^NSString * {
        NSUInteger on = 0;
        for (SPKToggleMenuItem *item in SPKToggleMenuVisibleItems(items)) {
            if ([SPKUtils getBoolPref:item.defaultsKey])
                on++;
        }
        return on == 0 ? @"Off" : [NSString stringWithFormat:@"%lu on", (unsigned long)on];
    };

    // Each option as a switch, for the search only.
    __weak SPKSetting *weakRow = row;
    row.searchSectionsProvider = ^NSArray * {
        NSArray<SPKToggleMenuItem *> *visible = SPKToggleMenuVisibleItems(items);
        NSMutableArray<SPKSetting *> *rows = [NSMutableArray arrayWithCapacity:visible.count];
        for (SPKToggleMenuItem *item in visible) {
            SPKSetting *searchRow = item.requiresRestart
                ? [SPKSetting switchCellWithTitle:item.title
                                             icon:SPKSettingsIcon(item.iconName)
                                      defaultsKey:item.defaultsKey
                                  requiresRestart:YES]
                : [SPKSetting switchCellWithTitle:item.title
                                             icon:SPKSettingsIcon(item.iconName)
                                      defaultsKey:item.defaultsKey];
            searchRow.enabledProvider = item.enabledProvider;
            searchRow.searchKeywords = weakRow.searchKeywords;
            [rows addObject:searchRow];
        }
        return @[ SPKTopicSection(title, [rows copy], nil) ];
    };

    return row;
}
