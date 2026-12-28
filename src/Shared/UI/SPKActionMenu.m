#import "SPKActionMenu.h"

#import <objc/runtime.h>

#import "SPKChrome.h"

// The same width for every menu.
static CGFloat const kSPKActionMenuMinWidth = 240.0;
// The longest title fits; a longer one is cut.
static CGFloat const kSPKActionMenuMaxWidth = 240.0;
static CGFloat const kSPKActionMenuRowHeight = 44.0;
static CGFloat const kSPKActionMenuCornerRadius = 13.0;
static CGFloat const kSPKActionMenuIconSize = 22.0;
static CGFloat const kSPKActionMenuHPad = 14.0;
static CGFloat const kSPKActionMenuIconGap = 12.0;
static CGFloat const kSPKActionMenuScreenMargin = 20.0;
static CGFloat const kSPKActionMenuContentPadding = 6.0;
static CGFloat const kSPKActionMenuAnchorGap = 6.0;
static CGFloat const kSPKActionMenuTitleSize = 16.0;
static CGFloat const kSPKActionMenuChevronWidth = 18.0;
static NSTimeInterval const kSPKActionMenuHoldDuration = 0.35;
static CGFloat const kSPKActionMenuCircleSide = 44.0;
static CGFloat const kSPKActionMenuCircleTop = 6.0;
static CGFloat const kSPKActionMenuCircleGap = 5.0;
static CGFloat const kSPKActionMenuCircleTitleHeight = 15.0;
static CGFloat const kSPKActionMenuCircleBottom = 10.0;
static CGFloat const kSPKActionMenuCirclesHeight = kSPKActionMenuCircleTop + kSPKActionMenuCircleSide + kSPKActionMenuCircleGap + kSPKActionMenuCircleTitleHeight + kSPKActionMenuCircleBottom;

#pragma mark - Node

@interface SPKActionMenuNode ()
@property (nonatomic, copy, readwrite) NSString *title;
@property (nonatomic, strong, readwrite, nullable) UIImage *image;
@property (nonatomic, copy, readwrite, nullable) dispatch_block_t handler;
@property (nonatomic, copy, readwrite, nullable) NSArray<SPKActionMenuNode *> *children;
@property (nonatomic, readwrite) BOOL drawsCircles;
@end

@implementation SPKActionMenuNode

+ (instancetype)leafWithTitle:(NSString *)title
                        image:(UIImage *)image
                      handler:(dispatch_block_t)handler {
    SPKActionMenuNode *node = [self new];
    node.title = title ?: @"";
    node.image = image;
    node.handler = handler;
    return node;
}

+ (instancetype)branchWithTitle:(NSString *)title
                          image:(UIImage *)image
                       children:(NSArray<SPKActionMenuNode *> *)children {
    SPKActionMenuNode *node = [self new];
    node.title = title ?: @"";
    node.image = image;
    node.children = [children copy];
    return node;
}

+ (instancetype)circlesOfNodes:(NSArray<SPKActionMenuNode *> *)nodes {
    SPKActionMenuNode *node = [self branchWithTitle:@"" image:nil children:nodes];
    node.drawsCircles = YES;
    return node;
}

@end

#pragma mark - Row

typedef NS_ENUM(NSInteger, SPKActionMenuRowKind) {
    SPKActionMenuRowKindLeaf = 0,
    SPKActionMenuRowKindBranch,
    SPKActionMenuRowKindHeader   // goes back
};

@interface SPKActionMenuRow : UIControl
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIImageView *chevronView;
@property (nonatomic, assign) SPKActionMenuRowKind kind;
/// What a tap does.
@property (nonatomic, copy, nullable) dispatch_block_t tapHandler;
@end

@implementation SPKActionMenuRow

