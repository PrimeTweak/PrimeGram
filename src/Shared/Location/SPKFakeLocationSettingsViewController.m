#import "SPKFakeLocationSettingsViewController.h"

#import "../../AssetUtils.h"
#import "../../Settings/SPKTopicSettingsSupport.h"
#import "../UI/SPKDialog.h"
#import "SPKFakeLocationPickerViewController.h"

static NSString *const kSPKFakeLocationRowPlaceIDKey = @"spkFakeLocationPlaceID";

void SPKFakeLocationPromptToSavePlace(UIViewController *presenter, SPKFakeLocationPlace *place) {
    if (!place)
        return;
    [SPKDialog presentTextInputFromController:presenter ?: SPKSettingsTopPresenter()
                                        title:@"Save place"
                                      message:[place displaySubtitle]
                                  placeholder:@"Name"
                                  initialText:place.name
                              autocapitalized:YES
                                 confirmTitle:@"Save"
                                  cancelTitle:@"Cancel"
                                 confirmStyle:SPKDialogActionStyleDefault
                                 confirmBlock:^(NSString *text) {
                                     NSString *name = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                                     SPKFakeLocationPlace *saved = [SPKFakeLocationPlace placeWithName:name.length ? name : place.name
                                                                                                address:place.address
                                                                                             coordinate:place.coordinate];
                                     [SPKFakeLocation addSavedPlace:saved];
                                 }
                                  cancelBlock:nil];
}

static BOOL SPKFakeLocationCurrentIsSaved(void) {
    for (SPKFakeLocationPlace *place in [SPKFakeLocation savedPlaces]) {
        if ([SPKFakeLocation savedPlaceMatchesCurrent:place])
            return YES;
    }
    return NO;
}

static SPKSetting *SPKFakeLocationSavedPlaceRow(SPKFakeLocationPlace *place) {
    BOOL current = [SPKFakeLocation savedPlaceMatchesCurrent:place];
    SPKSetting *row = [SPKSetting buttonCellWithTitle:place.name.length ? place.name : [place displaySubtitle]
                                             subtitle:place.name.length ? [place displaySubtitle] : nil
                                                 icon:SPKSettingsIcon(current ? @"location_filled" : @"location")
                                               action:^{
                                                   [SPKFakeLocation applyPlace:place enable:YES];
                                               }];
    if (current) {
        row.accessoryTextProvider = ^NSString * {
            return @"In use";
        };
    }
    row.userInfo = @{kSPKFakeLocationRowPlaceIDKey : place.identifier};
    return row;
}

// Opens the map to choose a place, then uses it. A switch that waits for the place turns on.
static void SPKFakeLocationChoosePlace(SPKSetting *_Nullable waitingSwitch) {
    [SPKFakeLocationPickerViewController presentFromViewController:SPKSettingsTopPresenter()
                                                      initialPlace:[SPKFakeLocation currentPlace]
                                                             title:@"Choose location"
                                                        completion:^(SPKFakeLocationPlace *place) {
                                                            [SPKFakeLocation applyPlace:place enable:waitingSwitch != nil];
                                                            SPKSettingsRefreshOpenPages();
                                                            if (waitingSwitch)
                                                                SPKSettingsAnnounceSwitch(waitingSwitch, YES);
                                                        }];
}

static SPKSetting *SPKFakeLocationSwitchRow(NSString *title) {
    SPKSetting *enabled = SPKSwitchSetting(title, @"location", @"");
    enabled.helpText = @"Shows your friends the place you choose on the map. Instagram needs location access.";
    enabled.stateTextProvider = ^NSString * {
        NSString *name = [SPKFakeLocation isActive] ? [SPKFakeLocation currentPlace].name : @"where you are";
        return [@"Friends see " stringByAppendingString:name.length > 0 ? name : @"the place you chose"];
    };
    enabled.searchKeywords = @"spoof gps position place map use fake location";
    enabled.switchValueProvider = ^BOOL {
        return [SPKFakeLocation isActive];
    };
    __weak SPKSetting *weakEnabled = enabled;
    enabled.switchChangeHandler = ^(BOOL isOn) {
        // Without a place, the map opens and the switch waits.
        if (![SPKFakeLocation setEnabled:isOn])
            SPKFakeLocationChoosePlace(weakEnabled);
    };
    return enabled;
}

