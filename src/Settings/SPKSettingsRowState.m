#import "SPKSettingsRowState.h"

#import "../App/SPKCore.h"
#import "../Utils.h"
#import "SPKPreferenceAvailability.h"

static NSString *const kSPKPanelCirclesKey = @"spk_panelCircles";
static NSString *const kSPKPanelMovableCountKey = @"spk_panelMovableCount";
static NSString *const kSPKPanelMoveKey = @"spk_panelMove";
static NSString *const kSPKPanelIconsKey = @"spk_panelIcons";

BOOL SPKSettingsRowIsHidden(SPKSetting *row) {
    return row.hiddenProvider && row.hiddenProvider();
}

BOOL SPKSettingsRowEnabled(SPKSetting *row) {
    return (row.userInfo[@"enabled"] ? [row.userInfo[@"enabled"] boolValue] : YES) &&
           (!row.enabledProvider || row.enabledProvider()) &&
           SPKPrefIsAvailable(row.defaultsKey);
}

BOOL SPKSettingsSwitchRowIsOn(SPKSetting *row) {
    if (row.type == SPKTableCellGroup) {
        for (SPKSetting *choice in SPKSettingsVisibleRows(row.choices)) {
            if (SPKSettingsSwitchRowIsOn(choice))
                return YES;
        }
        return NO;
    }
    if (row.switchValueProvider)
        return row.switchValueProvider();
    if (!SPKPrefIsAvailable(row.defaultsKey))
        return NO;

    id storedValue = SPKPreferenceObjectForKey(row.defaultsKey);
    NSNumber *defaultValue = row.userInfo[@"defaultValue"];
    BOOL value = storedValue ? [storedValue boolValue] : defaultValue.boolValue;
    return row.invertsSwitchValue ? !value : value;
}

BOOL SPKSettingsSwitchRowIsActive(SPKSetting *row) {
    return SPKPrefIsAvailable(row.defaultsKey) && SPKSettingsSwitchRowIsOn(row) != row.invertsSwitchValue;
}

NSArray<NSString *> *SPKSettingsRowKeys(SPKSetting *row) {
    if (row.pageKeys)
        return row.pageKeys;
    NSString *key = row.defaultsKey.length > 0 ? row.defaultsKey : SPKSettingsMenuCommands(row.baseMenu).firstObject.propertyList[@"defaultsKey"];
    return key.length > 0 ? @[ key ] : @[];
}

BOOL SPKSettingsRowIsChanged(SPKSetting *row) {
    if (row.type == SPKTableCellGroup || row.drivesOthers)
        return NO;
    for (NSString *key in SPKSettingsRowKeys(row)) {
        id value = SPKPreferenceObjectForKey(key), usual = SPKCoreRegisteredDefaults()[key];
        // Without a usual value, off and empty are the same as nothing.
        if (!usual && [value isKindOfClass:[NSNumber class]])
            usual = @NO;
        else if (!usual && [value isKindOfClass:[NSString class]])
            usual = @"";
        if (value && ![value isEqual:usual])
            return YES;
    }
    return NO;
}

UIImage *SPKSettingsRowIcon(SPKSetting *row) {
    return row.iconProvider ? row.iconProvider() : row.icon;
}

#pragma mark - Values

NSArray<UICommand *> *SPKSettingsMenuCommands(UIMenu *menu) {
    NSMutableArray<UICommand *> *commands = [NSMutableArray array];
    for (UIMenuElement *element in menu.children) {
        if ([element isKindOfClass:[UIMenu class]])
            [commands addObjectsFromArray:SPKSettingsMenuCommands((UIMenu *)element)];
        else if ([element isKindOfClass:[UICommand class]])
            [commands addObject:(UICommand *)element];
    }
    return commands;
}

BOOL SPKSettingsCommandIsPicked(SPKSetting *row, UICommand *command) {
    NSString *current = row.menuValueProvider ? row.menuValueProvider()
                                              : [SPKUtils getStringPref:command.propertyList[@"defaultsKey"]];
    return [current isEqualToString:command.propertyList[@"value"]];
}

BOOL SPKSettingsCommandIsAvailable(UICommand *command) {
    return ![command.propertyList[@"value"] isEqualToString:@"max"] || [SPKUtils getBoolPref:@"downloads_fetch_4k_images"];
}

