// Shows the date of a repost under the name, in the sheet opened from its bubble. Instagram
// already has that date.

#import <objc/runtime.h>

#import "../../InstagramHeaders.h"
#import "../../Utils.h"

static const void *kSPKRepostDateLabelKey = &kSPKRepostDateLabelKey;
static const CGFloat kSPKRepostDateSpacing = 2.0;

static inline BOOL SPKRepostDateEnabled(void) {
    return [SPKUtils getBoolPref:@"reels_show_repost_date"];
}

static id SPKRepostDateIvar(id object, const char *name) {
    if (!object)
        return nil;
    Ivar ivar = class_getInstanceVariable(object_getClass(object), name);
    return ivar ? object_getIvar(object, ivar) : nil;
}

// The sheet that holds this view.
static UIViewController *SPKRepostDateHostController(UIView *view) {
    Class hostClass = NSClassFromString(@"IGDirectReplyToAuthorViewController");
    if (!hostClass)
        return nil;
    for (UIResponder *responder = view.nextResponder; responder; responder = responder.nextResponder) {
        if ([responder isKindOfClass:hostClass])
            return (UIViewController *)responder;
    }
    return nil;
}

static NSDate *SPKRepostDateForTitleView(UIView *titleView) {
    UIViewController *host = SPKRepostDateHostController(titleView);
    id shareContent = SPKRepostDateIvar(host, "_shareContent");
    id repost = SPKRepostDateIvar(shareContent, "_repost_note");
    Class repostClass = NSClassFromString(@"IGRepostModel");
    if (!repost || !repostClass || ![repost isKindOfClass:repostClass])
        return nil;

    id createdAt = nil;
    if ([repost respondsToSelector:@selector(createdAtDate)])
        createdAt = [repost createdAtDate];
    if ([createdAt isKindOfClass:[NSDate class]])
        return createdAt;
    if ([createdAt respondsToSelector:@selector(date)]) {
        id date = [createdAt date];
        if ([date isKindOfClass:[NSDate class]])
            return date;
    }
    return nil;
}

// The time for today, the date and time before, with the year when it is another one.
static NSString *SPKFormattedRepostDate(NSDate *date) {
    NSCalendar *calendar = [NSCalendar currentCalendar];
    NSDate *now = [NSDate date];
    NSString *format = [SPKUtils spk_localizedTimeComponent];
    if (![calendar isDate:date inSameDayAsDate:now]) {
        BOOL sameYear = [calendar component:NSCalendarUnitYear fromDate:date] ==
                        [calendar component:NSCalendarUnitYear fromDate:now];
        format = [NSString stringWithFormat:@"%@ 'at' %@",
                  [SPKUtils spk_localizedDateComponentIncludingYear:!sameYear], format];
    }
    static NSDateFormatter *formatter;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        formatter = [NSDateFormatter new];
    });
    formatter.dateFormat = format;
    return [formatter stringFromDate:date];
}

static UIButton *SPKRepostDateTitleButton(UIView *titleView) {
    UIButton *titleButton = SPKRepostDateIvar(titleView, "_titleButton");
    if (![titleButton isKindOfClass:[UIView class]] || titleButton.hidden || titleButton.superview != titleView)
        return nil;
    return titleButton;
}

static NSString *SPKRepostDateText(UIView *titleView) {
    if (!SPKRepostDateEnabled())
        return nil;
    NSDate *date = SPKRepostDateForTitleView(titleView);
    return date ? SPKFormattedRepostDate(date) : nil;
}

