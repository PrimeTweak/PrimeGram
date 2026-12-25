#import "SPKActionButtonViewController.h"

#import "../Shared/ActionButton/SPKActionButtonConfiguration.h"
#import "../Shared/ActionButton/SPKActionDescriptor.h"
#import "../Shared/UI/SPKDialog.h"
#import "SPKActionButtonMenuPicture.h"
#import "SPKActionSectionIconPickerViewController.h"
#import "SPKPictureDrawing.h"
#import "SPKPreferences.h"
#import "SPKSettingsHelpSheetViewController.h"
#import "SPKSettingsPanelViewController.h"
#import "SPKSettingsTransferManager.h"
#import "SPKTopicSettingsSupport.h"

static NSString *const kSPKCopyInfoMenuKey = @"profile_action_btn_copy_info_submenu_actions";
static NSString *const kSPKCopyInfoTapKey = @"profile_action_btn_default_copy_info_action";
static NSString *const kSPKSubmenuDefaultName = @"Submenu";

static SPKActionButtonConfiguration *SPKActionButtonSavedConfiguration(SPKActionButtonSource source) {
    return [SPKActionButtonConfiguration configurationForSource:source
                                                     topicTitle:SPKActionButtonTopicTitleForSource(source)
                                               supportedActions:SPKActionButtonSupportedActionsForSource(source)
                                                defaultSections:SPKActionButtonDefaultSectionsForSource(source)];
}

// The buttons on screen follow, and the open page with them.
static void SPKActionButtonDidChange(void) {
    [[NSNotificationCenter defaultCenter] postNotificationName:SPKActionButtonConfigurationDidChangeNotification object:nil];
}

#pragma mark - Circles

// An action drawn as a circle, on while `isOn` says so.
static SPKSetting *SPKActionCircle(NSString *identifier, SPKActionButtonSource source, BOOL (^isOn)(void), void (^change)(BOOL on)) {
    SPKSetting *circle = SPKSwitchSetting(SPKActionDescriptorDisplayTitle(identifier, SPKActionButtonTopicTitleForSource(source)), SPKActionDescriptorIconName(identifier), @"");
    circle.switchValueProvider = isOn;
    circle.switchChangeHandler = change;
    circle.unlisted = YES;
    return circle;
}

// The actions of `order` that are also in `kept`.
static NSArray<NSString *> *SPKActionsKept(NSArray<NSString *> *order, NSSet<NSString *> *kept) {
    return [order filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSString *identifier, __unused NSDictionary *bindings) {
                      return [kept containsObject:identifier];
                  }]];
}

static void SPKMoveAction(NSMutableArray<NSString *> *order, NSUInteger from, NSUInteger to) {
    NSString *identifier = order[from];
    [order removeObjectAtIndex:from];
    [order insertObject:identifier atIndex:to];
}

// Circles that can be turned off and moved. `order` keeps the place of the ones turned off for as
// long as the panel is open, and `save` gets the ones that are on.
static NSDictionary *SPKActionCircles(NSString *title, SPKActionButtonSource source, NSMutableArray<NSString *> *order, NSArray<NSString *> * (^actions)(void), void (^save)(NSArray<NSString *> *actions)) {
    NSMutableArray<SPKSetting *> *circles = [NSMutableArray array];
    for (NSString *identifier in order) {
        [circles addObject:SPKActionCircle(identifier, source, ^BOOL {
                     return [actions() containsObject:identifier];
                 }, ^(BOOL on) {
                     NSMutableSet<NSString *> *kept = [NSMutableSet setWithArray:actions()];
                     if (on)
                         [kept addObject:identifier];
                     else
                         [kept removeObject:identifier];
                     save(SPKActionsKept(order, kept));
                 })];
    }
    return SPKPanelMovableCircles(title, circles, order.count, ^(NSUInteger from, NSUInteger to) {
        SPKMoveAction(order, from, to);
        save(SPKActionsKept(order, [NSSet setWithArray:actions()]));
        SPKSettingsRefreshOpenPages();
    });
}

