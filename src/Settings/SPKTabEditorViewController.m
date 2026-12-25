#import "SPKTabEditorViewController.h"

#import "../Shared/Navigation/SPKTabConfiguration.h"
#import "../Shared/UI/SPKDialog.h"
#import "../Shared/UI/SPKMediaChrome.h"
#import "SPKSettingsHelpSheetViewController.h"
#import "SPKTabBarPicture.h"
#import "SPKTopicSettingsSupport.h"

NSString *SPKTabEditorLayoutSummary(void) {
    NSString *layout = SPKNormalizedTabLayout([SPKUtils getStringPref:SPKPrefTabLayout]);
    if ([layout isEqualToString:SPKTabLayoutCustom])
        return @"Custom";
    if ([layout isEqualToString:SPKTabLayoutClassic])
        return @"Classic";
    return @"Default";
}

static NSString *SPKTabEditorSwipeTitle(NSString *mode) {
    if ([mode isEqualToString:@"enabled"])
        return @"On";
    if ([mode isEqualToString:@"disabled"])
        return @"Off";
    return @"Default";
}

#pragma mark - Editor

// Changes wait for the check at the top, since the tab bar is only built when Instagram opens.
@interface SPKTabEditorViewController () <SPKTabBarPictureDelegate>
@property (nonatomic, strong) SPKTabBarPicture *picture;

@property (nonatomic, copy) NSString *layoutMode;
@property (nonatomic, strong) NSMutableArray<NSString *> *order;
@property (nonatomic, strong) NSMutableSet<NSString *> *hidden;
@property (nonatomic, copy) NSString *launchTab;
@property (nonatomic, copy) NSString *swipeMode;
@property (nonatomic, copy) NSString *savedCarrier;
@property (nonatomic) BOOL hidesTabBarWhenSingle;
@property (nonatomic, copy) NSDictionary *persistedSnapshot;
@end

@implementation SPKTabEditorViewController

- (instancetype)init {
    self = [super initWithTitle:@"Tab editor" sections:@[]];
    if (self) {
        [self spk_loadPersistedValues];
        [self replaceSections:[self spk_sections]];
    }
    return self;
}

#pragma mark Lifecycle

- (void)viewDidLoad {
    [super viewDidLoad];
    // Too few rows for a search.
    self.navigationItem.searchController = nil;
    self.picture = [SPKTabBarPicture new];
    self.picture.delegate = self;
    self.picture.frame = CGRectMake(0.0, 0.0, CGRectGetWidth(self.tableView.bounds), self.picture.preferredHeight);
    self.tableView.tableHeaderView = self.picture;
    [self spk_refreshPicture];
}

- (void)viewWillAppear:(BOOL)animated {
    // Changes not applied yet are kept, unless the saved tabs changed in the meantime.
    if (self.isMovingToParentViewController &&
        (![self spk_isDirty] || ![self.persistedSnapshot isEqual:[self spk_storedSnapshot]])) {
        [self spk_loadPersistedValues];
        [self replaceSections:[self spk_sections]];
        [self spk_refreshPicture];
    }
    [super viewWillAppear:animated];
}

- (void)setupNavigationItems {
    [super setupNavigationItems];
    if (![self spk_isDirty])
        return;
    SPKMediaChromeSetTrailingTopBarItems(self.navigationItem, @[
        SPKMediaChromeTopBarButtonItemWithTint(@"check", self, @selector(spk_applyTapped), nil, @"Apply and restart")
    ]);
}

#pragma mark Picture

- (void)spk_refreshPicture {
    NSArray<NSString *> *tabs = [self spk_tabIdentifiers];
    NSMutableSet<NSString *> *hidden = [NSMutableSet set];
    for (NSString *identifier in tabs) {
        if ([self spk_isHidden:identifier])
            [hidden addObject:identifier];
    }
    [self.picture showTabs:tabs hidden:hidden launchTab:[self spk_openingTab] layout:self.layoutMode];
}

// Without a launch tab, the app opens on the first one.
- (NSString *)spk_openingTab {
    NSString *chosen = SPKTabIdentifierForLaunchPreference(self.launchTab);
    for (NSString *identifier in [self spk_tabIdentifiers]) {
        if ([self spk_isHidden:identifier] || [identifier isEqualToString:SPKTabIdentifierCreate])
            continue;
        if (!chosen || [identifier isEqualToString:chosen])
            return identifier;
    }
    return nil;
}