- (instancetype)initWithNode:(SPKActionMenuNode *)node kind:(SPKActionMenuRowKind)kind {
    if ((self = [super initWithFrame:CGRectZero])) {
        _kind = kind;

        _iconView = [[UIImageView alloc] initWithImage:node.image];
        _iconView.tintColor = UIColor.labelColor;
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        [self addSubview:_iconView];

        _titleLabel = [UILabel new];
        _titleLabel.text = node.title;
        _titleLabel.textColor = UIColor.labelColor;
        // In bold, since it names the level.
        _titleLabel.font = (kind == SPKActionMenuRowKindHeader)
            ? [UIFont systemFontOfSize:kSPKActionMenuTitleSize weight:UIFontWeightSemibold]
            : [UIFont systemFontOfSize:kSPKActionMenuTitleSize];
        [self addSubview:_titleLabel];

        if (kind != SPKActionMenuRowKindLeaf || node.checked) {
            NSString *symbol = node.checked ? @"checkmark" : (kind == SPKActionMenuRowKindHeader) ? @"chevron.down" : @"chevron.right";
            UIImageSymbolConfiguration *config =
                [UIImageSymbolConfiguration configurationWithPointSize:13.0 weight:UIImageSymbolWeightSemibold];
            _chevronView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol
                                                                      withConfiguration:config]];
            _chevronView.tintColor = UIColor.labelColor;
            _chevronView.contentMode = UIViewContentModeScaleAspectFit;
            [self addSubview:_chevronView];
        }

        [self addTarget:self action:@selector(didTap) forControlEvents:UIControlEventTouchUpInside];

        // Without an action, it is only a text.
        if (kind == SPKActionMenuRowKindLeaf && node.handler == nil) {
            self.userInteractionEnabled = NO;
            self.alpha = 0.45;
        }

        self.isAccessibilityElement = YES;
        self.accessibilityLabel = node.title;
        self.accessibilityTraits = UIAccessibilityTraitButton | (node.checked ? UIAccessibilityTraitSelected : 0);
    }
    return self;
}

- (void)didTap {
    if (self.tapHandler)
        self.tapHandler();
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat h = self.bounds.size.height;
    CGFloat w = self.bounds.size.width;

    // Without an icon, the text starts at the edge.
    BOOL hasIcon = (self.iconView.image != nil);
    self.iconView.hidden = !hasIcon;
    self.iconView.frame = hasIcon
        ? CGRectMake(kSPKActionMenuHPad, (h - kSPKActionMenuIconSize) / 2.0,
                     kSPKActionMenuIconSize, kSPKActionMenuIconSize)
        : CGRectZero;

    CGFloat titleX = hasIcon ? kSPKActionMenuHPad + kSPKActionMenuIconSize + kSPKActionMenuIconGap
                             : kSPKActionMenuHPad;
    CGFloat titleRight = kSPKActionMenuHPad;
    if (self.chevronView) {
        self.chevronView.frame = CGRectMake(w - kSPKActionMenuHPad - kSPKActionMenuChevronWidth,
                                            (h - kSPKActionMenuChevronWidth) / 2.0,
                                            kSPKActionMenuChevronWidth, kSPKActionMenuChevronWidth);
        titleRight = kSPKActionMenuHPad + kSPKActionMenuChevronWidth + 8.0;
    }
    self.titleLabel.frame = CGRectMake(titleX, 0, MAX(0.0, w - titleX - titleRight), h);
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.backgroundColor = highlighted ? [UIColor.labelColor colorWithAlphaComponent:0.08]
                                       : UIColor.clearColor;
}

@end

@interface SPKActionMenuCircle : UIControl
- (instancetype)initWithNode:(SPKActionMenuNode *)node;
@end

@implementation SPKActionMenuCircle {
    UIView *_ground;
    UIImageView *_icon;
    UILabel *_title;
}

