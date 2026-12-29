#import "SPKActionButtonMenuPicture.h"

#import "../Shared/ActionButton/SPKActionButtonConfiguration.h"
#import "../Shared/ActionButton/SPKActionDescriptor.h"
#import "../Utils.h"
#import "SPKSettingsPicture.h"

static CGFloat const kSPKMenuPictureTop = 6.0;
static CGFloat const kSPKMenuPictureSide = 16.0;
static CGFloat const kSPKMenuPictureRadius = 24.0;
static CGFloat const kSPKMenuPictureBarHeight = 54.0;
static CGFloat const kSPKMenuPictureIconSide = 25.0;
static CGFloat const kSPKMenuPictureCaptionHeight = 42.0;
// The menu itself, with the measures of the real one.
static CGFloat const kSPKMenuPictureMenuWidth = 262.0;
static CGFloat const kSPKMenuPictureMenuMargin = 14.0;
static CGFloat const kSPKMenuPictureMenuGap = 8.0;
static CGFloat const kSPKMenuPictureMenuPadding = 6.0;
static CGFloat const kSPKMenuPictureMenuRadius = 13.0;
static CGFloat const kSPKMenuPictureLineHeight = 44.0;
static CGFloat const kSPKMenuPictureLineIconSide = 22.0;
static CGFloat const kSPKMenuPictureCircleSide = 42.0;
static CGFloat const kSPKMenuPictureCirclesHeight = 80.0;
static NSTimeInterval const kSPKMenuPictureHoldDuration = 0.3;

#pragma mark - Line

@implementation SPKActionMenuLine

+ (instancetype)lineOfKind:(SPKActionMenuLineKind)kind title:(NSString *)title iconName:(NSString *)iconName {
    SPKActionMenuLine *line = [self new];
    line->_kind = kind;
    line->_title = [title copy];
    line->_iconName = [iconName copy];
    return line;
}

- (BOOL)looksLike:(SPKActionMenuLine *)line {
    NSString *(^look)(SPKActionMenuLine *) = ^NSString *(SPKActionMenuLine *drawn) {
        return [NSString stringWithFormat:@"%ld|%@|%@|%@|%@|%d|%d", (long)drawn.kind, drawn.identifier, drawn.title, drawn.iconName, drawn.detail, drawn.hasChoices, drawn.pale];
    };
    return [look(self) isEqualToString:look(line)];
}

@end

@interface SPKActionMenuLineView : UIControl
@property (nonatomic, strong, readonly) SPKActionMenuLine *line;
- (instancetype)initWithLine:(SPKActionMenuLine *)line;
/// NO under the last line.
@property (nonatomic) BOOL showsSeparator;
/// Drawn above the others while the finger moves it.
@property (nonatomic) BOOL lifted;
@end

@implementation SPKActionMenuLineView {
    UIView *_separator;
}

- (instancetype)initWithLine:(SPKActionMenuLine *)line {
    if ((self = [super initWithFrame:CGRectZero])) {
        _line = line;
        BOOL adds = line.kind == SPKActionMenuLineAdd;
        UIColor *color = adds ? [SPKUtils SPKColor_InstagramSecondaryText] : [SPKUtils SPKColor_InstagramPrimaryText];
        UIImageView *icon = SPKPictureIcon(line.iconName, kSPKMenuPictureLineIconSide);
        icon.tintColor = color;
        UILabel *title = SPKPictureLabel(line.title, [UIFont systemFontOfSize:16.0], color);
        [title setContentCompressionResistancePriority:UILayoutPriorityDefaultHigh forAxis:UILayoutConstraintAxisHorizontal];
        UILabel *detail = SPKPictureLabel(line.detail, [UIFont systemFontOfSize:13.0], [SPKUtils SPKColor_InstagramSecondaryText]);
        [detail setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];

        NSMutableArray<UIView *> *views = [NSMutableArray arrayWithObjects:icon, title, SPKPictureSpacer(), detail, nil];
        if (!adds) {
            SPKPictureSign *sign = [SPKPictureSign new];
            [sign showHidden:NO options:line.kind != SPKActionMenuLineAction || line.hasChoices];
            [views addObject:sign];
        }
        UIStackView *row = SPKPictureRow(views, 10.0);
        row.userInteractionEnabled = NO;
        SPKPicturePlace(row, self, 0.0, 14.0, 0.0, 10.0);
        icon.alpha = title.alpha = line.pale ? 0.35 : 1.0;

        _separator = [UIView new];
        _separator.backgroundColor = [[SPKUtils SPKColor_InstagramSeparator] colorWithAlphaComponent:0.6];
        SPKPicturePlace(_separator, self, SPKPictureFree, 0.0, 0.0, 0.0);
        SPKPictureSize(_separator, SPKPictureFree, 1.0);

        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        self.accessibilityLabel = line.title;
        self.accessibilityValue = line.detail;
    }
    return self;
}

