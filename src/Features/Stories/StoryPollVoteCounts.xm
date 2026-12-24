#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>

#import "../../Shared/UI/SPKChrome.h"
#import "../../Utils.h"

// MARK: - Values

static const char kSPKCellSectionControllerAssocKey = 0;
static const char kSPKOverlayPollViewsAssocKey = 0;

// Remembers the polls of a story, so only they are updated at each layout.
static void SPKRegisterPollViewWithOverlay(UIView *pollView) {
    Class overlayClass = NSClassFromString(@"IGStoryFullscreenOverlayView");
    if (!overlayClass)
        return;
    for (UIView *view = pollView.superview; view; view = view.superview) {
        if (![view isKindOfClass:overlayClass])
            continue;
        NSHashTable *pollViews = objc_getAssociatedObject(view, &kSPKOverlayPollViewsAssocKey);
        if (!pollViews) {
            pollViews = [NSHashTable weakObjectsHashTable];
            objc_setAssociatedObject(view, &kSPKOverlayPollViewsAssocKey, pollViews, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (![pollViews containsObject:pollView])
            [pollViews addObject:pollView];
        return;
    }
}

// MARK: - Size and place of the badge
#define kSPKPollBadgePaddingHorizontal 12.0
#define kSPKPollBadgePaddingVertical 6.0
#define kSPKPollBadgeMarginRight -6.0
// 0 is centered; another value moves it up or down.
#define kSPKPollBadgeCenterYOffset -18.0
// The space above the percentage
#define kSPKPollBadgePercentGap 3.0

// MARK: - Badge

// The number of votes, hidden from screenshots with the rest of the tweak.
@interface SPKStoryPollVoteBadge : UIView
@property (nonatomic, strong, readonly) UILabel *label;
@property (nonatomic, strong, readonly) UIView *pill;
- (instancetype)initWithFont:(UIFont *)font textColor:(UIColor *)textColor pillColor:(UIColor *)pillColor;
@end

@implementation SPKStoryPollVoteBadge {
    SPKChromeCanvas *_canvas;
}

- (instancetype)initWithFont:(UIFont *)font textColor:(UIColor *)textColor pillColor:(UIColor *)pillColor {
    self = [super initWithFrame:CGRectZero];
    if (!self)
        return nil;

    // Placed by hand, like the poll.
    self.translatesAutoresizingMaskIntoConstraints = YES;
    self.userInteractionEnabled = NO;
    self.clipsToBounds = NO;

    _canvas = [SPKChromeCanvas new];
    _canvas.userInteractionEnabled = NO;
    [self addSubview:_canvas];

    // Attached to this view, since the inner one is replaced later.
    UIView *host = _canvas.contentContainer;

    _pill = [[UIView alloc] init];
    _pill.translatesAutoresizingMaskIntoConstraints = NO;
    _pill.userInteractionEnabled = NO;
    _pill.backgroundColor = pillColor;
    _pill.layer.masksToBounds = YES;
    [host addSubview:_pill];

    _label = [[UILabel alloc] init];
    _label.translatesAutoresizingMaskIntoConstraints = NO;
    _label.font = font;
    _label.textColor = textColor;
    _label.textAlignment = NSTextAlignmentCenter;
    [host addSubview:_label];

    [NSLayoutConstraint activateConstraints:@[
        [_canvas.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [_canvas.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [_canvas.topAnchor constraintEqualToAnchor:self.topAnchor],
        [_canvas.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [_pill.leadingAnchor constraintEqualToAnchor:_canvas.leadingAnchor],
        [_pill.trailingAnchor constraintEqualToAnchor:_canvas.trailingAnchor],
        [_pill.topAnchor constraintEqualToAnchor:_canvas.topAnchor],
        [_pill.bottomAnchor constraintEqualToAnchor:_canvas.bottomAnchor],
        [_label.centerXAnchor constraintEqualToAnchor:_canvas.centerXAnchor],
        [_label.centerYAnchor constraintEqualToAnchor:_canvas.centerYAnchor],
    ]];

    return self;
}

@end

// MARK: - Tools

static id SPKCallMaybe(id object, NSString *selectorName) {
    if (!object || selectorName.length == 0)
        return nil;
    SEL selector = NSSelectorFromString(selectorName);
    if (![object respondsToSelector:selector])
        return nil;
    @try {
        return ((id (*)(id, SEL))objc_msgSend)(object, selector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static id SPKKVCMaybe(id object, NSString *key) {
    if (!object || key.length == 0)
        return nil;
    @try {
        return [object valueForKey:key];
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static id SPKObjectIvar(id object, const char *name) {
    if (!object || !name)
        return nil;
    for (Class cls = [object class]; cls && cls != [NSObject class]; cls = class_getSuperclass(cls)) {
        Ivar ivar = class_getInstanceVariable(cls, name);
        if (!ivar)
            continue;
        @try {
            return object_getIvar(object, ivar);
        } @catch (__unused NSException *exception) {
            return nil;
        }
    }
    return nil;
}

static NSArray *SPKArrayIvar(id object, const char *name) {
    id value = SPKObjectIvar(object, name);
    return [value isKindOfClass:[NSArray class]] ? value : nil;
}

// The first polls of Instagram only have two sides.
static BOOL SPKStoryPollHasTwoSides(UIView *pollView) {
    return [pollView isKindOfClass:%c(IGPollStickerVoteView)];
}

static NSArray<UIView *> *SPKStoryPollOptionViews(UIView *pollView) {
    if (!SPKStoryPollHasTwoSides(pollView))
        return SPKArrayIvar(pollView, "_optionViews");
    UIView *left = SPKObjectIvar(pollView, "_leftBackgroundView");
    UIView *right = SPKObjectIvar(pollView, "_rightBackgroundView");
    return left && right ? @[ left, right ] : nil;
}

// MARK: - Place of the percentage

// Where the percentage starts, or NAN without one. Calculated, since it appears only after a
// vote.
static CGFloat SPKStoryPollPercentGlyphTop(UIView *optionView, CGRect optionFrame, UIView *targetView) {
    CGFloat top = NAN;
    for (const char *contentIvar : {"_contentView", "_filledContentView"}) {
        UIView *contentView = SPKObjectIvar(optionView, contentIvar);
        if (![contentView isKindOfClass:[UIView class]])
            continue;
        for (const char *labelIvar : {"_percentageLabel", "_percentSymbolLabel"}) {
            UILabel *label = SPKObjectIvar(contentView, labelIvar);
            if (![label isKindOfClass:[UILabel class]] || !label.font)
                continue;
            UIFont *font = label.font;
            // The percentage is centered in the option.
            CGFloat offset = font.ascender - font.capHeight - font.lineHeight / 2.0;
            // The poll can be enlarged.
            CGPoint origin = [label convertPoint:CGPointZero toView:targetView];
            CGPoint unit = [label convertPoint:CGPointMake(0.0, 1.0) toView:targetView];
            CGFloat scale = hypot(unit.x - origin.x, unit.y - origin.y);
            if (scale <= 0.0 || !isfinite(scale))
                scale = 1.0;
            CGFloat candidate = CGRectGetMidY(optionFrame) + offset * scale;
            top = isnan(top) ? candidate : MIN(top, candidate);
        }
        if (!isnan(top))
            break;
    }
    return top;
}

// MARK: - Text

static BOOL SPKStoryPollStickerIsEditing(UIView *view) {
    for (UIResponder *responder = view; responder; responder = responder.nextResponder) {
        NSString *className = NSStringFromClass([responder class]);
        if ([className containsString:@"StoryPostCaptureEditing"] ||
            [className containsString:@"StoryMediaCompositionEditing"] ||
            [className containsString:@"StoryStickerTray"]) {
            return YES;
        }
    }
    return NO;
}

// MARK: - Data

static NSInteger SPKStoryPollTallyCount(id tally) {
    if ([tally respondsToSelector:@selector(integerValue)])
        return [tally integerValue];
    for (NSString *selectorName in @[ @"totalCount", @"count", @"voteCount", @"pollVotersCount" ]) {
        id value = SPKCallMaybe(tally, selectorName) ?: SPKKVCMaybe(tally, selectorName);
        if ([value respondsToSelector:@selector(integerValue)]) {
            return [value integerValue];
        }
    }
    return 0;
}

// The number of votes of each option.
static id SPKStoryPollAuthoritativeSticker(id media, id viewModel) {
    NSArray *storyPolls = SPKCallMaybe(media, @"_private_storyPolls") ?: SPKKVCMaybe(media, @"_private_storyPolls");
    if (![storyPolls isKindOfClass:[NSArray class]] || storyPolls.count == 0) {
        storyPolls = SPKCallMaybe(media, @"storyPolls") ?: SPKKVCMaybe(media, @"storyPolls");
    }
    if (![storyPolls isKindOfClass:[NSArray class]] || storyPolls.count == 0)
        return nil;

    id viewPollValue = SPKCallMaybe(viewModel, @"pollId") ?: SPKKVCMaybe(viewModel, @"pollId");
    NSString *viewPollID = [viewPollValue description];

    for (id storyPoll in storyPolls) {
        id sticker = SPKCallMaybe(storyPoll, @"pollSticker") ?: SPKKVCMaybe(storyPoll, @"pollSticker");
        if (!sticker)
            continue;
        if (viewPollID.length == 0)
            return sticker;
        id stickerPollValue = SPKCallMaybe(sticker, @"pollId") ?: SPKKVCMaybe(sticker, @"pollId");
        NSString *stickerPollID = [stickerPollValue description];
        if ([stickerPollID isEqualToString:viewPollID])
            return sticker;
    }

    id first = storyPolls.firstObject;
    return SPKCallMaybe(first, @"pollSticker") ?: SPKKVCMaybe(first, @"pollSticker");
}

static id SPKFindMediaForPollView(UIView *pollView) {
    // From the story that holds the poll
    UICollectionViewCell *parentCell = nil;
    UIView *current = pollView;
    while (current != nil) {
        if ([current isKindOfClass:[UICollectionViewCell class]]) {
            parentCell = (UICollectionViewCell *)current;
            break;
        }
        current = current.superview;
    }

    if (parentCell) {
        id sectionController = objc_getAssociatedObject(parentCell, &kSPKCellSectionControllerAssocKey);
        if (sectionController) {
            id media = SPKCallMaybe(sectionController, @"currentStoryItem") ?: SPKCallMaybe(sectionController, @"model");
            if (media)
                return media;
        }
    }

    // Else from the screens around it
    for (UIResponder *responder = pollView; responder; responder = responder.nextResponder) {
        for (NSString *selectorName in @[ @"media", @"igMedia", @"storyItem", @"item", @"feedItem" ]) {
            id media = SPKCallMaybe(responder, selectorName) ?: SPKKVCMaybe(responder, selectorName);
            if (media && media != responder)
                return media;
        }
    }

    return nil;
}

static void SPKApplyStoryPollVoteCounts(UIView *pollView, NSArray<UIView *> *optionViews) {
    if (![SPKUtils getBoolPref:@"stories_poll_vote_counts"])
        return;
    if (!pollView.window || SPKStoryPollStickerIsEditing(pollView)) {
        for (UIView *subview in pollView.subviews) {
            if (subview.tag >= 998800 && subview.tag < 998900)
                subview.hidden = YES;
        }
        return;
    }

    id media = SPKFindMediaForPollView(pollView);
    if (!media)
        return;

    id viewModel = nil;
    for (NSString *name in @[ @"pollSticker", @"igapiStickerModel", @"exportModel", @"model" ])
        viewModel = viewModel ?: SPKCallMaybe(pollView, name);
    id model = SPKStoryPollAuthoritativeSticker(media, viewModel) ?: viewModel;

    NSArray *tallies = SPKCallMaybe(model, @"tallies") ?: SPKKVCMaybe(model, @"tallies");
    if (![tallies isKindOfClass:[NSArray class]] || tallies.count == 0) {
        for (UIView *subview in pollView.subviews) {
            if (subview.tag >= 998800 && subview.tag < 998900)
                subview.hidden = YES;
        }
        return;
    }

    NSNumberFormatter *formatter = [[NSNumberFormatter alloc] init];
    formatter.numberStyle = NSNumberFormatterDecimalStyle;

    NSUInteger count = MIN(optionViews.count, tallies.count);
    for (NSUInteger index = 0; index < count; index++) {
        UIView *optionView = optionViews[index];

        NSInteger votes = SPKStoryPollTallyCount(tallies[index]);
        NSString *formattedVotes = [formatter stringFromNumber:@(votes)] ?: [NSString stringWithFormat:@"%td", votes];

        // One badge per option
        NSInteger badgeTag = 998800 + index;
        UIView *existing = [pollView viewWithTag:badgeTag];
        SPKStoryPollVoteBadge *badge = [existing isKindOfClass:[SPKStoryPollVoteBadge class]] ? (SPKStoryPollVoteBadge *)existing : nil;
        if (!badge) {
            [existing removeFromSuperview];
            // A poll is always light, so the badge is always dark.
            UITraitCollection *darkTraits = [UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleDark];
            badge = [[SPKStoryPollVoteBadge alloc]
                initWithFont:[UIFont boldSystemFontOfSize:12]
                   textColor:[[SPKUtils SPKColor_InstagramPrimaryText] resolvedColorWithTraitCollection:darkTraits]
                   pillColor:[[SPKUtils SPKColor_InstagramTertiaryBackground] resolvedColorWithTraitCollection:darkTraits]];
            badge.tag = badgeTag;
            [pollView addSubview:badge];
        }

        badge.hidden = NO;
        badge.label.text = formattedVotes;

        CGSize badgeSize = [badge.label sizeThatFits:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)];
        badgeSize.width = ceil(badgeSize.width) + kSPKPollBadgePaddingHorizontal;
        badgeSize.height = ceil(badgeSize.height) + kSPKPollBadgePaddingVertical;

        // A circle for a single digit
        badgeSize.width = MAX(badgeSize.width, badgeSize.height);

        // In the poll, or the option would cut it.
        CGRect optionFrame = [optionView convertRect:optionView.bounds toView:pollView];

        CGFloat badgeX = CGRectGetMaxX(optionFrame) - badgeSize.width - kSPKPollBadgeMarginRight;
        CGFloat badgeY = CGRectGetMidY(optionFrame) - (badgeSize.height / 2.0) + kSPKPollBadgeCenterYOffset;

        // Moved up when it would cover the percentage.
        CGFloat percentTop = SPKStoryPollPercentGlyphTop(optionView, optionFrame, pollView);
        if (!isnan(percentTop))
            badgeY = MIN(badgeY, percentTop - kSPKPollBadgePercentGap - badgeSize.height);

        // With two sides, the text fills the poll: the badge sits on its top edge.
        if (SPKStoryPollHasTwoSides(pollView)) {
            badgeX = CGRectGetMidX(optionFrame) - badgeSize.width / 2.0;
            badgeY = CGRectGetMinY(optionFrame) - badgeSize.height / 2.0;
        }

        badge.frame = CGRectMake(badgeX, badgeY, badgeSize.width, badgeSize.height);
        // On the inner view, so nothing stays in a screenshot.
        badge.pill.layer.cornerRadius = badgeSize.height / 2.0;

        // The poll can be enlarged, so the text is drawn at its final size, or it would be
        // blurred.
        UIWindow *window = pollView.window;
        CGFloat onScreenScale = 1.0;
        if (window) {
            CGPoint origin = [pollView convertPoint:CGPointZero toView:window];
            CGPoint unit = [pollView convertPoint:CGPointMake(1.0, 0.0) toView:window];
            onScreenScale = hypot(unit.x - origin.x, unit.y - origin.y);
        }
        CGFloat targetContentsScale = UIScreen.mainScreen.scale * MAX(1.0, onScreenScale);
        if (fabs(badge.label.layer.contentsScale - targetContentsScale) > 0.01) {
            badge.label.layer.contentsScale = targetContentsScale;
            [badge.label setNeedsDisplay];
        }

        [pollView bringSubviewToFront:badge];
    }

    // Hides the badges of a poll that had more options.
    for (UIView *subview in pollView.subviews) {
        if (subview.tag >= 998800 + count && subview.tag < 998900) {
            subview.hidden = YES;
        }
    }
}

// MARK: - Hooks

%group SPKStoryPollVoteCountsHooks

// Remembers which story each cell shows.
%hook IGStoryFullscreenSectionController
- (id)cellForItemAtIndex:(NSInteger)index {
    UICollectionViewCell *cell = %orig;
    if (cell)
        objc_setAssociatedObject(cell, &kSPKCellSectionControllerAssocKey, self, OBJC_ASSOCIATION_ASSIGN);
    return cell;
}
%end

%hook IGStorySectionController
- (id)cellForItemAtIndex:(NSInteger)index {
    UICollectionViewCell *cell = %orig;
    if (cell)
        objc_setAssociatedObject(cell, &kSPKCellSectionControllerAssocKey, self, OBJC_ASSOCIATION_ASSIGN);
    return cell;
}
%end

%hook IGPollStickerV2View
- (void)layoutSubviews {
    %orig;
    NSArray *options = SPKStoryPollOptionViews((UIView *)self);
    if (options.count > 0) {
        SPKApplyStoryPollVoteCounts((UIView *)self, options);
        SPKRegisterPollViewWithOverlay((UIView *)self);
    }
}
%end

%hook IGPollStickerVoteView
- (void)layoutSubviews {
    %orig;
    NSArray *options = SPKStoryPollOptionViews((UIView *)self);
    if (options.count > 0) {
        SPKApplyStoryPollVoteCounts((UIView *)self, options);
        SPKRegisterPollViewWithOverlay((UIView *)self);
    }
}
%end

// Instagram writes the results later, so the badges are updated at each layout.
%hook IGStoryFullscreenOverlayView
- (void)layoutSubviews {
    %orig;
    NSHashTable *pollViews = objc_getAssociatedObject(self, &kSPKOverlayPollViewsAssocKey);
    if (pollViews.count == 0)
        return;

    for (UIView *pollView in pollViews.allObjects) {
        if (!pollView.superview)
            continue;
        NSArray *options = SPKStoryPollOptionViews(pollView);
        if (options.count > 0)
            SPKApplyStoryPollVoteCounts(pollView, options);
    }
}
%end

%end

#pragma mark - Entry Point

extern "C" void SPKInstallStoryPollVoteCountsHooksIfEnabled(void) {
    if (![SPKUtils getBoolPref:@"stories_poll_vote_counts"])
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKStoryPollVoteCountsHooks, IGStoryFullscreenSectionController = SPKStoryFullscreenSectionControllerClass());
    });
}