double SPKSettingsStepperRowValue(SPKSetting *row) {
    double value = MIN(row.max, MAX(row.min, [SPKUtils getDoublePref:row.defaultsKey]));
    if (row.step > 0.0)
        value = MIN(row.max, row.min + round((value - row.min) / row.step) * row.step);
    return value;
}

// As many decimals as the step.
static NSString *SPKSettingsStepperRowText(SPKSetting *row) {
    NSNumberFormatter *formatter = [NSNumberFormatter new];
    formatter.numberStyle = NSNumberFormatterDecimalStyle;
    formatter.maximumFractionDigits = [SPKUtils decimalPlacesInDouble:row.step];
    NSString *number = [formatter stringFromNumber:@(SPKSettingsStepperRowValue(row))];
    return [number stringByAppendingString:row.unit ?: @""];
}

NSString *SPKSettingsRowValue(SPKSetting *row) {
    NSString *text = row.accessoryTextProvider ? row.accessoryTextProvider() : row.userInfo[@"accessoryText"];
    if ([text isKindOfClass:[NSString class]])
        return text;
    if (row.type == SPKTableCellStepper)
        return SPKSettingsStepperRowText(row);
    if (row.type != SPKTableCellMenu)
        return nil;
    for (UICommand *command in SPKSettingsMenuCommands(row.baseMenu)) {
        if (SPKSettingsCommandIsPicked(row, command))
            return command.title;
    }
    return nil;
}

#pragma mark - Panel

NSArray<SPKSetting *> *SPKSettingsVisibleRows(NSArray<SPKSetting *> *rows) {
    return [rows ?: @[] filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(SPKSetting *row, __unused NSDictionary *bindings) {
                            return !SPKSettingsRowIsHidden(row);
                        }]];
}

NSDictionary *SPKPanelCircles(NSString *title, NSArray<SPKSetting *> *rows) {
    return @{ @"header" : title, @"rows" : rows, kSPKPanelCirclesKey : @YES };
}

BOOL SPKPanelSectionIsCircles(NSDictionary *section) {
    return [section[kSPKPanelCirclesKey] boolValue];
}

NSDictionary *SPKPanelMovableCircles(NSString *title, NSArray<SPKSetting *> *rows, NSUInteger count, void (^move)(NSUInteger from, NSUInteger to)) {
    NSMutableDictionary *section = [SPKPanelCircles(title, rows) mutableCopy];
    section[kSPKPanelMovableCountKey] = @(count);
    section[kSPKPanelMoveKey] = [move copy];
    return section;
}

NSUInteger SPKPanelMovableCount(NSDictionary *section) {
    return [section[kSPKPanelMovableCountKey] unsignedIntegerValue];
}

void (^SPKPanelMoveHandler(NSDictionary *section))(NSUInteger from, NSUInteger to) {
    return section[kSPKPanelMoveKey];
}

NSDictionary *SPKPanelIconRows(NSArray<SPKSetting *> *rows) {
    return @{ @"header" : @"", @"rows" : rows, kSPKPanelIconsKey : @YES };
}

BOOL SPKPanelSectionShowsIcons(NSDictionary *section) {
    return [section[kSPKPanelIconsKey] boolValue];
}

NSArray<NSDictionary *> *SPKSettingsPanelSections(SPKSetting *row) {
    NSMutableArray<NSDictionary *> *sections = [NSMutableArray array];
    if (row.type == SPKTableCellGroup)
        [sections addObject:SPKPanelCircles(row.choicesTitle, row.choices)];
    else if (row.type == SPKTableCellMenu || row.type == SPKTableCellStepper)
        [sections addObject:@{ @"header" : @"", @"rows" : @[ row ] }];
    if (row.panelSectionsProvider)
        [sections addObjectsFromArray:row.panelSectionsProvider()];
    return sections;
}

BOOL SPKSettingsRowOpensPanel(SPKSetting *row) {
    for (NSDictionary *section in SPKSettingsPanelSections(row)) {
        if (SPKSettingsVisibleRows(section[@"rows"]).count > 0)
            return YES;
    }
    return NO;
}

NSArray<SPKSetting *> *SPKSettingsPanelRows(SPKSetting *row) {
    NSMutableArray<SPKSetting *> *rows = [NSMutableArray array];
    for (NSDictionary *section in SPKSettingsPanelSections(row)) {
        for (SPKSetting *inner in section[@"rows"]) {
            if (inner != row)
                [rows addObject:inner];
        }
    }
    return rows;
}