#pragma mark - Tap

// The action a tap runs, or kSPKActionNone when it opens the menu.
static NSString *SPKActionButtonTapAction(SPKActionButtonSource source) {
    NSArray<NSString *> *supported = SPKActionButtonSupportedActionsForSource(source);
    NSString *saved = SPKSavedTapActionForSource(source);
    if ([supported containsObject:saved])
        return saved;
    BOOL neverChosen = saved.length == 0 && source != SPKActionButtonSourceProfile;
    return neverChosen && [supported containsObject:kSPKActionDownloadLibrary] ? kSPKActionDownloadLibrary : kSPKActionNone;
}

static NSString *SPKTapActionTitle(NSString *identifier, SPKActionButtonSource source) {
    return [identifier isEqualToString:kSPKActionNone] ? @"Open menu" : SPKActionDescriptorDisplayTitle(identifier, SPKActionButtonTopicTitleForSource(source));
}

static UIImage *SPKTapActionIcon(NSString *identifier) {
    return SPKSettingsIcon([identifier isEqualToString:kSPKActionNone] ? @"action" : SPKActionDescriptorIconName(identifier));
}

// One circle per action, in the order of the menu, then the ones out of it.
static NSArray *SPKTapActionSections(SPKActionButtonSource source) {
    NSMutableOrderedSet<NSString *> *identifiers = [NSMutableOrderedSet orderedSetWithObject:kSPKActionNone];
    SPKActionButtonConfiguration *configuration = SPKActionButtonSavedConfiguration(source);
    [identifiers addObjectsFromArray:[configuration topLevelSection].actions];
    for (SPKActionMenuSection *submenu in [configuration submenuSections])
        [identifiers addObjectsFromArray:submenu.actions];
    [identifiers addObjectsFromArray:configuration.supportedActions];

    NSMutableArray<SPKSetting *> *circles = [NSMutableArray array];
    for (NSString *identifier in identifiers) {
        SPKSetting *circle = SPKActionCircle(identifier, source, ^BOOL {
            return [SPKActionButtonTapAction(source) isEqualToString:identifier];
        }, ^(BOOL on) {
            if (!on)
                return;
            SPKPreferenceSetObject(identifier, SPKPrefActionButtonDefaultActionKey(SPKActionButtonTopicKeyForSource(source)));
            SPKActionButtonDidChange();
        });
        circle.title = SPKTapActionTitle(identifier, source);
        circle.icon = SPKTapActionIcon(identifier);
        circle.closesPanel = YES;
        [circles addObject:circle];
    }
    return @[ SPKPanelCircles(@"Action", circles) ];
}

static SPKSetting *SPKTapActionRow(SPKActionButtonSource source) {
    NSString *identifier = SPKActionButtonTapAction(source);
    SPKSetting *row = [SPKSetting navigationCellWithTitle:SPKTapActionTitle(identifier, source) subtitle:nil icon:SPKTapActionIcon(identifier) viewController:nil];
    row.panelTitle = @"Tap";
    return SPKSettingApplyPanel(row, nil, YES, ^NSArray * {
        return SPKTapActionSections(source);
    });
}

#pragma mark - Copy info

static UIMenu *SPKCopyInfoTapMenu(void) {
    return [UIMenu menuWithChildren:@[
        SPKChoiceCommand(@"ID", @"key", kSPKCopyInfoTapKey, @"id", NO),
        SPKChoiceCommand(@"Username", @"username", kSPKCopyInfoTapKey, @"username", NO),
        SPKChoiceCommand(@"Name", @"text", kSPKCopyInfoTapKey, @"name", NO),
        SPKChoiceCommand(@"Bio", @"caption", kSPKCopyInfoTapKey, @"bio", NO),
        SPKChoiceCommand(@"Profile link", @"link", kSPKCopyInfoTapKey, @"link", NO)
    ]];
}