- (void)setShowsSeparator:(BOOL)showsSeparator {
    _showsSeparator = showsSeparator;
    _separator.hidden = !showsSeparator || self.lifted;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    if (!self.lifted)
        self.backgroundColor = highlighted ? [SPKUtils SPKColor_InstagramPressedBackground] : UIColor.clearColor;
}

- (void)setLifted:(BOOL)lifted {
    _lifted = lifted;
    self.showsSeparator = self.showsSeparator;
    self.backgroundColor = lifted ? [SPKUtils SPKColor_InstagramBackground] : UIColor.clearColor;
    self.layer.cornerRadius = lifted ? 12.0 : 0.0;
    self.layer.shadowOpacity = lifted ? 0.18 : 0.0;
    self.layer.shadowRadius = 9.0;
    self.layer.shadowOffset = CGSizeMake(0.0, 4.0);
    self.transform = lifted ? CGAffineTransformMakeScale(1.04, 1.04) : CGAffineTransformIdentity;
}

@end

#pragma mark - Circles

// The icons at the top of the menu, edited together.
@interface SPKActionMenuCirclesView : UIControl
- (instancetype)initWithActions:(NSArray<NSString *> *)actions;
@end

@implementation SPKActionMenuCirclesView

- (instancetype)initWithActions:(NSArray<NSString *> *)actions {
    if ((self = [super initWithFrame:CGRectZero])) {
        NSMutableArray<UIView *> *columns = [NSMutableArray array];
        NSMutableArray<NSString *> *names = [NSMutableArray array];
        for (NSString *identifier in actions) {
            [columns addObject:[self columnOfAction:identifier]];
            [names addObject:SPKActionMenuCircleTitle(identifier)];
        }
        UIView *icons = nil;
        if (columns.count > 0) {
            UIStackView *circles = SPKPictureRow(columns, 0.0);
            circles.distribution = UIStackViewDistributionFillEqually;
            icons = circles;
        } else {
            icons = SPKPictureLabel(@"Quick actions", [UIFont systemFontOfSize:16.0], [SPKUtils SPKColor_InstagramPrimaryText]);
            icons.alpha = 0.35;
        }
        SPKPictureSign *sign = [SPKPictureSign new];
        [sign showHidden:NO options:YES];
        UIStackView *row = SPKPictureRow(@[ icons, sign ], 4.0);
        row.userInteractionEnabled = NO;
        SPKPicturePlace(row, self, 0.0, columns.count > 0 ? 6.0 : 14.0, 0.0, 10.0);

        UIView *separator = [UIView new];
        separator.backgroundColor = [[SPKUtils SPKColor_InstagramSeparator] colorWithAlphaComponent:0.6];
        SPKPicturePlace(separator, self, SPKPictureFree, 0.0, 0.0, 0.0);
        SPKPictureSize(separator, SPKPictureFree, 1.0);

        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        self.accessibilityLabel = @"Quick actions";
        self.accessibilityValue = [names componentsJoinedByString:@", "];
    }
    return self;
}