- (instancetype)initWithNode:(SPKActionMenuNode *)node {
    if ((self = [super initWithFrame:CGRectZero])) {
        _ground = [UIView new];
        _ground.userInteractionEnabled = NO;
        _ground.layer.cornerRadius = kSPKActionMenuCircleSide / 2.0;
        [self addSubview:_ground];
        _icon = [[UIImageView alloc] initWithImage:node.image];
        _icon.tintColor = UIColor.labelColor;
        _icon.contentMode = UIViewContentModeScaleAspectFit;
        [self addSubview:_icon];
        _title = [UILabel new];
        _title.text = node.title;
        _title.font = [UIFont systemFontOfSize:12.0];
        _title.textColor = UIColor.labelColor;
        _title.textAlignment = NSTextAlignmentCenter;
        [self addSubview:_title];
        self.highlighted = NO;
        self.isAccessibilityElement = YES;
        self.accessibilityLabel = node.title;
        self.accessibilityTraits = UIAccessibilityTraitButton;
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.bounds);
    _ground.frame = CGRectMake((width - kSPKActionMenuCircleSide) / 2.0, kSPKActionMenuCircleTop, kSPKActionMenuCircleSide, kSPKActionMenuCircleSide);
    _icon.bounds = CGRectMake(0.0, 0.0, kSPKActionMenuIconSize, kSPKActionMenuIconSize);
    _icon.center = _ground.center;
    _title.frame = CGRectMake(0.0, CGRectGetMaxY(_ground.frame) + kSPKActionMenuCircleGap, width, kSPKActionMenuCircleTitleHeight);
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    _ground.backgroundColor = [UIColor.labelColor colorWithAlphaComponent:highlighted ? 0.18 : 0.08];
}

@end

#pragma mark - Overlay

@interface SPKActionMenuOverlay : UIControl
@property (nonatomic, strong, nullable) UIView *menuContainer;
@property (nonatomic, copy, nullable) dispatch_block_t pendingAction;
/// To go back up.
@property (nonatomic, copy, nullable) NSArray<SPKActionMenuNode *> *rootNodes;
- (void)dismiss;
@end

@implementation SPKActionMenuOverlay

- (void)dismiss {
    UIView *container = self.menuContainer;
    void (^finished)(BOOL) = ^(BOOL done) {
        [self removeFromSuperview];
        // Once the menu is gone, so another window can open.
        if (self.pendingAction)
            self.pendingAction();
    };
    [UIView animateWithDuration:0.22
                          delay:0
                        options:UIViewAnimationOptionCurveEaseOut
                     animations:^{
                         self.backgroundColor = UIColor.clearColor;
                         container.alpha = 0.0;
                         container.transform = CGAffineTransformMakeScale(0.90, 0.90);
                     }
                     completion:finished];
}

@end

#pragma mark - Trigger

@interface SPKActionMenuTrigger : NSObject
- (void)openNodes:(nullable NSArray<SPKActionMenuNode *> * (^)(void))nodes fromButton:(UIButton *)button onTap:(BOOL)onTap;
@end

@implementation SPKActionMenuTrigger {
    NSArray<SPKActionMenuNode *> * (^_nodes)(void);
    UILongPressGestureRecognizer *_hold;
}

- (void)openNodes:(NSArray<SPKActionMenuNode *> * (^)(void))nodes fromButton:(UIButton *)button onTap:(BOOL)onTap {
    _nodes = [nodes copy];
    if (!_hold) {
        _hold = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(buttonHeld:)];
        _hold.minimumPressDuration = kSPKActionMenuHoldDuration;
        [button addGestureRecognizer:_hold];
    }
    _hold.enabled = nodes != nil;
    [button removeTarget:self action:@selector(openFromButton:) forControlEvents:UIControlEventTouchUpInside];
    if (nodes && onTap)
        [button addTarget:self action:@selector(openFromButton:) forControlEvents:UIControlEventTouchUpInside];
}

- (void)buttonHeld:(UILongPressGestureRecognizer *)hold {
    if (hold.state == UIGestureRecognizerStateBegan)
        [self openFromButton:(UIButton *)hold.view];
}

- (void)openFromButton:(UIButton *)button {
    // The vibration the button has with the menu of iOS.
    if ([button isKindOfClass:[SPKChromeButton class]] && ((SPKChromeButton *)button).menuWillDisplayHandler)
        ((SPKChromeButton *)button).menuWillDisplayHandler();
    [SPKActionMenu presentNodes:_nodes() fromView:button];
}

@end

#pragma mark - Presenter

@implementation SPKActionMenu

static __weak SPKActionMenuOverlay *openOverlay;