// Profile only: what the submenu of Copy info holds, and what it copies when a tap runs it.
static SPKSetting *SPKCopyInfoRow(void) {
    SPKSetting *row = [SPKSetting navigationCellWithTitle:@"Copy info" subtitle:nil icon:SPKSettingsIcon(SPKActionDescriptorIconName(kSPKActionProfileCopyInfo)) viewController:nil];
    row.searchKeywords = @"what copy info default copies username name bio link id";
    row.helpText = @"Included is what Copy info offers in the menu. Tap copies is what it copies when a tap on the button runs it.";
    row.stateTextProvider = ^NSString * {
        NSMutableArray<NSString *> *names = [NSMutableArray array];
        for (NSString *identifier in SPKProfileConfiguredCopyInfoActions())
            [names addObject:[SPKActionDescriptorDisplayTitle(identifier, nil) stringByReplacingOccurrencesOfString:@"Copy " withString:@""]];
        return [names componentsJoinedByString:@", "];
    };
    NSMutableOrderedSet<NSString *> *all = [NSMutableOrderedSet orderedSetWithArray:SPKProfileConfiguredCopyInfoActions()];
    [all addObjectsFromArray:SPKProfileCopyInfoSupportedActions()];
    NSMutableArray<NSString *> *order = [all.array mutableCopy];
    return SPKSettingApplyPanel(row, nil, YES, ^NSArray * {
        NSDictionary *circles = SPKActionCircles(@"Included", SPKActionButtonSourceProfile, order, ^NSArray<NSString *> * {
            return SPKProfileConfiguredCopyInfoActions();
        }, ^(NSArray<NSString *> *actions) {
            // An empty list would bring them all back.
            if (actions.count > 0)
                SPKProfileSetConfiguredCopyInfoActions(actions);
        });
        SPKSetting *tapCopies = [SPKSetting menuCellWithTitle:@"Tap copies" icon:SPKSettingsIcon(@"copy") menu:SPKCopyInfoTapMenu()];
        return @[ circles, SPKTopicSection(@"", @[ tapCopies ], nil) ];
    });
}

#pragma mark - Page

@interface SPKActionButtonViewController () <SPKActionButtonMenuPictureDelegate>
@property (nonatomic, assign) SPKActionButtonSource source;
@property (nonatomic, strong) SPKActionButtonConfiguration *configuration;
/// The row that holds the drawing of the menu.
@property (nonatomic, strong) SPKSetting *menuRow;
@property (nonatomic, strong) SPKActionButtonMenuPicture *menuPicture;
@end

@implementation SPKActionButtonViewController

+ (NSArray *)searchSectionsForSource:(SPKActionButtonSource)source {
    SPKSetting *tap = SPKTapActionRow(source);
    tap.title = @"Tap action";
    tap.icon = SPKSettingsIcon(@"action");
    tap.searchKeywords = @"single tap default action open menu";
    tap.accessoryTextProvider = ^NSString * {
        return SPKTapActionTitle(SPKActionButtonTapAction(source), source);
    };
    NSArray<SPKSetting *> *rows = source == SPKActionButtonSourceProfile ? @[ tap, SPKCopyInfoRow() ] : @[ tap ];
    return @[ SPKTopicSection(@"", rows, nil) ];
}

- (instancetype)initWithSource:(SPKActionButtonSource)source {
    if ((self = [super initWithTitle:@"Action button" sections:@[]])) {
        _source = source;
        _configuration = SPKActionButtonSavedConfiguration(source);
        _menuRow = [SPKSetting staticCellWithTitle:@"" subtitle:@"" icon:nil];
        _menuPicture = [[SPKActionButtonMenuPicture alloc] initWithSource:source];
        _menuPicture.delegate = self;
        [self showConfiguration];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(showConfiguration) name:SPKActionButtonConfigurationDidChangeNotification object:nil];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    // The page is short, and its menu is a drawing.
    self.navigationItem.searchController = nil;
}

- (void)showConfiguration {
    [self.menuPicture showLines:[self menuLines]];
    [self replaceSections:[self pageSections]];
}