- (void)tabBarPicture:(SPKTabBarPicture *)picture didPickLayout:(NSString *)layout {
    self.layoutMode = layout;
    [self spk_normalize];
    [self spk_reload];
}

- (void)tabBarPicture:(SPKTabBarPicture *)picture didMoveTabsTo:(NSArray<NSString *> *)identifiers {
    self.order = [SPKNormalizeTabOrder(identifiers) mutableCopy];
    [self spk_reload];
}

- (void)tabBarPicture:(SPKTabBarPicture *)picture didTapTab:(NSString *)identifier {
    BOOL isSaved = [identifier isEqualToString:SPKTabIdentifierSaved];
    if ([self spk_isLocked:identifier]) {
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeWarning];
        [picture shakeTab:identifier];
        [picture showChangeOf:SPKTabTitle(identifier) outcome:[self spk_isHidden:identifier] ? @"needs the place of a hidden tab" : @"is the last tab"];
        return;
    }
    if (isSaved)
        self.savedCarrier = [self spk_savedEnabled] ? SPKTabSavedCarrierNone : ([self spk_availableSavedCarrier] ?: SPKTabSavedCarrierNone);
    else if ([self.hidden containsObject:identifier])
        [self.hidden removeObject:identifier];
    else
        [self.hidden addObject:identifier];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    [self spk_normalize];
    [self spk_reload];

    NSString *outcome = [self spk_isHidden:identifier] ? @"hidden" : @"shown";
    if (isSaved && [self spk_savedEnabled])
        outcome = [@"takes the place of " stringByAppendingString:SPKTabTitle(self.savedCarrier)];
    [picture showChangeOf:SPKTabTitle(identifier) outcome:outcome];
}

- (void)tabBarPictureDidTapInfo:(SPKTabBarPicture *)picture {
    NSMutableArray<SPKSetting *> *rows = [NSMutableArray array];
    void (^explain)(NSString *, UIImage *, NSString *) = ^(NSString *title, UIImage *icon, NSString *text) {
        SPKSetting *row = [SPKSetting staticCellWithTitle:title subtitle:@"" icon:icon];
        row.helpText = text;
        [rows addObject:row];
    };
    explain(@"How it works", SPKSettingsSystemIcon(@"hand.tap", SPKSettingsCellIconPointSize, UIImageSymbolWeightRegular),
            @"Tap a tab to hide it, and tap it again to bring it back. The dot is the tab Instagram opens on. Nothing changes until you tap the check at the top, which restarts Instagram.");
    explain(@"Default", SPKSettingsIcon(@"app"), @"Instagram decides the order.");
    explain(@"Custom", SPKSettingsIcon(@"edit"), @"Your own order: hold a tab to move it. Only this layout can have Saved, which takes the place of a hidden tab.");
    explain(@"Classic", SPKSettingsIcon(@"history"), @"The old layout of Instagram: Messages at the top of the feed, and Create as a tab, which opens the camera.");
    [SPKSettingsHelpSheetViewController presentForSectionTitle:self.title rows:rows fromViewController:self];
}

#pragma mark Staged state

- (BOOL)spk_usesCustomLayout {
    return [self.layoutMode isEqualToString:SPKTabLayoutCustom];
}

- (BOOL)spk_usesClassicLayout {
    return [self.layoutMode isEqualToString:SPKTabLayoutClassic];
}

// Reads what is saved, even when all settings are turned off.
static BOOL SPKTabEditorStoredBool(NSString *key) {
    id value = SPKPreferenceObjectForKey(key);
    return [value respondsToSelector:@selector(boolValue)] && [value boolValue];
}

static NSString *SPKTabEditorStoredString(NSString *key) {
    id value = SPKPreferenceObjectForKey(key);
    return [value isKindOfClass:[NSString class]] && [value length] > 0 ? value : @"default";
}

static NSDictionary *SPKTabEditorSnapshot(NSString *layout, NSArray *order, NSSet *hidden, NSString *launch,
                                          NSString *swipe, NSString *saved, BOOL hidesBar) {
    return @{
        @"layout" : layout ?: SPKTabLayoutDefault,
        @"order" : order ?: @[],
        @"hidden" : [hidden.allObjects sortedArrayUsingSelector:@selector(compare:)] ?: @[],
        @"launch" : launch ?: @"default",
        @"swipe" : swipe ?: @"default",
        @"saved" : saved ?: SPKTabSavedCarrierNone,
        @"hidesBar" : @(hidesBar),
    };
}

