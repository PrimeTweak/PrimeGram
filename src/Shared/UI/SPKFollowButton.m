#import "SPKFollowButton.h"

#import "../../InstagramHeaders.h"
#import "../../Utils.h"

#import <objc/runtime.h>

// Instagram's numbers: 0 none, 1 loading, 2 follow, 3 following, 4 requested, 5 not found, 6
// follow back, 7 unblock.
static long long const kSPKNativeStateLoading = 1;
static long long const kSPKNativeStateNotFollowing = 2;
static long long const kSPKNativeStateFollowing = 3;
static long long const kSPKNativeStateRequested = 4;
static long long const kSPKNativeStateFollowBack = 6;

static CGFloat const kSPKFollowButtonMinimumWidth = 88.0;
static CGFloat const kSPKFollowButtonHeight = 32.0;
static CGFloat const kSPKFollowButtonCornerRadius = 8.0;

static const void *kSPKFollowButtonIsNativeKey = &kSPKFollowButtonIsNativeKey;
static const void *kSPKFollowButtonStateKey = &kSPKFollowButtonStateKey;

// MARK: - Similar button

/// Used when Instagram's own is missing.
@interface SPKFollowButtonFallback : UIButton
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@end

@implementation SPKFollowButtonFallback

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.titleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightBold];
        self.layer.cornerRadius = kSPKFollowButtonCornerRadius;
        self.clipsToBounds = YES;

        _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        _spinner.hidesWhenStopped = YES;
        _spinner.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_spinner];

        [NSLayoutConstraint activateConstraints:@[
            [_spinner.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
            [_spinner.centerYAnchor constraintEqualToAnchor:self.centerYAnchor]
        ]];
    }
    return self;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    // Darkens while pressed.
    self.alpha = highlighted ? 0.6 : 1.0;
}

- (CGSize)intrinsicContentSize {
    // The same size as Instagram's.
    CGSize size = [super intrinsicContentSize];
    size.width = MAX(size.width + 28.0, kSPKFollowButtonMinimumWidth);
    size.height = MAX(size.height + 12.0, kSPKFollowButtonHeight);
    return size;
}

@end

// MARK: - Finding it

static Class SPKNativeFollowButtonClass(void) {
    static Class buttonClass;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        Class candidate = SPKResolveIGClass(@"IGFollowButton.IGFollowButton");
        if ([candidate instancesRespondToSelector:@selector(setViewConfiguration:)])
            buttonClass = candidate;
    });
    return buttonClass;
}