+ (BOOL)isOpen {
    return openOverlay.window != nil;
}

+ (CGFloat)widthForNodes:(NSArray<SPKActionMenuNode *> *)nodes available:(CGFloat)available {
    UIFont *font = [UIFont systemFontOfSize:kSPKActionMenuTitleSize];
    UIFont *bold = [UIFont systemFontOfSize:kSPKActionMenuTitleSize weight:UIFontWeightSemibold];
    CGFloat widest = 0.0;
    for (SPKActionMenuNode *node in nodes) {
        if (node.drawsCircles)
            continue;
        CGFloat text = [node.title sizeWithAttributes:@{NSFontAttributeName : font}].width;
        CGFloat boldText = [node.title sizeWithAttributes:@{NSFontAttributeName : bold}].width;
        CGFloat row = kSPKActionMenuHPad + kSPKActionMenuIconSize + kSPKActionMenuIconGap
            + MAX(text, boldText) + 8.0 + kSPKActionMenuChevronWidth + kSPKActionMenuHPad;
        widest = MAX(widest, row);
        if (node.children.count > 0)
            widest = MAX(widest, [self widthForNodes:node.children available:available]);
    }
    CGFloat capped = MIN(ceil(widest), kSPKActionMenuMaxWidth);
    return MIN(MAX(capped, kSPKActionMenuMinWidth), available);
}