- (NSDictionary *)spk_snapshot {
    return SPKTabEditorSnapshot(self.layoutMode, [self.order copy], self.hidden, self.launchTab, self.swipeMode,
                                self.savedCarrier, self.hidesTabBarWhenSingle);
}

- (NSDictionary *)spk_storedSnapshot {
    NSMutableSet<NSString *> *hidden = [NSMutableSet set];
    for (NSString *identifier in SPKTabEditableIdentifiers()) {
        if (SPKTabEditorStoredBool(SPKTabHidePreferenceKey(identifier)))
            [hidden addObject:identifier];
    }
    return SPKTabEditorSnapshot(SPKNormalizedTabLayout(SPKPreferenceObjectForKey(SPKPrefTabLayout)),
                                SPKNormalizeTabOrder(SPKPreferenceObjectForKey(SPKPrefCustomTabOrder)),
                                hidden,
                                SPKTabEditorStoredString(SPKPrefLaunchTab),
                                SPKTabEditorStoredString(SPKPrefSwipeTabs),
                                SPKNormalizedSavedCarrier(SPKPreferenceObjectForKey(SPKPrefSavedTabCarrier)),
                                SPKTabEditorStoredBool(SPKPrefHideTabBarWhenSingle));
}

- (void)spk_loadPersistedValues {
    NSDictionary *stored = [self spk_storedSnapshot];
    self.layoutMode = stored[@"layout"];
    self.order = [stored[@"order"] mutableCopy];
    self.hidden = [NSMutableSet setWithArray:stored[@"hidden"]];
    self.launchTab = stored[@"launch"];
    self.swipeMode = stored[@"swipe"];
    self.savedCarrier = stored[@"saved"];
    self.hidesTabBarWhenSingle = [stored[@"hidesBar"] boolValue];
    self.persistedSnapshot = stored;
    // Repairs a setup that is not valid. The page then offers to apply it.
    [self spk_normalize];
}

- (BOOL)spk_isDirty {
    return ![[self spk_snapshot] isEqual:self.persistedSnapshot];
}

// The tabs of the layout, in the order they are drawn.
- (NSArray<NSString *> *)spk_tabIdentifiers {
    if ([self spk_usesCustomLayout])
        return self.order;
    if ([self spk_usesClassicLayout])
        return @[ SPKTabIdentifierFeed, SPKTabIdentifierSearch, SPKTabIdentifierCreate, SPKTabIdentifierClips, SPKTabIdentifierProfile ];
    return @[ SPKTabIdentifierFeed, SPKTabIdentifierSearch, SPKTabIdentifierClips, SPKTabIdentifierDirect, SPKTabIdentifierProfile ];
}

- (BOOL)spk_savedEnabled {
    return ![self.savedCarrier isEqualToString:SPKTabSavedCarrierNone];
}

- (BOOL)spk_isHidden:(NSString *)identifier {
    if ([identifier isEqualToString:SPKTabIdentifierSaved])
        return ![self spk_savedEnabled];
    return [self.hidden containsObject:identifier];
}

// Native destinations the bar would still show; Saved is counted apart.
- (NSUInteger)spk_visibleDestinationCount {
    NSUInteger count = 0;
    for (NSString *identifier in SPKCanonicalTabIdentifiers()) {
        if (SPKTabOccupiesBarSlot(identifier, self.layoutMode) && ![self.hidden containsObject:identifier])
            count++;
    }
    return count;
}

- (NSString *)spk_availableSavedCarrier {
    for (NSString *identifier in SPKTabSavedCarrierPreferenceForLayout(self.layoutMode)) {
        if ([self.hidden containsObject:identifier])
            return identifier;
    }
    return nil;
}

- (NSArray<NSString *> *)spk_launchCandidates {
    NSMutableArray<NSString *> *candidates = [NSMutableArray array];
    for (NSString *identifier in [self spk_tabIdentifiers]) {
        if ([identifier isEqualToString:SPKTabIdentifierCreate] || [identifier isEqualToString:SPKTabIdentifierSaved])
            continue;
        if (![self.hidden containsObject:identifier])
            [candidates addObject:identifier];
    }
    return candidates;
}

