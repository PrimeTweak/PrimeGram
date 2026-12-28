#import "SPKButtonMenu.h"

#import <objc/runtime.h>

#import "../../Settings/SPKPreferences.h"
#import "../../Settings/SPKSetting.h"
#import "../../Utils.h"
#import "SPKActionMenu.h"

static void SPKRunMenuAction(UIAction *action) {
    if (@available(iOS 16.0, *)) {
        [action performWithSender:nil target:nil];
        return;
    }
    void (^handler)(UIAction *) = [action valueForKey:@"handler"];
    if (handler)
        handler(action);
}

// The groups of an iOS menu become plain rows, and its submenus stay submenus.
static NSArray<SPKActionMenuNode *> *SPKNodesFromMenuElements(NSArray<UIMenuElement *> *elements) {
    NSMutableArray<SPKActionMenuNode *> *nodes = [NSMutableArray array];
    for (UIMenuElement *element in elements) {
        if ([element isKindOfClass:[UIMenu class]]) {
            UIMenu *menu = (UIMenu *)element;
            NSArray<SPKActionMenuNode *> *children = SPKNodesFromMenuElements(menu.children);
            if (menu.options & UIMenuOptionsDisplayInline)
                [nodes addObjectsFromArray:children];
            else
                [nodes addObject:[SPKActionMenuNode branchWithTitle:menu.title image:menu.image children:children]];
        } else if ([element isKindOfClass:[UIAction class]]) {
            UIAction *action = (UIAction *)element;
            BOOL enabled = !(action.attributes & UIMenuElementAttributesDisabled);
            SPKActionMenuNode *node = [SPKActionMenuNode leafWithTitle:action.title image:action.image handler:enabled ? ^{
                SPKRunMenuAction(action);
            } : nil];
            node.checked = action.state == UIMenuElementStateOn;
            [nodes addObject:node];
        }
    }
    return nodes;
}

// Gives the button one menu or the other, and follows the setting.
@interface SPKButtonMenuStyle : NSObject
@property (nonatomic, weak) UIButton *button;
@property (nonatomic, assign) BOOL opensOnTap;
@property (nonatomic, copy) NSArray<UIMenuElement *> * (^elements)(void);
@end

@implementation SPKButtonMenuStyle

- (instancetype)init {
    if ((self = [super init]))
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(apply) name:SPKSettingAccessoryTextDidChangeNotification object:nil];
    return self;
}

- (void)apply {
    UIButton *button = self.button;
    NSArray<UIMenuElement *> * (^elements)(void) = self.elements;
    if ([SPKUtils getBoolPref:kSPKPrefSparkleAppearance]) {
        button.menu = nil;
        button.showsMenuAsPrimaryAction = NO;
        [SPKActionMenu setNodes:^NSArray<SPKActionMenuNode *> * {
            return SPKNodesFromMenuElements(elements());
        }
                       ofButton:button
                     opensOnTap:self.opensOnTap];
        return;
    }
    [SPKActionMenu setNodes:nil ofButton:button opensOnTap:NO];
    UIDeferredMenuElement *deferred = [UIDeferredMenuElement elementWithUncachedProvider:^(void (^completion)(NSArray<UIMenuElement *> *)) {
        completion(elements());
    }];
    button.menu = [UIMenu menuWithChildren:@[ deferred ]];
    button.showsMenuAsPrimaryAction = self.opensOnTap;
}

@end

void SPKSetButtonMenu(UIButton *button, BOOL opensOnTap, NSArray<UIMenuElement *> * (^elements)(void)) {
    if (!button)
        return;
    static char styleKey;
    SPKButtonMenuStyle *style = [SPKButtonMenuStyle new];
    style.button = button;
    style.opensOnTap = opensOnTap;
    style.elements = elements;
    objc_setAssociatedObject(button, &styleKey, style, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [style apply];
}

void SPKOpenMenuNextToView(UIView *view, NSString *title, NSArray<UIAction *> *actions) {
    if ([SPKUtils getBoolPref:kSPKPrefSparkleAppearance]) {
        [SPKActionMenu presentNodes:SPKNodesFromMenuElements(actions) fromView:view];
        return;
    }
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:title message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for (UIAction *action in actions) {
        [sheet addAction:[UIAlertAction actionWithTitle:action.title
                                                  style:UIAlertActionStyleDefault
                                                handler:^(__unused UIAlertAction *row) {
                                                    SPKRunMenuAction(action);
                                                }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    // An iPad needs to know where the sheet comes from.
    sheet.popoverPresentationController.sourceView = view;
    [topMostController() presentViewController:sheet animated:YES completion:nil];
}