- (NSArray *)pageSections {
    NSDictionary * (^section)(NSString *, NSArray *, NSString *) = ^NSDictionary *(NSString *title, NSArray *rows, NSString *help) {
        NSMutableDictionary *explained = [SPKTopicSection(title, rows, nil) mutableCopy];
        explained[SPKTopicSectionHelpKey] = help;
        return explained;
    };
    NSArray<SPKSetting *> *holdRows = self.source == SPKActionButtonSourceProfile ? @[ self.menuRow, SPKCopyInfoRow() ] : @[ self.menuRow ];

    __weak typeof(self) weakSelf = self;
    SPKSetting *reset = [SPKSetting buttonCellWithTitle:@"Reset to default" subtitle:nil icon:SPKSettingsIcon(@"arrow_ccw") action:^{
        [weakSelf resetTapped];
    }];
    reset.tintColor = [SPKUtils SPKColor_InstagramDestructive];
    reset.iconTintColor = reset.tintColor;
    reset.userInfo = @{ @"hidesDisclosure" : @YES };
    return @[
        section(@"Tap", @[ SPKTapActionRow(self.source) ], @"What one touch on the button does in Instagram. Open menu shows the same menu as holding it."),
        section(@"Hold", holdRows, @"Holding the button in Instagram opens this menu. Tap a line to choose what is in it, and hold it to move it. A submenu with a single action shows that action instead."),
        SPKTopicSection(@"", @[ reset ], nil)
    ];
}

#pragma mark Menu row

- (BOOL)isMenuRowAtIndexPath:(NSIndexPath *)indexPath {
    return self.sections[indexPath.section][@"rows"][indexPath.row] == self.menuRow;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return [self isMenuRowAtIndexPath:indexPath] ? self.menuPicture.preferredHeight : [super tableView:tableView heightForRowAtIndexPath:indexPath];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (![self isMenuRowAtIndexPath:indexPath])
        return [super tableView:tableView cellForRowAtIndexPath:indexPath];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.backgroundColor = [SPKUtils SPKColor_InstagramBackground];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    SPKPicturePlace(self.menuPicture, cell.contentView, 0.0, 0.0, 0.0, 0.0);
    return cell;
}

#pragma mark Menu lines

- (NSArray<SPKActionMenuLine *> *)menuLines {
    NSMutableArray<SPKActionMenuLine *> *lines = [NSMutableArray array];
    for (NSString *identifier in [self.configuration topLevelSection].actions) {
        SPKActionMenuLine *line = [SPKActionMenuLine lineOfKind:SPKActionMenuLineAction title:[self titleOfAction:identifier] iconName:SPKActionDescriptorIconName(identifier)];
        line.identifier = identifier;
        [lines addObject:line];
    }
    for (SPKActionMenuSection *submenu in [self.configuration submenuSections])
        [lines addObject:[self lineOfSection:submenu kind:SPKActionMenuLineSubmenu]];
    if ([self.configuration bulkSection])
        [lines addObject:[self lineOfSection:[self.configuration bulkSection] kind:SPKActionMenuLineBulk]];
    [lines addObject:[SPKActionMenuLine lineOfKind:SPKActionMenuLineAdd title:@"Add" iconName:@"plus"]];
    return lines;
}

- (SPKActionMenuLine *)lineOfSection:(SPKActionMenuSection *)section kind:(SPKActionMenuLineKind)kind {
    SPKActionMenuLine *line = [SPKActionMenuLine lineOfKind:kind title:section.title iconName:section.iconName];
    line.identifier = section.identifier;
    line.pale = section.actions.count == 0;
    if (kind == SPKActionMenuLineSubmenu && section.actions.count == 1)
        line.detail = [self titleOfAction:section.actions.firstObject];
    return line;
}

- (NSString *)titleOfAction:(NSString *)identifier {
    return SPKActionDescriptorDisplayTitle(identifier, self.configuration.topicTitle);
}

