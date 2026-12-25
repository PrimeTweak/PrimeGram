#import "SPKSheet.h"

#import <objc/runtime.h>

#import "../../Utils.h"

// Applies what happens in the sheet, for as long as it is open.
@interface SPKSheetHandler : NSObject <SPKSettingsPanelDelegate>
@property (nonatomic, weak) SPKSettingsPanelViewController *panel;
@end

@implementation SPKSheetHandler

- (void)settingsDidChange {
    [self.panel refresh];
}

- (void)panel:(SPKSettingsPanelViewController *)panel setSwitchRow:(SPKSetting *)row on:(BOOL)on {
    row.switchChangeHandler(on);
    [panel refresh];
}

- (void)panel:(SPKSettingsPanelViewController *)panel pickCommand:(UICommand *)command ofRow:(SPKSetting *)row {
    row.menuChangeHandler(command.propertyList[@"value"]);
    [panel refresh];
}

- (void)panel:(SPKSettingsPanelViewController *)panel setStepperRow:(SPKSetting *)row value:(double)value {
    SPKPreferenceSetObject(@(value), row.defaultsKey);
    [panel refresh];
}

- (void)panel:(SPKSettingsPanelViewController *)panel setText:(NSString *)text ofRow:(SPKSetting *)row {
    row.textChangeHandler(text);
    [panel refresh];
}

- (void)panel:(SPKSettingsPanelViewController *)panel openRow:(SPKSetting *)row {
    row.action();
    [panel refresh];
}

- (void)panelDidClose:(SPKSettingsPanelViewController *)panel {
}

@end

SPKSettingsPanelViewController *SPKPresentSheet(UIViewController *controller, NSString *title, NSString *help, NSArray<NSDictionary *> * (^sections)(void)) {
    SPKSettingsPanelViewController *panel = [[SPKSettingsPanelViewController alloc] initWithTitle:title sections:sections];
    if (help.length > 0) {
        panel.explainedRow = [SPKSetting staticCellWithTitle:@"" subtitle:@"" icon:nil];
        panel.explainedRow.helpText = help;
    }
    // The panel does not keep its delegate.
    SPKSheetHandler *handler = [SPKSheetHandler new];
    handler.panel = panel;
    [[NSNotificationCenter defaultCenter] addObserver:handler selector:@selector(settingsDidChange) name:SPKSettingAccessoryTextDidChangeNotification object:nil];
    objc_setAssociatedObject(panel, @selector(delegate), handler, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    panel.delegate = handler;
    [panel presentFromViewController:controller];
    return panel;
}

SPKSetting *SPKSheetAction(NSString *title, UIImage *icon, void (^action)(void)) {
    SPKSetting *row = [SPKSetting buttonCellWithTitle:title subtitle:nil icon:icon action:action];
    row.userInfo = @{ @"hidesDisclosure" : @YES };
    return row;
}

SPKSetting *SPKSheetChoice(NSString *title, NSArray<NSArray<NSString *> *> *answers, NSString *picked, void (^change)(NSString *value)) {
    NSMutableArray<UICommand *> *commands = [NSMutableArray array];
    for (NSArray<NSString *> *answer in answers)
        [commands addObject:SPKChoiceCommand(answer[0], nil, @"", answer[1], NO)];

    __block NSString *current = picked;
    SPKSetting *row = [SPKSetting menuCellWithTitle:title icon:nil menu:[UIMenu menuWithChildren:commands]];
    row.closesPanel = YES;
    row.menuValueProvider = ^NSString * {
        return current;
    };
    row.menuChangeHandler = ^(NSString *value) {
        current = value;
        change(value);
    };
    return row;
}

void SPKPresentActionSheet(UIViewController *controller, NSString *title, NSArray<SPKSetting *> *actions) {
    BOOL hasIcons = actions.firstObject.icon != nil;
    SPKPresentSheet(controller, title, nil, ^NSArray<NSDictionary *> * {
        return @[ hasIcons ? SPKPanelIconRows(actions) : SPKTopicSection(@"", actions, nil) ];
    });
}