- (void)spk_normalize {
    // Saved uses the place of a hidden tab.
    if ([self spk_savedEnabled]) {
        BOOL keepsSlot = [self spk_usesCustomLayout] && [self.hidden containsObject:self.savedCarrier];
        if (!keepsSlot)
            self.savedCarrier = ([self spk_usesCustomLayout] ? [self spk_availableSavedCarrier] : nil) ?: SPKTabSavedCarrierNone;
    }
    // With no tab left, Instagram shows the feed.
    if ([self spk_visibleDestinationCount] == 0 && ![self spk_savedEnabled])
        [self.hidden removeObject:SPKTabIdentifierFeed];
    NSString *launch = SPKTabIdentifierForLaunchPreference(self.launchTab);
    if (launch && ![[self spk_launchCandidates] containsObject:launch])
        self.launchTab = @"default";
}

// The last tab cannot be hidden, and Saved needs the place of a hidden one.
- (BOOL)spk_isLocked:(NSString *)identifier {
    if ([identifier isEqualToString:SPKTabIdentifierSaved])
        return [self spk_savedEnabled] ? [self spk_visibleDestinationCount] == 0 : ![self spk_availableSavedCarrier];
    if ([identifier isEqualToString:SPKTabIdentifierCreate] || [self.hidden containsObject:identifier])
        return NO;
    return [self spk_visibleDestinationCount] <= 1 && ![self spk_savedEnabled];
}

- (NSString *)spk_singleVisibleTab {
    return SPKSingleVisibleTabIdentifier(self.layoutMode, self.hidden, self.savedCarrier);
}

#pragma mark Sections

- (NSArray *)spk_sections {
    NSMutableArray<SPKSetting *> *rows = [NSMutableArray arrayWithObjects:[self spk_launchRow], [self spk_swipeRow], nil];
    if ([[self spk_singleVisibleTab] isEqualToString:SPKTabIdentifierDirect])
        [rows addObject:[self spk_showTabBarRow]];

    __weak typeof(self) weakSelf = self;
    NSMutableArray<SPKSetting *> *actions = [NSMutableArray array];
    if ([self spk_isDirty]) {
        SPKSetting *discard = [SPKSetting buttonCellWithTitle:@"Discard changes"
                                                     subtitle:nil
                                                         icon:SPKSettingsIcon(@"undo_circle")
                                                       action:^{
                                                           [weakSelf spk_discardTapped];
                                                       }];
        discard.tintColor = [SPKUtils SPKColor_InstagramDestructive];
        discard.userInfo = @{@"hidesDisclosure" : @YES};
        [actions addObject:discard];
    }
    SPKSetting *reset = [SPKSetting buttonCellWithTitle:@"Reset to default"
                                               subtitle:nil
                                                   icon:SPKSettingsIcon(@"arrow_ccw")
                                                 action:^{
                                                     [weakSelf spk_stageDefaults];
                                                 }];
    reset.tintColor = [SPKUtils SPKColor_InstagramDestructive];
    reset.userInfo = @{@"hidesDisclosure" : @YES};
    [actions addObject:reset];
    return @[ SPKTopicSection(@"", rows, nil), SPKTopicSection(@"", actions, nil) ];
}

// A choice that waits for Apply, like the others.
- (SPKSetting *)spk_choiceRowWithTitle:(NSString *)title
                                  icon:(NSString *)iconName
                               choices:(NSArray<UICommand *> *)choices
                               current:(NSString * (^)(void))current
                                  pick:(void (^)(NSString *value))pick {
    SPKSetting *row = [SPKSetting menuCellWithTitle:title icon:SPKSettingsIcon(iconName) menu:[UIMenu menuWithChildren:choices]];
    row.menuValueProvider = current;
    __weak typeof(self) weakSelf = self;
    row.menuChangeHandler = ^(NSString *value) {
        pick(value);
        [weakSelf spk_normalize];
        [weakSelf spk_reload];
    };
    return row;
}

- (SPKSetting *)spk_launchRow {
    NSMutableArray<UICommand *> *choices = [NSMutableArray arrayWithObject:SPKChoiceCommand(@"Default", nil, @"", @"default", NO)];
    for (NSString *identifier in [self spk_launchCandidates])
        [choices addObject:SPKChoiceCommand(SPKTabTitle(identifier), nil, @"", SPKTabLaunchPreferenceValue(identifier), NO)];
    NSString *launch = SPKTabIdentifierForLaunchPreference(self.launchTab);
    __weak typeof(self) weakSelf = self;
    return [self spk_choiceRowWithTitle:@"Launch tab"
                                   icon:launch ? SPKTabIconName(launch) : @"home"
                                choices:choices
                                current:^NSString * {
                                    return weakSelf.launchTab;
                                }
                                   pick:^(NSString *value) {
                                       weakSelf.launchTab = value;
                                   }];
}