static SPKSetting *SPKFakeLocationPlaceRow(void) {
    SPKSetting *location = [SPKSetting buttonCellWithTitle:@"Location"
                                                  subtitle:nil
                                                      icon:SPKSettingsIcon(@"map_pin")
                                                    action:^{
                                                        SPKFakeLocationChoosePlace(nil);
                                                    }];
    location.helpText = @"Chooses the place, on the map or by searching.";
    location.accessoryTextProvider = ^NSString * {
        SPKFakeLocationPlace *place = [SPKFakeLocation currentPlace];
        return place.name.length > 0 ? place.name : place ? [place displaySubtitle] : @"Choose";
    };
    location.searchKeywords = @"choose fake location place";
    return location;
}

static SPKSetting *SPKFakeLocationMapButtonRow(void) {
    SPKSetting *mapButton = SPKSwitchSetting(@"Button on the map", @"map", kSPKFakeLocationMapButtonKey);
    mapButton.helpText = @"Adds a button to the friends map that starts or stops Fake location.";
    mapButton.searchKeywords = @"show button on map";
    SPKSettingApplyState(mapButton, @"On the friends map", nil);
    mapButton.action = ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:SPKFakeLocationDidChangeNotification object:nil];
    };
    return mapButton;
}

SPKSetting *SPKFakeLocationSetting(void) {
    SPKSetting *savedPlaces = [SPKSetting navigationCellWithTitle:@"Saved places" subtitle:nil icon:SPKSettingsIcon(@"save") viewController:nil];
    savedPlaces.navViewControllerProvider = ^UIViewController * {
        return [[SPKFakeLocationSettingsViewController alloc] initWithSavedPlacesOnly:YES];
    };
    savedPlaces.accessoryTextProvider = ^NSString * {
        return [NSString stringWithFormat:@"%lu", (unsigned long)[SPKFakeLocation savedPlaces].count];
    };
    savedPlaces.helpText = @"Keeps the places you use often. All your accounts share them.";

    SPKSetting *location = SPKFakeLocationPlaceRow();
    SPKSetting *mapButton = SPKFakeLocationMapButtonRow();
    SPKSetting *fakeLocation = SPKFakeLocationSwitchRow(@"Fake location");
    // The panel stays available while it is off, since the button on the map can turn it on.
    return SPKSettingApplyPanel(fakeLocation, @[ mapButton, savedPlaces ], NO, ^NSArray * {
        return @[ SPKTopicSection(@"", @[ location, savedPlaces, mapButton ], nil) ];
    });
}

static NSArray *SPKFakeLocationSavedPlacesSections(void) {
    NSMutableArray *savedActions = [NSMutableArray array];
    SPKSetting *addPlace = [SPKSetting buttonCellWithTitle:@"Add place"
                                                  subtitle:nil
                                                      icon:SPKSettingsIcon(@"location_add")
                                                    action:^{
                                                        [SPKFakeLocationPickerViewController presentFromViewController:SPKSettingsTopPresenter()
                                                                                                          initialPlace:[SPKFakeLocation currentPlace]
                                                                                                                 title:@"Add place"
                                                                                                            completion:^(SPKFakeLocationPlace *place) {
                                                                                                                SPKFakeLocationPromptToSavePlace(SPKSettingsTopPresenter(), place);
                                                                                                            }];
                                                    }];
    addPlace.helpText = @"Saves a new place. Swipe a place left to rename or delete it.";
    [savedActions addObject:addPlace];

    if ([SPKFakeLocation currentPlace] && !SPKFakeLocationCurrentIsSaved()) {
        [savedActions addObject:[SPKSetting buttonCellWithTitle:@"Save current location"
                                                       subtitle:nil
                                                           icon:SPKSettingsIcon(@"save")
                                                         action:^{
                                                             SPKFakeLocationPromptToSavePlace(SPKSettingsTopPresenter(), [SPKFakeLocation currentPlace]);
                                                         }]];
    }

    NSMutableArray *placeRows = [NSMutableArray array];
    for (SPKFakeLocationPlace *place in [SPKFakeLocation savedPlaces])
        [placeRows addObject:SPKFakeLocationSavedPlaceRow(place)];

    NSMutableArray *sections = [NSMutableArray arrayWithObject:SPKTopicSection(@"Saved places", savedActions, nil)];
    // The saved places have their own group.
    if (placeRows.count)
        [sections addObject:SPKTopicSection(@"", placeRows, nil)];
    return sections;
}

@implementation SPKFakeLocationSettingsViewController {
    id _changeObserver;
    BOOL _savedPlacesOnly;
}

- (instancetype)init {
    return [self initWithSavedPlacesOnly:NO];
}

