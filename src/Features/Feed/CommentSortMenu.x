#import "../../Utils.h"
#import "../../InstagramHeaders.h"
#import "../../Shared/UI/SPKChipGlass.h"
#import "../../Shared/UI/SPKNotificationCenter.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import <math.h>

// Sorts the comments by date. Instagram has its own sorting, but its server only gives it to
// some accounts, so the loaded comments are sorted here. Everything else keeps its place in the
// list.

#pragma mark - Preferences

// Read once at launch, so a change needs a restart.
static NSString *const kSPKCommentSortEnabledKey = @"feed_comments_sort_menu";

// The current order. It applies right away and is kept for the next comments.
static NSString *const kSPKCommentSortModeKey = @"feed_comments_sort_mode";

static NSString *const kSPKCommentSortModeDefault = @"default";
static NSString *const kSPKCommentSortModeNewest = @"newest";
static NSString *const kSPKCommentSortModeOldest = @"oldest";



// Every comment is loaded before sorting, or the list would keep moving. Asking again while a
// page loads is ignored by Instagram, so the wait can be short.
static const NSTimeInterval kSPKCommentSortPreloadTick = 0.06;

// No new comment after this many tries means that everything is loaded, or that the network
// failed.
static const NSUInteger kSPKCommentSortPreloadStallTicks = 25;

// A limit for posts with thousands of comments.
static const NSUInteger kSPKCommentSortPreloadMaxRounds = 200;

static const void *kSPKCommentSortEntryAssocKey = &kSPKCommentSortEntryAssocKey;
static const void *kSPKCommentSortTargetAssocKey = &kSPKCommentSortTargetAssocKey;
static const void *kSPKCommentSortPreloadedAssocKey = &kSPKCommentSortPreloadedAssocKey;

// The order on screen is kept while a finger is on the list, so nothing moves under it.
static const void *kSPKCommentSortFrozenAssocKey = &kSPKCommentSortFrozenAssocKey;
static const void *kSPKCommentSortCacheAssocKey = &kSPKCommentSortCacheAssocKey;
static const void *kSPKCommentSortPendingAssocKey = &kSPKCommentSortPendingAssocKey;

static NSString *SPKCommentSortMode(void) {
    NSString *mode = [SPKUtils getStringPref:kSPKCommentSortModeKey];
    if ([mode isEqualToString:kSPKCommentSortModeNewest] ||
        [mode isEqualToString:kSPKCommentSortModeOldest]) {
        return mode;
    }
    return kSPKCommentSortModeDefault;
}

static NSString *SPKCommentSortModeTitle(NSString *mode) {
    if ([mode isEqualToString:kSPKCommentSortModeNewest])
        return @"Newest first";
    if ([mode isEqualToString:kSPKCommentSortModeOldest])
        return @"Oldest first";
    return @"Instagram's order";
}

// Down: newest first. Up: oldest first. Both: Instagram's order.
static NSString *SPKCommentSortModeSymbol(NSString *mode) {
    if ([mode isEqualToString:kSPKCommentSortModeNewest])
        return @"arrow.down";
    if ([mode isEqualToString:kSPKCommentSortModeOldest])
        return @"arrow.up";
    return @"arrow.up.arrow.down";
}


#pragma mark - Runtime reading

// Reads a variable that Instagram gives no other access to.
static id SPKCommentSortIvarValue(id object, const char *name) {
    if (!object || !name)
        return nil;
    Ivar ivar = class_getInstanceVariable(object_getClass(object), name);
    if (!ivar)
        return nil;
    const char *encoding = ivar_getTypeEncoding(ivar);
    if (!encoding || (encoding[0] != '@' && encoding[0] != '#'))
        return nil;
    return object_getIvar(object, ivar);
}

// Same, for a yes or no value.
static BOOL SPKCommentSortBoolIvar(id object, const char *name, BOOL fallback) {
    if (!object || !name)
        return fallback;
    Ivar ivar = class_getInstanceVariable(object_getClass(object), name);
    if (!ivar)
        return fallback;
    const char *encoding = ivar_getTypeEncoding(ivar);
    if (!encoding || (encoding[0] != 'B' && encoding[0] != 'c'))
        return fallback;
    uint8_t *base = (uint8_t *)(__bridge void *)object;
    return *(base + ivar_getOffset(ivar)) != 0;
}