- (void)menuPicture:(SPKActionButtonMenuPicture *)picture didTapLine:(SPKActionMenuLine *)line {
    switch (line.kind) {
    case SPKActionMenuLineAction:
        [self.configuration setAction:line.identifier assignedToSectionIdentifier:nil];
        [self.configuration save];
        break;
    case SPKActionMenuLineSubmenu:
        [self openSubmenu:line.identifier adding:NO];
        break;
    case SPKActionMenuLineBulk:
        [self openBulk];
        break;
    case SPKActionMenuLineAdd:
        [self openAdd];
        break;
    }
}

- (void)menuPicture:(SPKActionButtonMenuPicture *)picture didMoveLinesOfKind:(SPKActionMenuLineKind)kind from:(NSUInteger)from to:(NSUInteger)to {
    if (kind == SPKActionMenuLineSubmenu)
        [self.configuration moveSubmenuFromIndex:(NSInteger)from toIndex:(NSInteger)to];
    else
        [self.configuration moveActionInSectionIdentifier:kSPKActionMenuTopLevelSectionIdentifier fromIndex:(NSInteger)from toIndex:(NSInteger)to];
    [self.configuration save];
}

#pragma mark Panels

- (void)openPanelTitled:(NSString *)title help:(NSString *)help sections:(NSArray<NSDictionary *> * (^)(void))sections {
    SPKSettingsPanelViewController *panel = [[SPKSettingsPanelViewController alloc] initWithTitle:title sections:sections];
    panel.explainedRow = [SPKSetting staticCellWithTitle:@"" subtitle:@"" icon:nil];
    panel.explainedRow.helpText = help;
    [self openPanel:panel];
}

// The part of the menu an action is in now.
- (NSString *)placeOfAction:(NSString *)identifier {
    NSString *place = [self.configuration sectionIdentifierForAction:identifier];
    if (!place)
        return @"Not in the menu";
    if ([place isEqualToString:kSPKActionMenuTopLevelSectionIdentifier])
        return @"On its own line";
    return [@"In " stringByAppendingString:[self.configuration sectionWithIdentifier:place].title];
}

- (void)openSubmenu:(NSString *)submenuIdentifier adding:(BOOL)adding {
    NSMutableArray<NSString *> *order = [[self.configuration sectionWithIdentifier:submenuIdentifier].actions mutableCopy];
    __block BOOL offersOthers = adding;
    __weak typeof(self) weakSelf = self;
    [self openPanelTitled:[self.configuration sectionWithIdentifier:submenuIdentifier].title
                     help:@"Tap a circle to take an action out of the submenu, and again to put it back. Hold one to move it. Add shows the other actions and where they are: a tap brings one here."
                 sections:^NSArray<NSDictionary *> * {
                     return [weakSelf sectionsOfSubmenu:submenuIdentifier order:order offersOthers:offersOthers offerOthers:^{
                         offersOthers = YES;
                     }];
                 }];
}

- (NSArray<NSDictionary *> *)sectionsOfSubmenu:(NSString *)submenuIdentifier order:(NSMutableArray<NSString *> *)order offersOthers:(BOOL)offersOthers offerOthers:(void (^)(void))offerOthers {
    SPKActionButtonConfiguration *configuration = self.configuration;
    NSArray<NSString *> * (^actions)(void) = ^NSArray<NSString *> * {
        return [configuration sectionWithIdentifier:submenuIdentifier].actions;
    };
    NSDictionary *included = SPKActionCircles(@"Included", self.source, order, actions, ^(NSArray<NSString *> *kept) {
        for (NSString *identifier in order) {
            BOOL isIn = [actions() containsObject:identifier], belongs = [kept containsObject:identifier];
            if (isIn != belongs)
                [configuration setAction:identifier assignedToSectionIdentifier:belongs ? submenuIdentifier : nil];
        }
        [configuration arrangeActionsInSectionIdentifier:submenuIdentifier like:order];
        [configuration save];
    });

    NSMutableArray<NSDictionary *> *sections = [NSMutableArray array];
    if (offersOthers) {
        NSMutableArray<SPKSetting *> *others = [NSMutableArray array];
        for (NSString *identifier in configuration.supportedActions) {
            if ([order containsObject:identifier])
                continue;
            SPKSetting *other = SPKActionCircle(identifier, self.source, ^BOOL {
                return NO;
            }, ^(__unused BOOL on) {
                [order addObject:identifier];
                [configuration setAction:identifier assignedToSectionIdentifier:submenuIdentifier];
                [configuration save];
            });
            other.subtitle = [self placeOfAction:identifier];
            [others addObject:other];
        }
        [sections addObjectsFromArray:@[ included, SPKPanelCircles(@"Add", others) ]];
    } else {
        SPKSetting *add = SPKSwitchSetting(@"Add", @"plus", @"");
        add.switchValueProvider = ^BOOL {
            return NO;
        };
        add.switchChangeHandler = ^(__unused BOOL on) {
            offerOthers();
        };
        NSMutableDictionary *withAdd = [included mutableCopy];
        withAdd[@"rows"] = [included[@"rows"] arrayByAddingObject:add];
        [sections addObject:withAdd];
    }
    [sections addObject:SPKPanelIconRows([self rowsOfSubmenu:submenuIdentifier])];
    return sections;
}