static id SPKNativeFollowButtonConfiguration(void) {
    Class configurationClass = NSClassFromString(@"IGFollowButtonViewConfiguration");
    if (![configurationClass respondsToSelector:@selector(defaultButtonConfiguration)])
        return nil;
    @try {
        return [configurationClass defaultButtonConfiguration];
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

// MARK: - States

static long long SPKNativeStateForState(SPKFollowButtonState state) {
    switch (state) {
        case SPKFollowButtonStateFollowing:
            return kSPKNativeStateFollowing;
        case SPKFollowButtonStateRequested:
            return kSPKNativeStateRequested;
        case SPKFollowButtonStateFollowBack:
            return kSPKNativeStateFollowBack;
        case SPKFollowButtonStateNotFollowing:
            break;
    }
    return kSPKNativeStateNotFollowing;
}

static NSString *SPKFallbackTitleForState(SPKFollowButtonState state) {
    switch (state) {
        case SPKFollowButtonStateFollowing:
            return @"Following";
        case SPKFollowButtonStateRequested:
            return @"Requested";
        case SPKFollowButtonStateFollowBack:
            return @"Follow back";
        case SPKFollowButtonStateNotFollowing:
            break;
    }
    return @"Follow";
}

// MARK: - Use

@implementation SPKFollowButton

+ (UIControl *)button {
    Class buttonClass = SPKNativeFollowButtonClass();
    id configuration = buttonClass ? SPKNativeFollowButtonConfiguration() : nil;

    if (buttonClass && configuration) {
        UIControl *native = nil;
        @try {
            native = (UIControl *)[(id<SPKIGFollowButtonConforming>)[buttonClass alloc] initWithViewConfiguration:configuration];
        } @catch (__unused NSException *exception) {
            native = nil;
        }

        if ([native isKindOfClass:UIControl.class]) {
            native.translatesAutoresizingMaskIntoConstraints = NO;
            id<SPKIGFollowButtonConforming> conforming = (id<SPKIGFollowButtonConforming>)native;
            if ([native respondsToSelector:@selector(setMinimumWidth:)])
                conforming.minimumWidth = kSPKFollowButtonMinimumWidth;
            objc_setAssociatedObject(native, kSPKFollowButtonIsNativeKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            return native;
        }
    }

    SPKFollowButtonFallback *fallback = [[SPKFollowButtonFallback alloc] initWithFrame:CGRectZero];
    fallback.translatesAutoresizingMaskIntoConstraints = NO;
    return fallback;
}

+ (BOOL)isNativeButton:(UIControl *)button {
    return [objc_getAssociatedObject(button, kSPKFollowButtonIsNativeKey) boolValue];
}

+ (void)applyState:(SPKFollowButtonState)state toButton:(UIControl *)button {
    if (!button)
        return;

    objc_setAssociatedObject(button, kSPKFollowButtonStateKey, @(state), OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    if ([self isNativeButton:button]) {
        id<SPKIGFollowButtonConforming> native = (id<SPKIGFollowButtonConforming>)button;
        native.buttonState = SPKNativeStateForState(state);
        return;
    }

    if (![button isKindOfClass:SPKFollowButtonFallback.class])
        return;
    SPKFollowButtonFallback *fallback = (SPKFollowButtonFallback *)button;

    // Gray once followed or requested.
    BOOL prominent = (state == SPKFollowButtonStateNotFollowing || state == SPKFollowButtonStateFollowBack);
    [fallback setTitle:SPKFallbackTitleForState(state) forState:UIControlStateNormal];
    [fallback setTitleColor:prominent ? UIColor.whiteColor : [SPKUtils SPKColor_InstagramPrimaryText]
                  forState:UIControlStateNormal];
    fallback.backgroundColor = prominent ? ([SPKUtils SPKColor_InstagramBlue] ?: UIColor.systemBlueColor)
                                         : [SPKUtils SPKColor_InstagramSecondaryBackground];
    fallback.layer.borderWidth = 0.0;
    [fallback invalidateIntrinsicContentSize];
}

+ (SPKFollowButtonState)stateForFriendshipStatus:(NSDictionary *)status {
    if (![status isKindOfClass:NSDictionary.class])
        return SPKFollowButtonStateNotFollowing;
    if ([status[@"following"] boolValue])
        return SPKFollowButtonStateFollowing;
    if ([status[@"outgoing_request"] boolValue])
        return SPKFollowButtonStateRequested;
    if ([status[@"followed_by"] boolValue])
        return SPKFollowButtonStateFollowBack;
    return SPKFollowButtonStateNotFollowing;
}

+ (BOOL)tapUnfollowsFromState:(SPKFollowButtonState)state {
    return state == SPKFollowButtonStateFollowing || state == SPKFollowButtonStateRequested;
}

+ (void)setLoading:(BOOL)loading forButton:(UIControl *)button {
    if (!button)
        return;

    button.userInteractionEnabled = !loading;

    if (!loading) {
        // Shows the previous state again.
        if ([button isKindOfClass:SPKFollowButtonFallback.class])
            [((SPKFollowButtonFallback *)button).spinner stopAnimating];
        NSNumber *resting = objc_getAssociatedObject(button, kSPKFollowButtonStateKey);
        [self applyState:(SPKFollowButtonState)resting.integerValue toButton:button];
        return;
    }

    if ([self isNativeButton:button]) {
        // Instagram has a state for this.
        ((id<SPKIGFollowButtonConforming>)button).buttonState = kSPKNativeStateLoading;
        return;
    }

    if (![button isKindOfClass:SPKFollowButtonFallback.class])
        return;
    SPKFollowButtonFallback *fallback = (SPKFollowButtonFallback *)button;
    [fallback setTitle:@"" forState:UIControlStateNormal];
    [fallback.spinner startAnimating];
}

@end