static id SPKCommentSortSend(id target, SEL selector) {
    if (!target || !selector || ![target respondsToSelector:selector])
        return nil;
    return ((id (*)(id, SEL))objc_msgSend)(target, selector);
}

// The comments, and whether more are left to load.
static id SPKCommentSortThread(UIViewController *controller) {
    id manager = SPKCommentSortIvarValue(controller, "_threadManager");
    id thread = SPKCommentSortSend(manager, NSSelectorFromString(@"commentThread"));
    if (!thread)
        thread = SPKCommentSortIvarValue(manager, "commentThread");
    return thread;
}

#pragma mark - Sort key

// The date of a comment, alone or with its replies. NAN for anything else, which must not move.
static double SPKCommentSortDateForObject(id object) {
    if (!object)
        return NAN;

    id comment = object;
    id parentComment = SPKCommentSortIvarValue(object, "_parentComment");
    if (parentComment)
        comment = parentComment;

    id createdAt = SPKCommentSortSend(comment, NSSelectorFromString(@"createdAt"));
    if (!createdAt)
        return NAN;

    SEL interval = NSSelectorFromString(@"timeIntervalSince1970");
    if (![createdAt respondsToSelector:interval])
        return NAN;

    return ((double (*)(id, SEL))objc_msgSend)(createdAt, interval);
}

// Sorts the comments among their own places; everything else stays where it was. Each date is
// read once, since a long list would read it thousands of times.
static NSArray *SPKCommentSortReorder(NSArray *objects, NSString *mode) {
    if (objects.count < 2)
        return objects;

    NSUInteger count = objects.count;
    NSMutableArray *sortableIndexes = [NSMutableArray arrayWithCapacity:count];
    NSMutableArray *sortableObjects = [NSMutableArray arrayWithCapacity:count];
    NSMutableArray<NSNumber *> *sortableDates = [NSMutableArray arrayWithCapacity:count];

    for (NSUInteger index = 0; index < count; index++) {
        id object = objects[index];
        double date = SPKCommentSortDateForObject(object);
        if (isnan(date))
            continue;
        [sortableIndexes addObject:@(index)];
        [sortableObjects addObject:object];
        [sortableDates addObject:@(date)];
    }

    if (sortableObjects.count < 2)
        return objects;

    // Sorts positions, so each comment keeps the date already read.
    BOOL newestFirst = [mode isEqualToString:kSPKCommentSortModeNewest];
    NSMutableArray<NSNumber *> *order = [NSMutableArray arrayWithCapacity:sortableObjects.count];
    for (NSUInteger position = 0; position < sortableObjects.count; position++)
        [order addObject:@(position)];

    [order sortUsingComparator:^NSComparisonResult(NSNumber *first, NSNumber *second) {
        double firstDate = sortableDates[first.unsignedIntegerValue].doubleValue;
        double secondDate = sortableDates[second.unsignedIntegerValue].doubleValue;
        if (firstDate == secondDate)
            return NSOrderedSame;
        BOOL firstComesFirst = newestFirst ? (firstDate > secondDate) : (firstDate < secondDate);
        return firstComesFirst ? NSOrderedAscending : NSOrderedDescending;
    }];

    NSMutableArray *reordered = [objects mutableCopy];
    for (NSUInteger position = 0; position < order.count; position++) {
        NSUInteger slot = [sortableIndexes[position] unsignedIntegerValue];
        reordered[slot] = sortableObjects[order[position].unsignedIntegerValue];
    }
    return reordered;
}

#pragma mark - Preloading

// The number of comments loaded so far.
static NSUInteger SPKCommentSortLoadedCount(id thread) {
    NSArray *comments = SPKCommentSortSend(thread, NSSelectorFromString(@"comments"));
    if (![comments isKindOfClass:[NSArray class]])
        comments = SPKCommentSortIvarValue(thread, "_comments");
    return [comments isKindOfClass:[NSArray class]] ? comments.count : 0;
}