- (UIView *)columnOfAction:(NSString *)identifier {
    UIView *circle = [UIView new];
    circle.backgroundColor = [SPKUtils SPKColor_InstagramSecondaryBackground];
    circle.layer.cornerRadius = kSPKMenuPictureCircleSide / 2.0;
    SPKPictureSize(circle, kSPKMenuPictureCircleSide, kSPKMenuPictureCircleSide);
    CGFloat margin = (kSPKMenuPictureCircleSide - kSPKMenuPictureLineIconSide) / 2.0;
    SPKPicturePlace(SPKPictureIcon(SPKActionDescriptorIconName(identifier), kSPKMenuPictureLineIconSide), circle, margin, margin, margin, margin);
    UILabel *title = SPKPictureLabel(SPKActionMenuCircleTitle(identifier), [UIFont systemFontOfSize:12.0], [SPKUtils SPKColor_InstagramPrimaryText]);
    return SPKPictureColumn(@[ circle, title ], 4.0, UIStackViewAlignmentCenter);
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.backgroundColor = highlighted ? [SPKUtils SPKColor_InstagramPressedBackground] : UIColor.clearColor;
}

@end

#pragma mark - Picture

@implementation SPKActionButtonMenuPicture {
    SPKActionButtonSource _source;
    UIView *_canvas;
    UIView *_menu;
    UILabel *_caption;
    SPKActionMenuCirclesView *_circles;
    NSArray<NSString *> *_circleActions;
    NSMutableArray<SPKActionMenuLineView *> *_lineViews;
    // The line being moved, its place before that, and where the finger holds it.
    SPKActionMenuLineView *_moving;
    NSUInteger _movingFrom;
    CGFloat _movingGrip;
}

- (instancetype)initWithSource:(SPKActionButtonSource)source {
    if ((self = [super initWithFrame:CGRectZero])) {
        _source = source;
        _lineViews = [NSMutableArray array];
        _canvas = [UIView new];
        _canvas.backgroundColor = [SPKUtils SPKColor_InstagramSecondaryBackground];
        _canvas.clipsToBounds = YES;
        _canvas.layer.cornerRadius = kSPKMenuPictureRadius;
        _canvas.layer.cornerCurve = kCACornerCurveContinuous;
        _canvas.layer.borderWidth = 1.0;
        [self addSubview:_canvas];
        [self addScreen];

        _menu = [UIView new];
        _menu.backgroundColor = [SPKUtils SPKColor_InstagramBackground];
        _menu.layer.cornerRadius = kSPKMenuPictureMenuRadius;
        _menu.layer.cornerCurve = kCACornerCurveContinuous;
        _menu.layer.shadowOpacity = 0.12;
        _menu.layer.shadowRadius = 14.0;
        _menu.layer.shadowOffset = CGSizeMake(0.0, 5.0);
        [_canvas addSubview:_menu];

        _caption = [UILabel new];
        _caption.textAlignment = NSTextAlignmentCenter;
        _caption.adjustsFontSizeToFitWidth = YES;
        _caption.minimumScaleFactor = 0.8;
        _caption.accessibilityLabel = @"Tap a line or the icons at the top to edit them. Hold a line to move it.";
        [self addSubview:_caption];
        [self applyAppearance];
    }
    return self;
}

// Neither a layer color nor an image in a text follows the appearance on its own.
- (void)applyAppearance {
    _canvas.layer.borderColor = [[SPKUtils SPKColor_InstagramSeparator] resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    _caption.attributedText = SPKPictureGestures(@[ @[ @"ellipsis", @"Tap", @" to edit" ], @[ @"arrow.up.and.down", @"Hold", @" to move" ] ], self.traitCollection);
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self applyAppearance];
}

#pragma mark Screen

