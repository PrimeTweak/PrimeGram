#import "SPKSettingsSearch.h"

#import "SPKPreferenceAvailability.h"
#import "SPKSettingsHelpSheetViewController.h"
#import "SPKSettingsRowState.h"
#import "SPKSettingsViewController.h"
#import "SPKTopicSettingsSupport.h"
#import "TweakSettings.h"

static NSString *const kSPKRecentSettingsKey = @"app_recent_settings";
static NSUInteger const kSPKRecentSettingsShown = 5;
// More are kept, since a setting can be hidden for now.
static NSUInteger const kSPKRecentSettingsKept = 12;

#pragma mark - Matching

NSString *SPKSettingsNormalizedQuery(NSString *query) {
    return [[query ?: @"" stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] localizedLowercaseString];
}

// A hidden row is found when it says what to turn on and the phone supports it.
BOOL SPKSettingsRowIsSearchable(SPKSetting *row) {
    if (row.unlisted)
        return NO;
    if (!SPKSettingsRowIsHidden(row))
        return YES;
    return row.requirementText.length > 0 && SPKPrefIsAvailable(row.defaultsKey);
}

NSArray<NSString *> *SPKSettingsSearchTokens(NSString *query) {
    NSString *normalized = SPKSettingsNormalizedQuery(query);
    if (normalized.length == 0)
        return @[];

    NSMutableArray<NSString *> *tokens = [NSMutableArray array];
    NSCharacterSet *separators = [[NSCharacterSet alphanumericCharacterSet] invertedSet];
    for (NSString *token in [normalized componentsSeparatedByCharactersInSet:separators]) {
        if (token.length > 0) {
            [tokens addObject:token];
        }
    }
    return tokens;
}

static void SPKSettingsAppendSearchString(NSMutableArray<NSString *> *strings, id value) {
    if ([value isKindOfClass:[NSString class]] && [value length] > 0) {
        [strings addObject:value];
    } else if ([value respondsToSelector:@selector(stringValue)]) {
        NSString *stringValue = [value stringValue];
        if (stringValue.length > 0)
            [strings addObject:stringValue];
    }
}

static void SPKSettingsCollectMenuSearchStrings(UIMenu *menu, NSMutableArray<NSString *> *strings) {
    if (![menu isKindOfClass:[UIMenu class]])
        return;
    SPKSettingsAppendSearchString(strings, menu.title);

    for (UIMenuElement *element in menu.children ?: @[]) {
        if ([element isKindOfClass:[UIMenu class]]) {
            SPKSettingsCollectMenuSearchStrings((UIMenu *)element, strings);
            continue;
        }

        SPKSettingsAppendSearchString(strings, element.title);
        if ([element isKindOfClass:[UICommand class]]) {
            NSDictionary *propertyList = ((UICommand *)element).propertyList;
            SPKSettingsAppendSearchString(strings, propertyList[@"defaultsKey"]);
            SPKSettingsAppendSearchString(strings, propertyList[@"value"]);
            SPKSettingsAppendSearchString(strings, propertyList[@"iconName"]);
        }
    }
}

static NSString *SPKSettingsRowSearchHaystack(SPKSetting *row, NSString *path, NSString *sectionTitle, NSString *sectionHelp) {
    NSMutableArray<NSString *> *strings = [NSMutableArray array];
    SPKSettingsAppendSearchString(strings, row.title);
    SPKSettingsAppendSearchString(strings, row.subtitle);
    SPKSettingsAppendSearchString(strings, row.helpText);
    SPKSettingsAppendSearchString(strings, row.defaultsKey);
    SPKSettingsAppendSearchString(strings, row.placeholder);
    SPKSettingsAppendSearchString(strings, row.searchKeywords);
    SPKSettingsAppendSearchString(strings, path);
    SPKSettingsAppendSearchString(strings, sectionTitle);
    SPKSettingsAppendSearchString(strings, sectionHelp);

    NSString *accessoryText = [row.userInfo[@"accessoryText"] isKindOfClass:[NSString class]] ? row.userInfo[@"accessoryText"] : nil;
    SPKSettingsAppendSearchString(strings, accessoryText);
    SPKSettingsCollectMenuSearchStrings(row.baseMenu, strings);
    return SPKSettingsNormalizedQuery([strings componentsJoinedByString:@" "]);
}