// Asks for more, then checks whether more came.
static void SPKCommentSortPreloadTick(UIViewController *controller,
                                      NSUInteger round,
                                      NSUInteger lastCount,
                                      NSUInteger stalled) {
    if (!controller || round >= kSPKCommentSortPreloadMaxRounds) {
        return;
    }

    id thread = SPKCommentSortThread(controller);
    if (!thread)
        return;

    NSUInteger count = SPKCommentSortLoadedCount(thread);

    // YES when it cannot be read: the number of tries is limited anyway.
    if (!SPKCommentSortBoolIvar(thread, "_moreCommentsAvailableBelow", YES)) {
        return;
    }

    NSUInteger nextStalled = (count > lastCount) ? 0 : (stalled + 1);
    if (nextStalled >= kSPKCommentSortPreloadStallTicks) {
        return;
    }

    SEL nearBottom = NSSelectorFromString(@"scrollViewWillScrollNearBottom:triggeredByManualCheck:");
    if (![controller respondsToSelector:nearBottom]) {
        return;
    }

    id collectionView = SPKCommentSortIvarValue(controller, "_collectionView");
    ((void (*)(id, SEL, id, BOOL))objc_msgSend)(controller, nearBottom, collectionView, YES);

    __weak UIViewController *weakController = controller;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kSPKCommentSortPreloadTick * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        UIViewController *strongController = weakController;
        if (strongController)
            SPKCommentSortPreloadTick(strongController, round + 1, count, nextStalled);
    });
}