// The name, the icon and the removal of a submenu.
- (NSArray<SPKSetting *> *)rowsOfSubmenu:(NSString *)submenuIdentifier {
    SPKActionMenuSection *submenu = [self.configuration sectionWithIdentifier:submenuIdentifier];
    __weak typeof(self) weakSelf = self;
    SPKSetting *name = [SPKSetting textFieldCellWithTitle:@"Name" placeholder:kSPKSubmenuDefaultName keyboardType:UIKeyboardTypeDefault defaultsKey:@""];
    name.icon = SPKSettingsIcon(@"edit");
    name.textValueProvider = ^NSString * {
        return submenu.title;
    };
    name.textChangeHandler = ^(NSString *text) {
        submenu.title = text.length > 0 ? text : kSPKSubmenuDefaultName;
        weakSelf.presentedViewController.title = submenu.title;
        [weakSelf.configuration save];
    };

    SPKSetting *current = [SPKSetting staticCellWithTitle:@"" subtitle:@"" icon:SPKSettingsIcon(submenu.iconName)];
    SPKSetting *icon = [SPKSetting navigationCellWithTitle:@"Icon" subtitle:nil icon:SPKSettingsIcon(@"palette") viewController:nil];
    icon.rounds = @[ current ];
    icon.navViewControllerProvider = ^UIViewController * {
        return [[SPKActionSectionIconPickerViewController alloc] initWithSelectedIconName:submenu.iconName onSelect:^(NSString *iconName) {
            submenu.iconName = iconName;
            [weakSelf.configuration save];
        }];
    };

    SPKSetting *delete = [SPKSetting buttonCellWithTitle:@"Delete submenu" subtitle:nil icon:SPKSettingsIcon(@"trash") action:^{
        [weakSelf confirmDeletionOfSubmenu:submenu];
    }];
    delete.tintColor = [SPKUtils SPKColor_InstagramDestructive];
    delete.userInfo = @{ @"hidesDisclosure" : @YES };
    return @[ name, icon, delete ];
}

- (void)confirmDeletionOfSubmenu:(SPKActionMenuSection *)submenu {
    __weak typeof(self) weakSelf = self;
    [SPKDialog presentFromController:self
                               title:[NSString stringWithFormat:@"Delete \"%@\"", submenu.title]
                             message:submenu.actions.count > 0 ? @"Its actions leave the menu. Add brings them back." : @"It has nothing in it."
                             actions:@[
                                 [SPKDialogAction actionWithTitle:@"Cancel" style:SPKDialogActionStyleCancel handler:nil],
                                 [SPKDialogAction actionWithTitle:@"Delete" style:SPKDialogActionStyleDestructive handler:^{
                                     SPKActionButtonConfiguration *configuration = weakSelf.configuration;
                                     for (NSString *identifier in [submenu.actions copy])
                                         [configuration setAction:identifier assignedToSectionIdentifier:nil];
                                     [configuration.sections removeObject:submenu];
                                     [configuration save];
                                 }],
                             ]];
}