BOOL SPKSettingsRowMatchesTokens(SPKSetting *row, NSArray<NSString *> *tokens, NSString *path, NSString *sectionTitle, NSString *sectionHelp) {
    if (![row isKindOfClass:[SPKSetting class]])
        return NO;
    if (tokens.count == 0)
        return YES;

    NSString *haystack = SPKSettingsRowSearchHaystack(row, path, sectionTitle, sectionHelp);
    for (NSString *token in tokens) {
        if ([haystack rangeOfString:token].location == NSNotFound) {
            return NO;
        }
    }
    return YES;
}

static NSArray<NSString *> *SPKSettingsPathComponentsByAppending(NSArray<NSString *> *components, NSString *component) {
    if (component.length == 0)
        return components ?: @[];
    NSMutableArray<NSString *> *result = [NSMutableArray arrayWithArray:components ?: @[]];
    [result addObject:component];
    return [result copy];
}

NSString *SPKSettingsBreadcrumbText(NSArray<NSString *> *components) {
    return [components componentsJoinedByString:@" \u203a "];
}

#pragma mark - Rows of every page

typedef void (^SPKSettingsRowVisitor)(SPKSetting *row, NSArray<NSString *> *path, NSDictionary *section);

// Every row that can be listed, page after page, with the titles that lead to it.
static void SPKSettingsVisitRows(NSArray *sections, NSArray<NSString *> *path, SPKSettingsRowVisitor visit) {
    for (NSDictionary *section in sections) {
        NSArray<NSString *> *sectionPath = SPKSettingsPathComponentsByAppending(path, section[@"header"]);
        for (SPKSetting *row in section[@"rows"]) {
            if (![row isKindOfClass:[SPKSetting class]] || !SPKSettingsRowIsSearchable(row))
                continue;
            NSArray<NSString *> *rowPath = SPKSettingsPathComponentsByAppending(path, row.title);
            visit(row, sectionPath.count > 0 ? sectionPath : rowPath, section);

            NSArray *childSections = row.navSections.count > 0 ? row.navSections : (row.searchSectionsProvider ? row.searchSectionsProvider() : nil);
            NSArray<SPKSetting *> *panelRows = SPKSettingsPanelRows(row);
            if (childSections.count == 0 && panelRows.count > 0)
                childSections = @[ @{ @"rows" : panelRows } ];
            if (childSections.count > 0)
                SPKSettingsVisitRows(childSections, rowPath, visit);
        }
    }
}

// The rows that match, under the path that leads to them.
static NSMutableArray *SPKSettingsSectionsByPath(NSArray *sections, BOOL (^matches)(SPKSetting *row, NSArray<NSString *> *path, NSDictionary *section)) {
    NSMutableArray<NSMutableDictionary *> *found = [NSMutableArray array];
    NSMutableDictionary<NSString *, NSMutableArray<SPKSetting *> *> *rowsByPath = [NSMutableDictionary dictionary];
    SPKSettingsVisitRows(sections, @[], ^(SPKSetting *row, NSArray<NSString *> *path, NSDictionary *section) {
        if (!matches(row, path, section))
            return;
        NSString *title = SPKSettingsBreadcrumbText(path);
        if (!rowsByPath[title]) {
            rowsByPath[title] = [NSMutableArray array];
            [found addObject:[@{ @"header" : title, @"breadcrumbComponents" : path, @"rows" : rowsByPath[title] } mutableCopy]];
        }
        [rowsByPath[title] addObject:row];
    });
    return found;
}

NSMutableArray *SPKSettingsSearchSections(NSArray *sections, NSString *query) {
    NSArray<NSString *> *tokens = SPKSettingsSearchTokens(query);
    return SPKSettingsSectionsByPath(sections, ^BOOL(SPKSetting *row, NSArray<NSString *> *path, NSDictionary *section) {
        return SPKSettingsRowMatchesTokens(row, tokens, SPKSettingsBreadcrumbText(path), section[@"header"], section[SPKTopicSectionHelpKey]);
    });
}

#pragma mark - Before anything is typed

// The same setting can be on two pages, so it is known by its name and by what it saves.
static NSString *SPKSettingsRowName(SPKSetting *row) {
    return [NSString stringWithFormat:@"%@|%@", row.title, SPKSettingsRowKeys(row).firstObject ?: @""];
}

void SPKSettingsNoteRecentChange(SPKSetting *row) {
    if (row.unlisted)
        return;
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSMutableArray<NSString *> *names = [NSMutableArray arrayWithArray:[defaults arrayForKey:kSPKRecentSettingsKey]];
    NSString *name = SPKSettingsRowName(row);
    [names removeObject:name];
    [names insertObject:name atIndex:0];
    if (names.count > kSPKRecentSettingsKept)
        [names removeLastObject];
    [defaults setObject:names forKey:kSPKRecentSettingsKey];
}