// The place of the button in Instagram: a bar of the post, of the profile or of the chat photo,
// or a photo that fills the screen.
- (void)addScreen {
    UIView *button = SPKPictureIcon(@"action", kSPKMenuPictureIconSide);
    NSArray<UIView *> *views = nil;
    CGFloat spacing = 16.0;
    SPKPicturePost *behind = nil;
    switch (_source) {
    case SPKActionButtonSourceFeed:
        views = @[ [self icon:@"heart"], [self icon:@"comment"], [self icon:@"repost"], [self icon:@"messages"], SPKPictureSpacer(), button, [self icon:@"save"] ];
        break;
    case SPKActionButtonSourceProfile:
        views = @[ [self icon:@"chevron_left"], [self nameOf:[SPKPictureContent storyPeople].firstObject], SPKPictureSpacer(), button, [self icon:@"notification"], [self icon:@"more"] ];
        break;
    case SPKActionButtonSourceDirect: {
        SPKPicturePerson *person = [SPKPictureContent exampleNamed:@"mia.cat" sample:SPKPictureSampleCat line:nil];
        views = @[ [self icon:@"chevron_left"], SPKPictureNames(person.name, @"Today"), SPKPictureSpacer(), button ];
        break;
    }
    case SPKActionButtonSourceReels:
        behind = [SPKPictureContent reel];
        break;
    case SPKActionButtonSourceStories:
        behind = [SPKPictureContent story];
        break;
    case SPKActionButtonSourceInstants:
        // An example, since Instants are private.
        behind = [SPKPicturePost new];
        behind.author = [SPKPictureContent exampleNamed:@"mia.cat" sample:SPKPictureSampleCat line:nil];
        behind.samplePhoto = SPKPictureSampleImage(SPKPictureSampleStars);
        break;
    }

    UIView *ground = [UIView new];
    ground.backgroundColor = [SPKUtils SPKColor_InstagramBackground];
    if (behind) {
        SPKPicturePlace([[SPKPicturePhotoView alloc] initWithPost:behind], _canvas, 0.0, 0.0, 0.0, 0.0);
        SPKPicturePlace([SPKPictureShadeView new], _canvas, 0.0, 0.0, 0.0, 0.0);
        ground.backgroundColor = UIColor.clearColor;
        UILabel *name = [self nameOf:behind.author];
        name.textColor = UIColor.whiteColor;
        BOOL plain = _source == SPKActionButtonSourceReels;
        views = @[ SPKPictureAvatar(behind.author, 32.0), name, SPKPictureSpacer(), plain ? SPKPictureWhite(button) : SPKPictureOverlayButton(@[ button ]) ];
        spacing = 9.0;
    }
    SPKPicturePlace(SPKPictureInset(SPKPictureRow(views, spacing), kSPKMenuPictureBarHeight, 0.0, 14.0, 0.0), ground, 0.0, 0.0, 0.0, 0.0);
    SPKPicturePlace(ground, _canvas, 0.0, 0.0, SPKPictureFree, 0.0);
}

- (UIView *)icon:(NSString *)name {
    return SPKPictureIcon(name, kSPKMenuPictureIconSide);
}