static UILabel *SPKRepostDateLabel(UIView *titleView, UIButton *titleButton, NSString *text) {
    UILabel *label = objc_getAssociatedObject(titleView, kSPKRepostDateLabelKey);
    if (!label) {
        label = [[UILabel alloc] initWithFrame:CGRectZero];
        label.textColor = [UIColor secondaryLabelColor];
        label.numberOfLines = 1;
        label.lineBreakMode = NSLineBreakByTruncatingTail;
        [titleView addSubview:label];
        objc_setAssociatedObject(titleView, kSPKRepostDateLabelKey, label, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    // Smaller than the name.
    UIFont *titleFont = [titleButton respondsToSelector:@selector(titleLabel)] ? titleButton.titleLabel.font : nil;
    CGFloat pointSize = titleFont.pointSize > 0 ? titleFont.pointSize - 1.0 : 13.0;
    label.font = [UIFont systemFontOfSize:pointSize weight:UIFontWeightRegular];
    label.text = text;
    return label;
}

// The height of the new line, space included.
static CGFloat SPKRepostDateLineHeight(UILabel *label) {
    return ceil(label.font.lineHeight) + kSPKRepostDateSpacing;
}

static const void *kSPKRepostDateReservedKey = &kSPKRepostDateReservedKey;
static const void *kSPKRepostDateShiftedFrameKey = &kSPKRepostDateShiftedFrameKey;

static void SPKLayoutRepostDate(UIView *titleView) {
    UILabel *existing = objc_getAssociatedObject(titleView, kSPKRepostDateLabelKey);
    UIButton *titleButton = SPKRepostDateTitleButton(titleView);
    NSString *text = titleButton && !CGRectIsEmpty(titleButton.frame) ? SPKRepostDateText(titleView) : nil;
    if (text.length == 0) {
        existing.hidden = YES;
        return;
    }

    UILabel *label = SPKRepostDateLabel(titleView, titleButton, text);
    label.hidden = NO;
    CGFloat lineHeight = SPKRepostDateLineHeight(label);
    CGRect buttonFrame = titleButton.frame;

    // Moves the rest down by one line. A view already moved is left alone.
    CGFloat nameBottom = CGRectGetMaxY(buttonFrame);
    for (UIView *subview in titleView.subviews) {
        if (subview == label || subview == titleButton || subview.hidden)
            continue;
        if (CGRectGetMinY(subview.frame) < nameBottom - 0.5)
            continue;
        NSValue *shifted = objc_getAssociatedObject(subview, kSPKRepostDateShiftedFrameKey);
        if (shifted && CGRectEqualToRect(shifted.CGRectValue, subview.frame))
            continue;
        subview.frame = CGRectOffset(subview.frame, 0.0, lineHeight);
        objc_setAssociatedObject(subview, kSPKRepostDateShiftedFrameKey, [NSValue valueWithCGRect:subview.frame], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    // Under the text of the name.
    CGFloat x = CGRectGetMinX(buttonFrame);
    UILabel *nameLabel = [titleButton respondsToSelector:@selector(titleLabel)] ? titleButton.titleLabel : nil;
    if (nameLabel && !CGRectIsEmpty(nameLabel.frame))
        x = [titleButton convertRect:nameLabel.frame toView:titleView].origin.x;
    label.frame = CGRectMake(x,
                             nameBottom + kSPKRepostDateSpacing,
                             MAX(0.0, CGRectGetWidth(titleView.bounds) - x),
                             ceil(label.font.lineHeight));

    // The sheet may have been measured too early, so it is measured again.
    if (![objc_getAssociatedObject(titleView, kSPKRepostDateReservedKey) boolValue]) {
        objc_setAssociatedObject(titleView, kSPKRepostDateReservedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [titleView invalidateIntrinsicContentSize];
        [titleView.superview setNeedsLayout];
    }
}

%group SPKRepostDateHooks

%hook IGDirectMessageModalTitleView

- (CGSize)sizeThatFits:(CGSize)size {
    CGSize fitted = %orig;
    UIButton *titleButton = SPKRepostDateTitleButton((UIView *)self);
    NSString *text = titleButton ? SPKRepostDateText((UIView *)self) : nil;
    if (text.length > 0) {
        UILabel *label = SPKRepostDateLabel((UIView *)self, titleButton, text);
        fitted.height += SPKRepostDateLineHeight(label);
        objc_setAssociatedObject(self, kSPKRepostDateReservedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return fitted;
}

- (void)layoutSubviews {
    %orig;
    SPKLayoutRepostDate((UIView *)self);
}

%end

%end

// Always installed, since the option is read each time.
void SPKInstallRepostDateHooksIfEnabled(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKRepostDateHooks);
    });
}