static NSArray<SPKSetting *> *SPKSettingsRecentRows(NSArray *pages) {
    NSArray<NSString *> *names = [NSUserDefaults.standardUserDefaults arrayForKey:kSPKRecentSettingsKey];
    NSMutableDictionary<NSString *, SPKSetting *> *found = [NSMutableDictionary dictionary];
    if (names.count > 0) {
        SPKSettingsVisitRows(pages, @[], ^(SPKSetting *row, NSArray<NSString *> *path, __unused NSDictionary *section) {
            NSString *name = SPKSettingsRowName(row);
            if (SPKSettingsRowIsHidden(row) || found[name] || ![names containsObject:name])
                return;
            // Away from its page, it says where it comes from.
            row.subtitle = SPKSettingsBreadcrumbText(path);
            found[name] = row;
        });
    }
    NSMutableArray<SPKSetting *> *rows = [NSMutableArray array];
    for (NSString *name in names) {
        if (found[name] && rows.count < kSPKRecentSettingsShown)
            [rows addObject:found[name]];
    }
    return rows;
}

static NSArray *SPKSettingsChangedSections(NSArray *pages) {
    NSMutableSet<NSString *> *names = [NSMutableSet set];
    return SPKSettingsSectionsByPath(pages, ^BOOL(SPKSetting *row, __unused NSArray<NSString *> *path, __unused NSDictionary *section) {
        NSString *name = SPKSettingsRowName(row);
        if (SPKSettingsRowIsHidden(row) || [names containsObject:name] || !SPKSettingsRowIsChanged(row))
            return NO;
        [names addObject:name];
        return YES;
    });
}

static NSArray<SPKSetting *> *SPKSettingsHoldRows(NSArray *pages) {
    NSMutableDictionary<NSString *, SPKSetting *> *found = [NSMutableDictionary dictionary];
    NSMutableArray<SPKSetting *> *rows = [NSMutableArray array];
    SPKSettingsVisitRows(pages, @[], ^(SPKSetting *row, __unused NSArray<NSString *> *path, __unused NSDictionary *section) {
        NSString *name = SPKSettingsRowName(row);
        if (!row.holdPlace || SPKSettingsRowIsHidden(row) || found[name])
            return;
        row.subtitle = row.holdPlace;
        found[name] = row;
        [rows addObject:row];
    });
    return rows;
}

static SPKSetting *SPKSettingsListRow(NSString *title, UIImage *icon, NSUInteger (^count)(void), NSArray * (^sections)(void)) {
    SPKSetting *row = [SPKSetting navigationCellWithTitle:title subtitle:nil icon:icon viewController:nil];
    row.accessoryTextProvider = ^NSString * {
        return [NSString stringWithFormat:@"%lu", (unsigned long)count()];
    };
    row.navViewControllerProvider = ^UIViewController * {
        return [[SPKSettingsViewController alloc] initWithTitle:title sections:sections()];
    };
    return row;
}

NSArray *SPKSettingsSearchStartSections(void) {
    // Built apart from the page, since these rows get a second line.
    NSArray *pages = [SPKTweakSettings sections];
    NSMutableArray *sections = [NSMutableArray array];
    NSArray<SPKSetting *> *recent = SPKSettingsRecentRows(pages);
    if (recent.count > 0)
        [sections addObject:SPKTopicSection(@"Recent", recent, nil)];

    SPKSetting *changes = SPKSettingsListRow(@"What you changed", SPKSettingsSystemIcon(@"slider.horizontal.3", SPKSettingsCellIconPointSize, UIImageSymbolWeightRegular), ^NSUInteger {
        NSUInteger count = 0;
        for (NSDictionary *section in SPKSettingsChangedSections(pages))
            count += [section[@"rows"] count];
        return count;
    }, ^NSArray * {
        return SPKSettingsChangedSections([SPKTweakSettings sections]);
    });
    SPKSetting *holds = SPKSettingsListRow(@"Hold gestures", SPKSettingsIcon(@"hand"), ^NSUInteger {
        return SPKSettingsHoldRows(pages).count;
    }, ^NSArray * {
        return @[ SPKTopicSection(@"", SPKSettingsHoldRows([SPKTweakSettings sections]), nil) ];
    });
    [sections addObject:SPKTopicSection(@"", @[ changes, holds ], nil)];
    return sections;
}