- (UILabel *)nameOf:(SPKPicturePerson *)person {
    UILabel *name = SPKPictureLabel(person.name, SPKPictureNameFont(), [SPKUtils SPKColor_InstagramPrimaryText]);
    [name setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    return name;
}

#pragma mark Lines

// NO after a move, which already put the lines in their new order.
- (BOOL)needsToDraw:(NSArray<SPKActionMenuLine *> *)lines {
    if (lines.count != _lineViews.count)
        return YES;
    for (NSUInteger index = 0; index < lines.count; index++) {
        if (![_lineViews[index].line looksLike:lines[index]])
            return YES;
    }
    return NO;
}

- (void)showLines:(NSArray<SPKActionMenuLine *> *)lines circles:(NSArray<NSString *> *)circles {
    if (![circles isEqualToArray:_circleActions])
        [self drawCircles:circles];
    if (![self needsToDraw:lines])
        return;
    for (SPKActionMenuLineView *view in _lineViews)
        [view removeFromSuperview];
    [_lineViews removeAllObjects];
    _moving = nil;
    for (SPKActionMenuLine *line in lines) {
        SPKActionMenuLineView *view = [[SPKActionMenuLineView alloc] initWithLine:line];
        [view addTarget:self action:@selector(lineTapped:) forControlEvents:UIControlEventTouchUpInside];
        if (line.kind == SPKActionMenuLineAction || line.kind == SPKActionMenuLineSubmenu) {
            UILongPressGestureRecognizer *hold = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(lineHeld:)];
            hold.minimumPressDuration = kSPKMenuPictureHoldDuration;
            [view addGestureRecognizer:hold];
            [self addMoveActionsTo:view];
        }
        [_menu addSubview:view];
        [_lineViews addObject:view];
    }
    [self setNeedsLayout];
}

- (void)drawCircles:(NSArray<NSString *> *)actions {
    [_circles removeFromSuperview];
    _circleActions = [actions copy];
    _circles = [[SPKActionMenuCirclesView alloc] initWithActions:actions];
    [_circles addTarget:self action:@selector(circlesTapped) forControlEvents:UIControlEventTouchUpInside];
    [_menu addSubview:_circles];
    [self setNeedsLayout];
}

- (CGFloat)circlesHeight {
    return _circleActions.count > 0 ? kSPKMenuPictureCirclesHeight : kSPKMenuPictureLineHeight;
}

// Where the first line starts.
- (CGFloat)linesTop {
    return kSPKMenuPictureMenuPadding + [self circlesHeight];
}

- (CGFloat)menuHeight {
    return [self linesTop] + _lineViews.count * kSPKMenuPictureLineHeight + kSPKMenuPictureMenuPadding;
}

- (CGFloat)canvasHeight {
    return kSPKMenuPictureBarHeight + kSPKMenuPictureMenuGap + [self menuHeight] + kSPKMenuPictureMenuMargin;
}

- (CGFloat)preferredHeight {
    return kSPKMenuPictureTop + [self canvasHeight] + kSPKMenuPictureCaptionHeight;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = MAX(0.0, CGRectGetWidth(self.bounds) - 2.0 * kSPKMenuPictureSide);
    _canvas.frame = CGRectMake(kSPKMenuPictureSide, kSPKMenuPictureTop, width, [self canvasHeight]);
    _caption.frame = CGRectMake(kSPKMenuPictureSide, CGRectGetMaxY(_canvas.frame), width, kSPKMenuPictureCaptionHeight);
    CGFloat menuWidth = MIN(kSPKMenuPictureMenuWidth, MAX(0.0, width - 2.0 * kSPKMenuPictureMenuMargin));
    _menu.frame = CGRectMake(width - kSPKMenuPictureMenuMargin - menuWidth, kSPKMenuPictureBarHeight + kSPKMenuPictureMenuGap, menuWidth, [self menuHeight]);
    _menu.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:_menu.bounds cornerRadius:kSPKMenuPictureMenuRadius].CGPath;
    [self placeLines];
}

- (void)placeLines {
    CGFloat width = CGRectGetWidth(_menu.bounds), top = [self linesTop];
    _circles.frame = CGRectMake(0.0, kSPKMenuPictureMenuPadding, width, [self circlesHeight]);
    [_lineViews enumerateObjectsUsingBlock:^(SPKActionMenuLineView *view, NSUInteger index, __unused BOOL *stop) {
        view.showsSeparator = index + 1 < self->_lineViews.count;
        if (view == self->_moving)
            return;
        view.bounds = CGRectMake(0.0, 0.0, width, kSPKMenuPictureLineHeight);
        view.center = CGPointMake(width / 2.0, top + (index + 0.5) * kSPKMenuPictureLineHeight);
    }];
}