- (SPKSetting *)spk_swipeRow {
    NSMutableArray<UICommand *> *choices = [NSMutableArray array];
    for (NSString *mode in @[ @"default", @"enabled", @"disabled" ])
        [choices addObject:SPKChoiceCommand(SPKTabEditorSwipeTitle(mode), nil, @"", mode, NO)];
    __weak typeof(self) weakSelf = self;
    return [self spk_choiceRowWithTitle:@"Swipe between tabs"
                                   icon:@"left_right"
                                choices:choices
                                current:^NSString * {
                                    return weakSelf.swipeMode;
                                }
                                   pick:^(NSString *value) {
                                       weakSelf.swipeMode = value;
                                   }];
}

// Only offered when Messages is the one tab left.
- (SPKSetting *)spk_showTabBarRow {
    SPKSetting *row = SPKSwitchSetting(@"Tab bar", @"interface", @"");
    row.helpText = @"Only Messages is left, so the tab bar can go. PrimeGram stays one tap away, from the \u2726 button at the top of Messages.";
    row.searchKeywords = @"hide tab bar";
    SPKSettingApplyState(row, @"Shown under Messages", @"Hidden");
    __weak typeof(self) weakSelf = self;
    row.switchValueProvider = ^BOOL {
        return !weakSelf.hidesTabBarWhenSingle;
    };
    row.switchChangeHandler = ^(BOOL isOn) {
        weakSelf.hidesTabBarWhenSingle = !isOn;
        // Waits for the switch to finish its animation.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [weakSelf spk_reload];
        });
    };
    return row;
}

- (void)spk_reload {
    [self replaceSections:[self spk_sections]];
    [self spk_refreshPicture];
    [self setupNavigationItems];
}

#pragma mark Actions

- (void)spk_stageDefaults {
    self.layoutMode = SPKTabLayoutDefault;
    self.order = [SPKNormalizeTabOrder(nil) mutableCopy];
    [self.hidden removeAllObjects];
    self.launchTab = @"default";
    self.swipeMode = @"default";
    self.savedCarrier = SPKTabSavedCarrierNone;
    self.hidesTabBarWhenSingle = NO;
    [self spk_reload];
}

- (void)spk_discardTapped {
    __weak typeof(self) weakSelf = self;
    [SPKDialog presentFromController:self
                               title:@"Discard changes"
                             message:@"The tab bar goes back to how it was last applied."
                             actions:@[
                                 [SPKDialogAction actionWithTitle:@"Cancel" style:SPKDialogActionStyleCancel handler:nil],
                                 [SPKDialogAction actionWithTitle:@"Discard"
                                                            style:SPKDialogActionStyleDestructive
                                                          handler:^{
                                                              [weakSelf spk_loadPersistedValues];
                                                              [weakSelf spk_reload];
                                                          }],
                             ]];
}

- (void)spk_applyTapped {
    SPKPreferenceSetObject(self.layoutMode, SPKPrefTabLayout);
    SPKPreferenceSetObject(SPKNormalizeTabOrder(self.order), SPKPrefCustomTabOrder);
    for (NSString *identifier in SPKTabEditableIdentifiers())
        SPKPreferenceSetObject(@([self.hidden containsObject:identifier]), SPKTabHidePreferenceKey(identifier));
    SPKPreferenceSetObject(self.launchTab, SPKPrefLaunchTab);
    SPKPreferenceSetObject(self.swipeMode, SPKPrefSwipeTabs);
    SPKPreferenceSetObject(self.savedCarrier, SPKPrefSavedTabCarrier);
    SPKPreferenceSetObject(@(self.hidesTabBarWhenSingle), SPKPrefHideTabBarWhenSingle);
    // The restart can close the app, so the values are saved first.
    [NSUserDefaults.standardUserDefaults synchronize];

    self.persistedSnapshot = [self spk_snapshot];
    [self spk_reload];
    [SPKUtils showRestartConfirmation];
}

@end