- (instancetype)initWithSavedPlacesOnly:(BOOL)savedPlacesOnly {
    if ((self = [super initWithTitle:savedPlacesOnly ? @"Saved places" : @"Fake location" sections:@[]]))
        _savedPlacesOnly = savedPlacesOnly;
    return self;
}

- (void)spk_rebuild {
    NSArray *sections = SPKFakeLocationSavedPlacesSections();
    if (!_savedPlacesOnly) {
        NSArray *rows = @[ SPKFakeLocationSwitchRow(@"Use fake location"), SPKFakeLocationPlaceRow(), SPKFakeLocationMapButtonRow() ];
        sections = [@[ SPKTopicSection(@"", rows, nil) ] arrayByAddingObjectsFromArray:sections];
    }
    [self replaceSections:sections];
}

- (void)dealloc {
    if (_changeObserver)
        [[NSNotificationCenter defaultCenter] removeObserver:_changeObserver];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    // The place can also change from the map.
    __weak typeof(self) weakSelf = self;
    _changeObserver = [[NSNotificationCenter defaultCenter] addObserverForName:SPKFakeLocationDidChangeNotification
                                                                        object:nil
                                                                         queue:[NSOperationQueue mainQueue]
                                                                    usingBlock:^(__unused NSNotification *note) {
                                                                        [weakSelf spk_reloadIfVisible];
                                                                    }];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self spk_rebuild];
}

- (void)spk_reloadIfVisible {
    if (!self.viewIfLoaded.window)
        return;
    // Lets the switch finish its movement.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self spk_rebuild];
    });
}

- (SPKSetting *)spk_rowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section >= (NSInteger)self.sections.count)
        return nil;
    NSArray *rows = self.sections[indexPath.section][@"rows"];
    return indexPath.row < (NSInteger)rows.count ? rows[indexPath.row] : nil;
}

- (NSString *)spk_placeIdentifierAtIndexPath:(NSIndexPath *)indexPath {
    NSString *identifier = [self spk_rowAtIndexPath:indexPath].userInfo[kSPKFakeLocationRowPlaceIDKey];
    return [identifier isKindOfClass:[NSString class]] ? identifier : nil;
}

// Allows the swipe on saved places.
- (UITableViewCellEditingStyle)tableView:(UITableView *)tableView editingStyleForRowAtIndexPath:(NSIndexPath *)indexPath {
    return [self spk_placeIdentifierAtIndexPath:indexPath] ? UITableViewCellEditingStyleDelete : UITableViewCellEditingStyleNone;
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    SPKSetting *row = [self spk_rowAtIndexPath:indexPath];
    NSString *identifier = [self spk_placeIdentifierAtIndexPath:indexPath];
    if (!identifier)
        return [UISwipeActionsConfiguration configurationWithActions:@[]];

    UIContextualAction *delete = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive
                                                                         title:nil
                                                                       handler:^(__unused UIContextualAction *action, __unused UIView *sourceView, void (^completion)(BOOL)) {
                                                                           [SPKFakeLocation removeSavedPlaceWithIdentifier:identifier];
                                                                           completion(YES);
                                                                       }];
    UIContextualAction *rename = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal
                                                                         title:nil
                                                                       handler:^(__unused UIContextualAction *action, __unused UIView *sourceView, void (^completion)(BOOL)) {
                                                                           completion(YES);
                                                                           [SPKDialog presentTextInputFromController:self
                                                                                                               title:@"Rename place"
                                                                                                             message:nil
                                                                                                         placeholder:@"Name"
                                                                                                         initialText:row.title
                                                                                                     autocapitalized:YES
                                                                                                        confirmTitle:@"Save"
                                                                                                         cancelTitle:@"Cancel"
                                                                                                        confirmStyle:SPKDialogActionStyleDefault
                                                                                                        confirmBlock:^(NSString *text) {
                                                                                                            [SPKFakeLocation renameSavedPlaceWithIdentifier:identifier toName:text ?: @""];
                                                                                                        }
                                                                                                         cancelBlock:nil];
                                                                       }];
    delete.image = [SPKAssetUtils menuIconNamed:@"trash"];
    delete.backgroundColor = [SPKUtils SPKColor_InstagramDestructive];
    delete.accessibilityLabel = @"Delete";
    rename.image = [SPKAssetUtils menuIconNamed:@"edit"];
    rename.backgroundColor = [SPKUtils SPKColor_InstagramTertiaryText];
    rename.accessibilityLabel = @"Rename";
    return [UISwipeActionsConfiguration configurationWithActions:@[ delete, rename ]];
}

@end