- (void)circlesTapped {
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    [self.delegate menuPictureDidTapCircles:self];
}

- (void)lineTapped:(SPKActionMenuLineView *)view {
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    [self.delegate menuPicture:self didTapLine:view.line];
}

#pragma mark Moving a line

// The places of the lines of one kind, which only trade places among themselves.
- (NSRange)rangeOfKind:(SPKActionMenuLineKind)kind {
    NSIndexSet *places = [_lineViews indexesOfObjectsPassingTest:^BOOL(SPKActionMenuLineView *view, __unused NSUInteger index, __unused BOOL *stop) {
        return view.line.kind == kind;
    }];
    return NSMakeRange(places.firstIndex, places.count);
}

- (void)slideIntoPlace {
    [UIView animateWithDuration:0.25
                          delay:0.0
                        options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
                         [self placeLines];
                     }
                     completion:nil];
}

- (void)lineHeld:(UILongPressGestureRecognizer *)hold {
    SPKActionMenuLineView *view = (SPKActionMenuLineView *)hold.view;
    CGFloat finger = [hold locationInView:_menu].y;
    if (hold.state == UIGestureRecognizerStateBegan) {
        _moving = view;
        _movingFrom = [_lineViews indexOfObject:view];
        _movingGrip = view.center.y - finger;
        [_menu bringSubviewToFront:view];
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
        [UIView animateWithDuration:0.2 animations:^{
            view.lifted = YES;
        }];
        return;
    }
    if (view != _moving)
        return;

    NSRange range = [self rangeOfKind:view.line.kind];
    if (hold.state == UIGestureRecognizerStateChanged) {
        view.center = CGPointMake(view.center.x, finger + _movingGrip);
        CGFloat place = floor((view.center.y - [self linesTop]) / kSPKMenuPictureLineHeight);
        NSUInteger to = (NSUInteger)MIN(MAX(place, (CGFloat)range.location), (CGFloat)(NSMaxRange(range) - 1));
        if (to == [_lineViews indexOfObject:view])
            return;
        [_lineViews removeObject:view];
        [_lineViews insertObject:view atIndex:to];
        [[UISelectionFeedbackGenerator new] selectionChanged];
        [self slideIntoPlace];
        return;
    }

    _moving = nil;
    NSUInteger from = _movingFrom, to = [_lineViews indexOfObject:view];
    [UIView animateWithDuration:0.25
        animations:^{
            view.lifted = NO;
            [self placeLines];
        }
        completion:^(__unused BOOL finished) {
            // The page reloads after a change, so the line lands first.
            if (from != to)
                [self.delegate menuPicture:self didMoveLinesOfKind:view.line.kind from:from - range.location to:to - range.location];
        }];
}

// VoiceOver moves a line one place at a time.
- (void)addMoveActionsTo:(SPKActionMenuLineView *)view {
    __weak typeof(self) weakSelf = self;
    __weak SPKActionMenuLineView *weakView = view;
    UIAccessibilityCustomAction * (^action)(NSString *, NSInteger) = ^(NSString *name, NSInteger step) {
        return [[UIAccessibilityCustomAction alloc] initWithName:name
                                                   actionHandler:^BOOL(__unused UIAccessibilityCustomAction *custom) {
                                                       return [weakSelf moveView:weakView by:step];
                                                   }];
    };
    view.accessibilityCustomActions = @[ action(@"Move up", -1), action(@"Move down", 1) ];
}

- (BOOL)moveView:(SPKActionMenuLineView *)view by:(NSInteger)step {
    NSRange range = [self rangeOfKind:view.line.kind];
    NSInteger from = (NSInteger)[_lineViews indexOfObject:view] - (NSInteger)range.location;
    if (from + step < 0 || from + step >= (NSInteger)range.length)
        return NO;
    [self.delegate menuPicture:self didMoveLinesOfKind:view.line.kind from:(NSUInteger)from to:(NSUInteger)(from + step)];
    return YES;
}

@end
