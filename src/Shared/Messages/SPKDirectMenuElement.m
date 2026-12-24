#import "SPKDirectMenuElement.h"

#import <objc/message.h>
#import <objc/runtime.h>

#import "../../AssetUtils.h"
#import "../../Utils.h"

static const void *kSPKDirectSparkleRowKey = &kSPKDirectSparkleRowKey;

// Set before the first submenu, removed when it worked. Still there at launch, it means that
// the app closed.
static NSString *const kSPKPrismSubmenuProbeKey = @"spk_prism_submenu_probe_pending";
static NSString *const kSPKPrismSubmenuBlockedKey = @"spk_prism_submenu_derived_blocked";

static BOOL sSPKPrismSubmenuShapeKnown = NO;
static uint64_t sSPKPrismSubmenuSubtype = 0;

@implementation SPKDirectMenuAction

+ (instancetype)actionWithTitle:(NSString *)title image:(UIImage *)image handler:(void (^)(void))handler {
    if (title.length == 0 || !handler)
        return nil;
    SPKDirectMenuAction *action = [[SPKDirectMenuAction alloc] init];
    action->_title = [title copy];
    action->_image = image;
    action->_handler = [handler copy];
    return action;
}

@end

static id SPKDirectIvarObject(id object, const char *name) {
    if (!object || !name)
        return nil;
    Ivar ivar = class_getInstanceVariable([object class], name);
    if (!ivar)
        return nil;
    const char *encoding = ivar_getTypeEncoding(ivar);
    if (!encoding || encoding[0] != '@')
        return nil;
    return object_getIvar(object, ivar);
}

// Instagram gives each kind of row a number, found from the order of its values.
static BOOL SPKDirectSubtypeForIvarGroup(Class cls, NSString *group, uint64_t *outSubtype) {
    unsigned int count = 0;
    Ivar *ivars = class_copyIvarList(cls, &count);
    if (!ivars)
        return NO;

    NSMutableArray<NSString *> *groups = [NSMutableArray array];
    for (unsigned int i = 0; i < count; i++) {
        const char *name = ivar_getName(ivars[i]);
        if (!name || name[0] != '_' || strcmp(name, "_subtype") == 0)
            continue;
        NSString *ivarName = @(name + 1);
        NSRange separator = [ivarName rangeOfString:@"_"];
        if (separator.location == NSNotFound)
            continue;
        NSString *ivarGroup = [ivarName substringToIndex:separator.location];
        if (![groups.lastObject isEqualToString:ivarGroup])
            [groups addObject:ivarGroup];
    }
    free(ivars);

    NSUInteger index = [groups indexOfObject:group];
    if (index == NSNotFound)
        return NO;
    if (outSubtype)
        *outSubtype = (uint64_t)index;
    return YES;
}

// One test for each version of Instagram.
static NSString *SPKDirectSubmenuProbeToken(void) {
    return [NSString stringWithFormat:@"%@#4", [SPKUtils IGVersionString] ?: @""];
}

static BOOL SPKDirectSubmenuBlocked(void) {
    static BOOL blocked = NO;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
        NSString *token = SPKDirectSubmenuProbeToken();
        blocked = [[defaults stringForKey:kSPKPrismSubmenuBlockedKey] isEqualToString:token];
        if (blocked || ![[defaults stringForKey:kSPKPrismSubmenuProbeKey] isEqualToString:token])
            return;

        blocked = YES;
        [defaults setObject:token forKey:kSPKPrismSubmenuBlockedKey];
        [defaults removeObjectForKey:kSPKPrismSubmenuProbeKey];
        SPKLog(@"Messages", @"Submenus closed Instagram %@ last time, using plain rows", token);
    });
    return blocked;
}

// After ten seconds, the test is a success.
static void SPKDirectMarkSubmenuProbe(void) {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if ([defaults stringForKey:kSPKPrismSubmenuProbeKey])
        return;
    [defaults setObject:SPKDirectSubmenuProbeToken() forKey:kSPKPrismSubmenuProbeKey];
    [defaults synchronize];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [NSUserDefaults.standardUserDefaults removeObjectForKey:kSPKPrismSubmenuProbeKey];
    });
}

