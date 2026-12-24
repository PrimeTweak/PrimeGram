#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#import "../../Shared/UI/SPKChrome.h"
#import "../../Utils.h"
#import "CaptureHiding.h"

static const void *kSPKCaptureFieldKey = &kSPKCaptureFieldKey;
static const void *kSPKCaptureCanvasKey = &kSPKCaptureCanvasKey;

const NSInteger kSPKCaptureFollowIndicatorTag = 926003;

// The marks are all in this range, so other views are skipped with a simple comparison.
#define SPK_CAPTURE_TAG_MIN 921341
#define SPK_CAPTURE_TAG_MAX 926003

static inline BOOL SPKCaptureTagMayMatch(NSInteger tag) {
    return tag >= SPK_CAPTURE_TAG_MIN && tag <= SPK_CAPTURE_TAG_MAX;
}

static NSSet<NSNumber *> *SPKCaptureHiddenTags(void) {
    static NSSet<NSNumber *> *tags;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        tags = [NSSet setWithArray:@[
            @921341, @921342, @921343, @921344, @921345,
            @921399, @921400,
            @926001, @926002,
            @(kSPKCaptureFollowIndicatorTag)
        ]];
    });
    return tags;
}

static inline Class SPKChromeButtonClass(void) {
    static Class cls;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        cls = NSClassFromString(@"SPKChromeButton");
    });
    return cls;
}

static UIView *SPKFindCanvasView(UIView *root, int depth) {
    if (!root || depth > 4)
        return nil;
    for (UIView *sub in root.subviews) {
        NSString *cls = NSStringFromClass([sub class]);
        if ([cls containsString:@"CanvasView"] ||
            [cls containsString:@"TextLayoutCanvas"]) {
            return sub;
        }
        UIView *found = SPKFindCanvasView(sub, depth + 1);
        if (found)
            return found;
    }
    return nil;
}

static void SPKEnsureSecureCanvas(UIView *button) {
    if (!button || !button.window)
        return;
    if ([button isKindOfClass:NSClassFromString(@"SPKChromeButton")])
        return;
    if (![SPKUtils getBoolPref:@"interface_hide_ui_on_capture"])
        return;

    // Already protected
    UITextField *field = objc_getAssociatedObject(button, kSPKCaptureFieldKey);
    if (field)
        return;

    // iOS hides the content of a password field from screenshots, so one holds the view's
    // content.
    field = [UITextField new];
    // Marked first, so the Instants screenshot option leaves this field alone.
    SPKChromeMarkSecureFieldOwned(field);
    field.secureTextEntry = YES;
    field.userInteractionEnabled = NO;
    field.backgroundColor = [UIColor clearColor];
    field.borderStyle = UITextBorderStyleNone;
    field.textColor = [UIColor clearColor];
    field.tintColor = [UIColor clearColor];
    field.translatesAutoresizingMaskIntoConstraints = NO;

    // Known before it is added, so the code below recognizes it.
    objc_setAssociatedObject(button, kSPKCaptureFieldKey, field, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    // What the view already contains.
    NSMutableArray<UIView *> *existing = [NSMutableArray array];
    for (UIView *child in button.subviews) {
        if (child != field) {
            [existing addObject:child];
        }
    }

    [button addSubview:field];
    [NSLayoutConstraint activateConstraints:@[
        [field.leadingAnchor constraintEqualToAnchor:button.leadingAnchor],
        [field.trailingAnchor constraintEqualToAnchor:button.trailingAnchor],
        [field.topAnchor constraintEqualToAnchor:button.topAnchor],
        [field.bottomAnchor constraintEqualToAnchor:button.bottomAnchor]
    ]];
    [field setNeedsLayout];
    [field layoutIfNeeded];

    // The part of the field that iOS hides.
    UIView *canvas = SPKFindCanvasView(field, 0);
    if (!canvas) {
        SPKLog(@"General", @"A button stays visible in screenshots (tag %ld)", (long)button.tag);
        [field removeFromSuperview];
        objc_setAssociatedObject(button, kSPKCaptureFieldKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }

    canvas.userInteractionEnabled = YES;
    canvas.clipsToBounds = NO;
    canvas.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [canvas.leadingAnchor constraintEqualToAnchor:field.leadingAnchor],
        [canvas.trailingAnchor constraintEqualToAnchor:field.trailingAnchor],
        [canvas.topAnchor constraintEqualToAnchor:field.topAnchor],
        [canvas.bottomAnchor constraintEqualToAnchor:field.bottomAnchor]
    ]];

    objc_setAssociatedObject(button, kSPKCaptureCanvasKey, canvas, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    // Moves the existing content inside.
    for (UIView *child in existing) {
        [child removeFromSuperview];
        [canvas addSubview:child];
    }
}

%group SPKCaptureHidingHooks

%hook UIView

- (void)didMoveToWindow {
    %orig;
    // Almost every view leaves here.
    if (!SPKCaptureTagMayMatch(self.tag))
        return;
    if (self.window &&
        ![self isKindOfClass:SPKChromeButtonClass()] &&
        [SPKCaptureHiddenTags() containsObject:@(self.tag)]) {
        SPKEnsureSecureCanvas(self);
    }
}

- (void)addSubview:(UIView *)view {
    if (!SPKCaptureTagMayMatch(self.tag)) {
        %orig;
        return;
    }
    if (![self isKindOfClass:SPKChromeButtonClass()] &&
        [SPKCaptureHiddenTags() containsObject:@(self.tag)]) {
        // The field itself is added normally.
        UITextField *secureField = objc_getAssociatedObject(self, kSPKCaptureFieldKey);
        if (view == secureField) {
            %orig;
            return;
        }

        SPKEnsureSecureCanvas(self);

        UIView *canvas = objc_getAssociatedObject(self, kSPKCaptureCanvasKey);
        if (canvas) {
            // Anything else goes inside the field.
            [canvas addSubview:view];
        } else {
            %orig;
        }
    } else {
        %orig;
    }
}

%end

%end

extern "C" void SPKInstallCaptureHidingHooksIfNeeded(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKCaptureHidingHooks);
    });
}