// Runs once per post, and only when an order was chosen.
static void SPKCommentSortStartPreload(UIViewController *controller) {
    if (objc_getAssociatedObject(controller, kSPKCommentSortPreloadedAssocKey))
        return;
    if ([SPKCommentSortMode() isEqualToString:kSPKCommentSortModeDefault])
        return;

    objc_setAssociatedObject(controller, kSPKCommentSortPreloadedAssocKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    SPKCommentSortPreloadTick(controller, 0, 0, 0);
}

#pragma mark - Entry control

@interface SPKCommentSortTarget : NSObject
@property (nonatomic, weak) UIViewController *controller;
@property (nonatomic, weak) UIButton *button;
- (void)cycleSortMode:(UIButton *)sender;
@end

// The arrow follows the order in use.
static void SPKCommentSortApplySymbol(UIButton *button, NSString *mode) {
    if (!button)
        return;
    // The size is set on the button, which ignores the one of the image. A little lighter than
    // the send button beside it.
    UIImageSymbolConfiguration *configuration =
        [UIImageSymbolConfiguration configurationWithPointSize:20.0 weight:UIImageSymbolWeightMedium];
    UIImage *symbol = [UIImage systemImageNamed:SPKCommentSortModeSymbol(mode)
                              withConfiguration:configuration];
    [button setImage:symbol forState:UIControlStateNormal];
    [button setPreferredSymbolConfiguration:configuration forImageInState:UIControlStateNormal];
    button.accessibilityValue = SPKCommentSortModeTitle(mode);
}

@implementation SPKCommentSortTarget

// Each tap goes to the next order: Instagram's, newest, oldest.
- (void)cycleSortMode:(UIButton *)sender {
    NSString *current = SPKCommentSortMode();
    NSString *next = kSPKCommentSortModeNewest;
    if ([current isEqualToString:kSPKCommentSortModeNewest])
        next = kSPKCommentSortModeOldest;
    else if ([current isEqualToString:kSPKCommentSortModeOldest])
        next = kSPKCommentSortModeDefault;

    SPKPreferenceSetObject(next, kSPKCommentSortModeKey);
    SPKCommentSortApplySymbol(sender, next);

    UIViewController *controller = self.controller;
    if (!controller)
        return;

    // Asks the list to update, which applies the new order.
    id listAdapter = SPKCommentSortIvarValue(controller, "_listAdapter");
    SEL performUpdates = NSSelectorFromString(@"performUpdatesAnimated:completion:");
    if ([listAdapter respondsToSelector:performUpdates]) {
        ((void (*)(id, SEL, BOOL, id))objc_msgSend)(listAdapter, performUpdates, YES, nil);
    }

    // Sorting needs all the comments.
    if (![next isEqualToString:kSPKCommentSortModeDefault])
        SPKCommentSortStartPreload(controller);

    SPKNotify(kSPKNotificationCommentSortUnavailable, @"Comment sorting",
              SPKCommentSortModeTitle(next), @"sort", SPKNotificationToneSuccess);
}

@end

// The sheet that holds the comments, so the button moves with it. It is the highest view that
// is still shorter than the screen, or the last one when the sheet is fully open.
static UIView *SPKCommentSortSheetView(UIViewController *controller) {
    UIView *view = [controller isViewLoaded] ? controller.view : nil;
    UIWindow *window = view.window;
    if (!view || !window)
        return nil;

    CGFloat windowHeight = CGRectGetHeight(window.bounds);
    UIView *lastBelowWindow = view;
    UIView *shortest = nil;

    for (UIView *candidate = view; candidate && candidate != window; candidate = candidate.superview) {
        if (candidate.superview == window)
            lastBelowWindow = candidate;
        if (CGRectGetHeight(candidate.bounds) < windowHeight - 1.0)
            shortest = candidate;
    }
    return shortest ?: lastBelowWindow;
}

static void SPKSeatCommentSortEntry(UIViewController *controller) {
    if (objc_getAssociatedObject(controller, kSPKCommentSortEntryAssocKey))
        return;

    UIView *container = SPKCommentSortSheetView(controller);
    if (!container) {
        return;
    }

    SPKCommentSortTarget *target = [SPKCommentSortTarget new];
    target.controller = controller;

    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    button.tintColor = UIColor.labelColor;
    button.accessibilityLabel = @"Sort comments";
    button.imageView.contentMode = UIViewContentModeScaleAspectFit;
    [button addTarget:target action:@selector(cycleSortMode:) forControlEvents:UIControlEventTouchUpInside];
    SPKCommentSortApplySymbol(button, SPKCommentSortMode());
    target.button = button;

    // A gray background, so the arrow stays readable on white.
    button.backgroundColor = [UIColor.secondarySystemBackgroundColor colorWithAlphaComponent:0.94];
    SPKChipApplyStaticGlass(button, 22.0);
    button.layer.cornerRadius = 22.0;
    button.layer.cornerCurve = kCACornerCurveContinuous;
    button.layer.borderWidth = 0.5;
    button.layer.borderColor = [UIColor.separatorColor colorWithAlphaComponent:0.4].CGColor;
    button.layer.zPosition = 5000.0;

    [container addSubview:button];
    [container bringSubviewToFront:button];

    // At the same height as the send button, on the other side and at the same distance from
    // the edge.
    UILayoutGuide *guide = container.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [button.widthAnchor constraintEqualToConstant:44.0],
        [button.heightAnchor constraintEqualToConstant:44.0],
        [button.leadingAnchor constraintEqualToAnchor:guide.leadingAnchor constant:19.7],
        [button.topAnchor constraintEqualToAnchor:guide.topAnchor constant:0.5],
    ]];

    objc_setAssociatedObject(controller, kSPKCommentSortTargetAssocKey, target, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(controller, kSPKCommentSortEntryAssocKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

}

static void SPKRemoveCommentSortEntry(UIViewController *controller) {
    UIButton *button = objc_getAssociatedObject(controller, kSPKCommentSortEntryAssocKey);
    if (!button)
        return;
    [button removeFromSuperview];
    objc_setAssociatedObject(controller, kSPKCommentSortEntryAssocKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(controller, kSPKCommentSortTargetAssocKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

#pragma mark - Hooks

%group SPKCommentSortHooks

%hook IGCommentThreadViewController

// Gives Instagram the comments in the chosen order; it moves the rows itself.
- (NSArray *)objectsForListAdapter:(id)listAdapter {
    NSArray *objects = %orig;
    if (![objects isKindOfClass:[NSArray class]] || objects.count < 2)
        return objects;

    NSString *mode = SPKCommentSortMode();
    if ([mode isEqualToString:kSPKCommentSortModeDefault])
        return objects;

    // New comments wait while the list is moving. The list itself is asked, since Instagram
    // does not always announce the end of a gesture.
    UIScrollView *listView = SPKCommentSortIvarValue(self, "_collectionView");
    BOOL inMotion = [listView isKindOfClass:[UIScrollView class]] &&
                    (listView.isTracking || listView.isDragging || listView.isDecelerating);
    if (inMotion || objc_getAssociatedObject(self, kSPKCommentSortFrozenAssocKey)) {
        NSArray *frozen = objc_getAssociatedObject(self, kSPKCommentSortCacheAssocKey);
        if (frozen.count > 0) {
            // Remembers that an update is waiting.
            objc_setAssociatedObject(self, kSPKCommentSortPendingAssocKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            return frozen;
        }
    }

    NSArray *reordered = SPKCommentSortReorder(objects, mode);
    objc_setAssociatedObject(self, kSPKCommentSortCacheAssocKey, reordered, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    return reordered;
}

// Applies the waiting update once the list stops.
static void SPKCommentSortFlushWhenIdle(UIViewController *controller) {
    if (!objc_getAssociatedObject(controller, kSPKCommentSortPendingAssocKey))
        return;

    UIScrollView *listView = SPKCommentSortIvarValue(controller, "_collectionView");
    BOOL inMotion = [listView isKindOfClass:[UIScrollView class]] &&
                    (listView.isTracking || listView.isDragging || listView.isDecelerating);

    if (!inMotion) {
        objc_setAssociatedObject(controller, kSPKCommentSortPendingAssocKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(controller, kSPKCommentSortFrozenAssocKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

        id listAdapter = SPKCommentSortIvarValue(controller, "_listAdapter");
        SEL performUpdates = NSSelectorFromString(@"performUpdatesAnimated:completion:");
        if ([listAdapter respondsToSelector:performUpdates])
            ((void (*)(id, SEL, BOOL, id))objc_msgSend)(listAdapter, performUpdates, NO, nil);
        return;
    }

    __weak UIViewController *weakController = controller;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIViewController *strongController = weakController;
        if (strongController)
            SPKCommentSortFlushWhenIdle(strongController);
    });
}

// A finger is down: the order is held.
- (void)scrollViewWillBeginDragging:(id)scrollView {
    %orig;
    objc_setAssociatedObject(self, kSPKCommentSortFrozenAssocKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    SPKCommentSortFlushWhenIdle((UIViewController *)self);
}

// The list stopped: new comments are added.
- (void)scrollViewDidEndScrolling:(id)scrollView {
    %orig;
    objc_setAssociatedObject(self, kSPKCommentSortFrozenAssocKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    SPKCommentSortFlushWhenIdle((UIViewController *)self);
}

// As early as possible, so the comments load while the sheet opens.
- (void)viewDidLoad {
    %orig;
    SPKCommentSortStartPreload((UIViewController *)self);
}

- (void)viewWillAppear:(BOOL)animated {
    %orig;
    SPKCommentSortStartPreload((UIViewController *)self);
}

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    SPKSeatCommentSortEntry((UIViewController *)self);
    SPKCommentSortStartPreload((UIViewController *)self);

    // The sheet can still be without a size the first time.
    __weak UIViewController *weakSelf = (UIViewController *)self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIViewController *strongSelf = weakSelf;
        if (strongSelf)
            SPKSeatCommentSortEntry(strongSelf);
    });
}

- (void)viewDidDisappear:(BOOL)animated {
    SPKRemoveCommentSortEntry((UIViewController *)self);
    %orig;
}

%end

%end

void SPKInstallCommentSortMenuHooksIfEnabled(void) {
    BOOL enabled = [SPKUtils getBoolPref:kSPKCommentSortEnabledKey];
    if (!enabled)
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKCommentSortHooks);
    });
}