+ (void)setNodes:(NSArray<SPKActionMenuNode *> * (^)(void))nodes ofButton:(UIButton *)button opensOnTap:(BOOL)opensOnTap {
    static char triggerKey;
    SPKActionMenuTrigger *trigger = objc_getAssociatedObject(button, &triggerKey);
    if (!trigger && nodes) {
        trigger = [SPKActionMenuTrigger new];
        objc_setAssociatedObject(button, &triggerKey, trigger, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [trigger openNodes:nodes fromButton:button onTap:opensOnTap];
}

+ (void)presentNodes:(NSArray<SPKActionMenuNode *> *)nodes fromView:(UIView *)anchorView {
    UIWindow *window = anchorView.window;
    if (window == nil || nodes.count == 0)
        return;

    UIEdgeInsets safe = window.safeAreaInsets;
    CGFloat available = window.bounds.size.width - safe.left - safe.right - 2.0 * kSPKActionMenuScreenMargin;
    CGFloat width = [self widthForNodes:nodes available:available];

    SPKActionMenuOverlay *overlay = [[SPKActionMenuOverlay alloc] initWithFrame:window.bounds];
    overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    overlay.backgroundColor = UIColor.clearColor;
    overlay.rootNodes = nodes;
    [overlay addTarget:overlay action:@selector(dismiss) forControlEvents:UIControlEventTouchUpInside];

    UIView *container = [UIView new];
    container.layer.cornerRadius = kSPKActionMenuCornerRadius;
    container.layer.cornerCurve = kCACornerCurveContinuous;
    container.layer.shadowColor = UIColor.blackColor.CGColor;
    container.layer.shadowOpacity = 0.22;
    container.layer.shadowRadius = 24.0;
    container.layer.shadowOffset = CGSizeMake(0, 10);
    overlay.menuContainer = container;

    // Glass since iOS 26, a blur before.
    Class glassEffectClass = NSClassFromString(@"UIGlassEffect");
    UIVisualEffect *effect = glassEffectClass
        ? [[glassEffectClass alloc] init]
        : [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
    // The glass moves under the finger, where iOS allows it.
    if ([effect respondsToSelector:NSSelectorFromString(@"setInteractive:")])
        [effect setValue:@YES forKey:@"interactive"];
    UIVisualEffectView *blurView = [[UIVisualEffectView alloc] initWithEffect:effect];
    blurView.layer.cornerRadius = kSPKActionMenuCornerRadius;
    blurView.layer.cornerCurve = kCACornerCurveContinuous;
    blurView.clipsToBounds = YES;
    [container addSubview:blurView];

    [overlay addSubview:container];
    [window addSubview:overlay];
    openOverlay = overlay;

    [self fillMenu:blurView
          overlay:overlay
        container:container
            width:width
           anchor:anchorView
           window:window
            nodes:nodes
           header:nil
         animated:NO];

    container.alpha = 0.0;
    container.transform = CGAffineTransformMakeScale(0.82, 0.82);
    // A small bounce.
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

// Draws one level. `header` is the row that goes back, nil at the first level.
+ (void)fillMenu:(UIVisualEffectView *)blurView
         overlay:(SPKActionMenuOverlay *)overlay
       container:(UIView *)container
           width:(CGFloat)width
          anchor:(UIView *)anchorView
          window:(UIWindow *)window
           nodes:(NSArray<SPKActionMenuNode *> *)nodes
          header:(SPKActionMenuNode *)header
        animated:(BOOL)animated {
    // The old rows fade over the new ones.
    UIView *outgoing = nil;
    if (animated && blurView.contentView.subviews.count > 0) {
        outgoing = [blurView.contentView snapshotViewAfterScreenUpdates:NO];
        outgoing.frame = blurView.contentView.bounds;
        outgoing.autoresizingMask = UIViewAutoresizingNone;
    }
    for (UIView *old in [blurView.contentView.subviews copy])
        [old removeFromSuperview];

    CGFloat hairline = 1.0 / MAX(UIScreen.mainScreen.scale, 1.0);
    NSUInteger rowCount = nodes.count + (header ? 1 : 0);
    BOOL startsWithCircles = nodes.firstObject.drawsCircles;
    CGFloat height = 2.0 * kSPKActionMenuContentPadding
        + rowCount * kSPKActionMenuRowHeight
        + (startsWithCircles ? kSPKActionMenuCirclesHeight - kSPKActionMenuRowHeight : 0.0)
        + (rowCount > 0 ? (rowCount - 1) * hairline : 0.0);

    CGFloat y = kSPKActionMenuContentPadding;
    __weak SPKActionMenuOverlay *weakOverlay = overlay;

    // Given each time, or every line would be at the same place.
    void (^addSeparator)(CGFloat) = ^(CGFloat lineY) {
        UIView *separator = [UIView new];
        separator.backgroundColor = UIColor.separatorColor;
        separator.frame = CGRectMake(0, lineY, width, hairline);
        [blurView.contentView addSubview:separator];
    };

    if (header) {
        SPKActionMenuRow *headerRow = [[SPKActionMenuRow alloc] initWithNode:header
                                                                       kind:SPKActionMenuRowKindHeader];
        headerRow.frame = CGRectMake(0, y, width, kSPKActionMenuRowHeight);
        [blurView.contentView addSubview:headerRow];
        y += kSPKActionMenuRowHeight;
        headerRow.tapHandler = ^{
            SPKActionMenuOverlay *strongOverlay = weakOverlay;
            if (!strongOverlay)
                return;
            [self fillMenu:blurView overlay:strongOverlay container:container width:width
                    anchor:anchorView window:window nodes:strongOverlay.rootNodes
                    header:nil animated:YES];
        };
        addSeparator(y);
        y += hairline;
    }

    for (NSUInteger i = 0; i < nodes.count; i++) {
        if (i > 0) {
            addSeparator(y);
            y += hairline;
        }
        SPKActionMenuNode *node = nodes[i];
        dispatch_block_t (^run)(SPKActionMenuNode *) = ^dispatch_block_t(SPKActionMenuNode *picked) {
            return ^{
                SPKActionMenuOverlay *strongOverlay = weakOverlay;
                if (!strongOverlay)
                    return;
                strongOverlay.pendingAction = picked.handler;
                [strongOverlay dismiss];
            };
        };
        if (node.drawsCircles) {
            CGFloat side = kSPKActionMenuContentPadding, place = (width - 2.0 * side) / node.children.count;
            [node.children enumerateObjectsUsingBlock:^(SPKActionMenuNode *child, NSUInteger index, __unused BOOL *stop) {
                SPKActionMenuCircle *circle = [[SPKActionMenuCircle alloc] initWithNode:child];
                circle.frame = CGRectMake(side + index * place, y, place, kSPKActionMenuCirclesHeight);
                [circle addAction:[UIAction actionWithHandler:^(__unused UIAction *action) {
                    run(child)();
                }] forControlEvents:UIControlEventTouchUpInside];
                [blurView.contentView addSubview:circle];
            }];
            y += kSPKActionMenuCirclesHeight;
            continue;
        }
        BOOL isBranch = (node.children.count > 0);
        SPKActionMenuRow *row = [[SPKActionMenuRow alloc]
            initWithNode:node
                    kind:isBranch ? SPKActionMenuRowKindBranch : SPKActionMenuRowKindLeaf];
        row.frame = CGRectMake(0, y, width, kSPKActionMenuRowHeight);
        [blurView.contentView addSubview:row];
        y += kSPKActionMenuRowHeight;

        if (isBranch) {
            row.tapHandler = ^{
                SPKActionMenuOverlay *strongOverlay = weakOverlay;
                if (!strongOverlay)
                    return;
                [self fillMenu:blurView overlay:strongOverlay container:container width:width
                        anchor:anchorView window:window nodes:node.children
                        header:node animated:YES];
            };
        } else {
            row.tapHandler = run(node);
        }
    }

    if (outgoing) {
        [blurView.contentView addSubview:outgoing];
        for (UIView *row in blurView.contentView.subviews) {
            if (row != outgoing)
                row.alpha = 0.0;
        }
    }

    // Under the button if it fits, else above, always on the screen.
    CGRect anchorFrame = [anchorView convertRect:anchorView.bounds toView:overlay];
    UIEdgeInsets safe = window.safeAreaInsets;
    CGFloat minX = safe.left + kSPKActionMenuScreenMargin;
    CGFloat maxX = window.bounds.size.width - safe.right - kSPKActionMenuScreenMargin - width;
    CGFloat minY = safe.top + kSPKActionMenuScreenMargin;
    CGFloat maxY = window.bounds.size.height - safe.bottom - kSPKActionMenuScreenMargin - height;

    CGFloat x = CGRectGetMaxX(anchorFrame) - width;
    x = MAX(minX, MIN(x, MAX(minX, maxX)));

    CGFloat belowY = CGRectGetMaxY(anchorFrame) + kSPKActionMenuAnchorGap;
    CGFloat menuY = (belowY <= maxY) ? belowY
                                     : CGRectGetMinY(anchorFrame) - kSPKActionMenuAnchorGap - height;
    menuY = MAX(minY, MIN(menuY, MAX(minY, maxY)));

    CGRect target = CGRectMake(x, menuY, width, height);
    CGRect glassTarget = CGRectMake(0, 0, width, height);
    if (animated) {
        // Fast, with a small bounce.
        UISpringTimingParameters *timing =
            [[UISpringTimingParameters alloc] initWithMass:1.0
                                                 stiffness:210.0
                                                   damping:19.0
                                           initialVelocity:CGVectorMake(0.0, 0.0)];
        UIViewPropertyAnimator *animator =
            [[UIViewPropertyAnimator alloc] initWithDuration:0.0 timingParameters:timing];
        [animator addAnimations:^{
            container.frame = target;
            // The glass grows with the menu.
            blurView.frame = glassTarget;
            outgoing.alpha = 0.0;
        }];
        [animator addCompletion:^(__unused UIViewAnimatingPosition position) {
            [outgoing removeFromSuperview];
        }];
        [animator startAnimation];

        // One row after the other.
        NSInteger step = 0;
        for (UIView *row in blurView.contentView.subviews) {
            if (row == outgoing)
                continue;
            [UIView animateWithDuration:0.26
                                  delay:MIN(0.10, step * 0.022)
                                options:UIViewAnimationOptionCurveEaseOut
                             animations:^{ row.alpha = 1.0; }
                             completion:nil];
            step++;
        }
    } else {
        // Set before the size, or the menu would jump.
        container.layer.anchorPoint = CGPointMake(1.0, (belowY <= maxY) ? 0.0 : 1.0);
        container.frame = target;
        blurView.frame = glassTarget;
    }
}

@end