BOOL SPKDirectPrismSubmenuAvailable(void) {
    if (sSPKPrismSubmenuShapeKnown)
        return YES;
    Class elementClass = NSClassFromString(@"IGDSPrismMenuElement");
    if (!elementClass || !class_getInstanceVariable(elementClass, "_subMenu_subMenuItems") || SPKDirectSubmenuBlocked())
        return NO;
    sSPKPrismSubmenuShapeKnown = SPKDirectSubtypeForIvarGroup(elementClass, @"subMenu", &sSPKPrismSubmenuSubtype);
    return sSPKPrismSubmenuShapeKnown;
}

// Checks the kind of the first value.
static BOOL SPKDirectFirstCaseHasPrefix(Class cls, const char *prefix) {
    unsigned int count = 0;
    Ivar *ivars = class_copyIvarList(cls, &count);
    if (!ivars)
        return NO;
    BOOL matches = NO;
    for (unsigned int i = 0; i < count; i++) {
        const char *name = ivar_getName(ivars[i]);
        if (!name || strcmp(name, "_subtype") == 0)
            continue;
        matches = (strncmp(name, prefix, strlen(prefix)) == 0);
        break;
    }
    free(ivars);
    return matches;
}

// The arrow at the end of the row.
static id SPKDirectSubmenuAccessory(void) {
    Class accessoryClass = NSClassFromString(@"IGDSPrismMenuItemAccessory");
    if (!accessoryClass || !SPKDirectFirstCaseHasPrefix(accessoryClass, "_image_")) {
        return nil;
    }

    UIImage *chevron = [SPKAssetUtils instagramIconNamed:@"chevron_right" pointSize:16.0];
    if (!chevron)
        chevron = [UIImage systemImageNamed:@"chevron.right"];
    Ivar subtypeIvar = class_getInstanceVariable(accessoryClass, "_subtype");
    Ivar imageIvar = class_getInstanceVariable(accessoryClass, "_image_image");
    id accessory = [accessoryClass new];
    if (!chevron || !accessory || !subtypeIvar || !imageIvar)
        return nil;

    *(uint64_t *)((uint8_t *)(__bridge void *)accessory + ivar_getOffset(subtypeIvar)) = 0;
    object_setIvar(accessory, imageIvar, chevron);
    return accessory;
}