// The submenu Instagram gets on posts with several photos.
- (void)openBulk {
    SPKActionButtonConfiguration *configuration = self.configuration;
    SPKActionButtonSource source = self.source;
    NSMutableOrderedSet<NSString *> *all = [NSMutableOrderedSet orderedSetWithArray:[configuration bulkActionsInOrder]];
    [all addObjectsFromArray:[configuration supportedBulkActions]];
    NSMutableArray<NSString *> *order = [all.array mutableCopy];
    [self openPanelTitled:[configuration bulkSection].title
                     help:@"Only shows when there are several photos or videos, and always last. Tap a circle to take an action out or put it back, and hold one to move it."
                 sections:^NSArray<NSDictionary *> * {
                     return @[ SPKActionCircles(@"Several photos", source, order, ^NSArray<NSString *> * {
                         return [configuration bulkActionsInOrder];
                     }, ^(NSArray<NSString *> *actions) {
                         [configuration setBulkActions:actions];
                         [configuration save];
                     }) ];
                 }];
}

// An action on its own line, or a new submenu.
- (void)openAdd {
    __weak typeof(self) weakSelf = self;
    [self openPanelTitled:@"Add to menu"
                     help:@"A picked action gets its own line, above the submenus. New submenu makes an empty one to fill."
                 sections:^NSArray<NSDictionary *> * {
                     return [weakSelf addSections] ?: @[];
                 }];
}

- (NSArray<NSDictionary *> *)addSections {
    SPKActionButtonConfiguration *configuration = self.configuration;
    NSMutableArray<SPKSetting *> *circles = [NSMutableArray array];
    for (NSString *identifier in configuration.supportedActions) {
        BOOL (^isOn)(void) = ^BOOL {
            return [[configuration topLevelSection].actions containsObject:identifier];
        };
        SPKSetting *circle = SPKActionCircle(identifier, self.source, isOn, ^(BOOL on) {
            [configuration setAction:identifier assignedToSectionIdentifier:on ? kSPKActionMenuTopLevelSectionIdentifier : nil];
            [configuration save];
        });
        circle.subtitle = [self placeOfAction:identifier];
        [circles addObject:circle];
    }
    __weak typeof(self) weakSelf = self;
    SPKSetting *submenu = [SPKSetting buttonCellWithTitle:@"New submenu" subtitle:nil icon:SPKSettingsIcon(@"plus") action:^{
        SPKActionMenuSection *added = [weakSelf.configuration addSubmenu];
        [weakSelf.configuration save];
        [weakSelf openSubmenu:added.identifier adding:YES];
    }];
    submenu.prominent = YES;
    return @[ SPKPanelCircles(@"Single action", circles), SPKTopicSection(@"", @[ submenu ], nil) ];
}

#pragma mark Reset

- (void)resetTapped {
    SPKActionButtonSource source = self.source;
    NSString *topic = SPKActionButtonTopicKeyForSource(source);
    NSArray<NSString *> *keys = @[
        SPKPrefActionButtonConfigKey(topic), SPKPrefActionButtonDefaultActionKey(topic), SPKPrefActionButtonBulkDownloadKey(topic), SPKPrefActionButtonBulkCopyKey(topic)
    ];
    if (source == SPKActionButtonSourceProfile)
        keys = [keys arrayByAddingObjectsFromArray:@[ kSPKCopyInfoMenuKey, kSPKCopyInfoTapKey ]];
    __weak typeof(self) weakSelf = self;
    [[SPKSettingsTransferManager sharedManager] resetConfigurationGroupFromController:self
                                                                                title:@"Reset to default"
                                                                              message:@"The tap action and the menu of this page go back to their defaults. The button stays shown or hidden as it is, and the other pages keep theirs."
                                                                         confirmTitle:@"Reset"
                                                                                 keys:keys
                                                                              onReset:^{
                                                                                  weakSelf.configuration = SPKActionButtonSavedConfiguration(source);
                                                                                  SPKActionButtonDidChange();
                                                                              }];
}

@end
