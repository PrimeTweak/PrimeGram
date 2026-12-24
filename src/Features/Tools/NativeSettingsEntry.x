#import "../../Utils.h"
#import <objc/runtime.h>

// Adds the PrimeGram button and a close button at the top of Instagram's settings.

static const void *kSPKSettingsEntryItemAssocKey = &kSPKSettingsEntryItemAssocKey;
static const void *kSPKSettingsCloseItemAssocKey = &kSPKSettingsCloseItemAssocKey;
static const void *kSPKSettingsCloseTargetAssocKey = &kSPKSettingsCloseTargetAssocKey;

@interface SPKNativeSettingsEntryTarget : NSObject
@property (nonatomic, weak) UIViewController *owner;
+ (instancetype)sharedTarget;
- (void)openSparkleSettings:(id)sender;
@end

@implementation SPKNativeSettingsEntryTarget

+ (instancetype)sharedTarget {
    static SPKNativeSettingsEntryTarget *target;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        target = [SPKNativeSettingsEntryTarget new];
    });
    return target;
}

// Opens from this screen: another one is already open under it.
- (void)openSparkleSettings:(id)sender {
    [SPKUtils showSettingsFromController:self.owner];
}

@end

// One per screen.
@interface SPKNativeSettingsCloseTarget : NSObject
@property (nonatomic, weak) UIViewController *controller;
- (void)close:(id)sender;
@end

@implementation SPKNativeSettingsCloseTarget

// Goes back or closes, depending on how the settings were opened.
- (void)close:(id)sender {
    UIViewController *controller = self.controller;
    UINavigationController *navigation = controller.navigationController;
    UIViewController *stacked = controller;
    while (stacked.parentViewController && stacked.parentViewController != navigation)
        stacked = stacked.parentViewController;

    NSUInteger index = navigation ? [navigation.viewControllers indexOfObject:stacked] : NSNotFound;
    if (index != NSNotFound && index > 0) {
        [navigation popToViewController:navigation.viewControllers[index - 1] animated:YES];
        return;
    }
    [controller dismissViewControllerAnimated:YES completion:nil];
}

@end

// Recognized by the class or the title.
static BOOL SPKIsNativeSettingsController(UIViewController *controller) {
    if (!controller)
        return NO;
    const char *name = class_getName(object_getClass(controller));
    if (name && strstr(name, "IGSettingsHostingController"))
        return YES;
    return [controller.title isEqualToString:@"Settings and activity"];
}

// Instagram's own button cannot be changed, so it is replaced by a close button.
static void SPKArrangeSettingsBar(UIViewController *controller, UIBarButtonItem *entry) {
    UIColor *ink = [SPKUtils SPKColor_InstagramPrimaryText];
    controller.navigationController.navigationBar.tintColor = ink;
    entry.tintColor = ink;

    UIBarButtonItem *close = objc_getAssociatedObject(controller, kSPKSettingsCloseItemAssocKey);
    if (!close) {
        SPKNativeSettingsCloseTarget *target = [SPKNativeSettingsCloseTarget new];
        target.controller = controller;
        objc_setAssociatedObject(controller, kSPKSettingsCloseTargetAssocKey, target, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

        UIImage *mark =
            [UIImage systemImageNamed:@"xmark"
                    withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:16.0
                                                                                      weight:UIImageSymbolWeightSemibold]];
        close = [[UIBarButtonItem alloc] initWithImage:mark
                                                 style:UIBarButtonItemStylePlain
                                                target:target
                                                action:@selector(close:)];
        close.accessibilityLabel = @"Close";
        objc_setAssociatedObject(controller, kSPKSettingsCloseItemAssocKey, close, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    close.tintColor = ink;

    controller.navigationItem.leftBarButtonItems = @[ close ];
    controller.navigationItem.rightBarButtonItems = @[ entry ];
}

// Each time, since Instagram puts its own button back.
static void SPKSeatSettingsEntryItem(UIViewController *controller) {
    if (!SPKIsNativeSettingsController(controller))
        return;

    UIBarButtonItem *entry = objc_getAssociatedObject(controller, kSPKSettingsEntryItemAssocKey);
    if (!entry) {
        UIImage *icon =
            [UIImage systemImageNamed:@"sparkles"
                    withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:18.0
                                                                                      weight:UIImageSymbolWeightRegular]];
        entry = [[UIBarButtonItem alloc] initWithImage:icon
                                                 style:UIBarButtonItemStylePlain
                                                target:[SPKNativeSettingsEntryTarget sharedTarget]
                                                action:@selector(openSparkleSettings:)];
        entry.accessibilityLabel = @"PrimeGram";
        objc_setAssociatedObject(controller, kSPKSettingsEntryItemAssocKey, entry, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    [SPKNativeSettingsEntryTarget sharedTarget].owner = controller;
    SPKArrangeSettingsBar(controller, entry);
}

%group SPKNativeSettingsEntryHooks

%hook UIViewController

// Before the screen shows, so Instagram's button never flashes.
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    SPKSeatSettingsEntryItem(self);
}

// Once more after it, for the same reason.
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    SPKSeatSettingsEntryItem(self);
}

%end

%end

void SPKInstallNativeSettingsEntryHooksIfNeeded(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKNativeSettingsEntryHooks);
    });
}