id SPKDirectPrismSubmenuElement(id templateElement, NSString *title, UIImage *image, NSArray<SPKDirectMenuAction *> *actions) {
    if (!SPKDirectPrismSubmenuAvailable() || !templateElement || title.length == 0 || actions.count == 0)
        return nil;

    Class builderClass = NSClassFromString(@"IGDSPrismMenuItemBuilder");
    if (!builderClass || ![builderClass instancesRespondToSelector:@selector(initWithTitle:)])
        return nil;

    NSMutableArray *items = [NSMutableArray arrayWithCapacity:actions.count];
    for (SPKDirectMenuAction *action in actions) {
        id item = SPKDirectPrismMenuElement(templateElement, action.title, action.image, action.handler);
        if (!item) {
            return nil;
        }
        [items addObject:item];
    }

    // A title and an icon.
    id builder = ((id (*)(id, SEL, id))objc_msgSend)([builderClass alloc], @selector(initWithTitle:), title);
    if (image && [builderClass instancesRespondToSelector:@selector(withImage:)])
        builder = ((id (*)(id, SEL, id))objc_msgSend)(builder, @selector(withImage:), image);
    id accessory = [builderClass instancesRespondToSelector:@selector(withAccessory:)] ? SPKDirectSubmenuAccessory() : nil;
    if (accessory)
        builder = ((id (*)(id, SEL, id))objc_msgSend)(builder, @selector(withAccessory:), accessory);
    id parentItem = ((id (*)(id, SEL))objc_msgSend)(builder, @selector(build));
    if (!parentItem)
        return nil;

    Class elementClass = [templateElement class];
    Ivar subtypeIvar = class_getInstanceVariable(elementClass, "_subtype");
    Ivar parentIvar = class_getInstanceVariable(elementClass, "_subMenu_menuItem");
    Ivar itemsIvar = class_getInstanceVariable(elementClass, "_subMenu_subMenuItems");
    Ivar isHeaderIvar = class_getInstanceVariable(elementClass, "_subMenu_isHeader");
    id element = [elementClass new];
    if (!element || !subtypeIvar || !parentIvar || !itemsIvar)
        return nil;

    *(uint64_t *)((uint8_t *)(__bridge void *)element + ivar_getOffset(subtypeIvar)) = sSPKPrismSubmenuSubtype;
    object_setIvar(element, parentIvar, parentItem);
    object_setIvar(element, itemsIvar, [items copy]);
    SPKDirectMarkSubmenuProbe();
    if (isHeaderIvar)
        *(bool *)((uint8_t *)(__bridge void *)element + ivar_getOffset(isHeaderIvar)) = false;
    objc_setAssociatedObject(element, kSPKDirectSparkleRowKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return element;
}

BOOL SPKDirectMenuContainsSparkleSubmenu(NSArray *elements) {
    if (![elements isKindOfClass:NSArray.class])
        return NO;
    for (id element in elements) {
        if (!objc_getAssociatedObject(element, kSPKDirectSparkleRowKey))
            continue;
        id submenuItems = SPKDirectIvarObject(element, "_subMenu_subMenuItems");
        if ([submenuItems isKindOfClass:NSArray.class] && [(NSArray *)submenuItems count] > 0)
            return YES;
    }
    return NO;
}

id SPKDirectPrismMenuElement(id templateElement, NSString *title, UIImage *image, void (^handler)(void)) {
    return SPKDirectPrismMenuElementWithSubtitle(templateElement, title, nil, image, handler);
}

BOOL SPKDirectMenuContainsSparkleRow(NSArray *elements) {
    if (![elements isKindOfClass:NSArray.class])
        return NO;
    for (id element in elements) {
        if (objc_getAssociatedObject(element, kSPKDirectSparkleRowKey))
            return YES;
    }
    return NO;
}

id SPKDirectPrismMenuElementWithSubtitle(id templateElement,
                                         NSString *title,
                                         NSString *subtitle,
                                         UIImage *image,
                                         void (^handler)(void)) {
    Class builderClass = NSClassFromString(@"IGDSPrismMenuItemBuilder");
    if (!builderClass || !templateElement || title.length == 0 || !handler)
        return nil;

    SEL initSelector = @selector(initWithTitle:);
    SEL imageSelector = @selector(withImage:);
    SEL subtitleSelector = @selector(withSubtitle:);
    SEL handlerSelector = @selector(withHandler:);
    SEL buildSelector = @selector(build);
    if (![builderClass instancesRespondToSelector:initSelector] ||
        ![builderClass instancesRespondToSelector:imageSelector] ||
        ![builderClass instancesRespondToSelector:handlerSelector] ||
        ![builderClass instancesRespondToSelector:buildSelector]) {
        return nil;
    }

    id builder = ((id (*)(id, SEL, id))objc_msgSend)([builderClass alloc], initSelector, title);
    if (image)
        builder = ((id (*)(id, SEL, id))objc_msgSend)(builder, imageSelector, image);
    // The second line is optional.
    BOOL supportsSubtitle = [builderClass instancesRespondToSelector:subtitleSelector];
    if (subtitle.length > 0 && supportsSubtitle)
        builder = ((id (*)(id, SEL, id))objc_msgSend)(builder, subtitleSelector, subtitle);
    builder = ((id (*)(id, SEL, id))objc_msgSend)(builder, handlerSelector, handler);

    id menuItem = ((id (*)(id, SEL))objc_msgSend)(builder, buildSelector);
    if (!menuItem)
        return nil;

    id element = [[templateElement class] new];
    Ivar subtypeIvar = class_getInstanceVariable([templateElement class], "_subtype");
    Ivar itemIvar = class_getInstanceVariable([templateElement class], "_item_menuItem");
    if (!element || !subtypeIvar || !itemIvar)
        return nil;

    ptrdiff_t subtypeOffset = ivar_getOffset(subtypeIvar);
    *(uint64_t *)((uint8_t *)(__bridge void *)element + subtypeOffset) =
        *(uint64_t *)((uint8_t *)(__bridge void *)templateElement + subtypeOffset);
    object_setIvar(element, itemIvar, menuItem);
    objc_setAssociatedObject(element, kSPKDirectSparkleRowKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return element;
}
