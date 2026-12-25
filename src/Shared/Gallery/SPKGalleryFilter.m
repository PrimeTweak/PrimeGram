#import "SPKGalleryFilter.h"

#import "../../Utils.h"
#import "../UI/SPKMediaChrome.h"
#import "../UI/SPKSheet.h"
#import "SPKGalleryFile.h"
#import "SPKGalleryHiddenSources.h"
#import "SPKGalleryUserPickerViewController.h"

NSPredicate *SPKGalleryFolderPredicate(NSString *folderPath) {
    return folderPath.length > 0 ? [NSPredicate predicateWithFormat:@"folderPath == %@", folderPath]
                                 : [NSPredicate predicateWithFormat:@"folderPath == nil OR folderPath == ''"];
}

// A circle, on while its value is among the chosen ones.
static SPKSetting *SPKGalleryFilterCircle(NSString *title, NSString *iconName, NSMutableSet<NSNumber *> *chosen, NSInteger value, void (^change)(void)) {
    SPKSetting *circle = SPKSwitchSetting(title, iconName, @"");
    circle.switchValueProvider = ^BOOL {
        return [chosen containsObject:@(value)];
    };
    circle.switchChangeHandler = ^(BOOL isOn) {
        if (isOn)
            [chosen addObject:@(value)];
        else
            [chosen removeObject:@(value)];
        change();
    };
    return circle;
}

@implementation SPKGalleryFilter

- (instancetype)init {
    if ((self = [super init])) {
        _types = [NSMutableSet set];
        _sources = [NSMutableSet set];
        _usernames = [NSMutableSet set];
    }
    return self;
}

- (BOOL)isActive {
    return self.types.count > 0 || self.sources.count > 0 || self.usernames.count > 0 || self.favoritesOnly;
}

- (void)clear {
    [self.types removeAllObjects];
    [self.sources removeAllObjects];
    [self.usernames removeAllObjects];
    self.favoritesOnly = NO;
}

- (NSMutableArray<NSPredicate *> *)partsForAnyone {
    NSMutableArray<NSPredicate *> *parts = [NSMutableArray array];
    if (self.types.count > 0)
        [parts addObject:[NSPredicate predicateWithFormat:@"mediaType IN %@", self.types.allObjects]];
    if (self.sources.count > 0)
        [parts addObject:[NSPredicate predicateWithFormat:@"source IN %@", self.sources.allObjects]];
    if (self.favoritesOnly)
        [parts addObject:[NSPredicate predicateWithFormat:@"isFavorite == YES"]];
    return parts;
}

- (NSPredicate *)predicateForAnyone {
    NSArray<NSPredicate *> *parts = [self partsForAnyone];
    return parts.count > 0 ? [NSCompoundPredicate andPredicateWithSubpredicates:parts] : nil;
}

- (NSPredicate *)predicate {
    NSMutableArray<NSPredicate *> *parts = [self partsForAnyone];
    NSMutableArray<NSPredicate *> *people = [NSMutableArray array];
    for (NSString *username in self.usernames)
        [people addObject:[NSPredicate predicateWithFormat:@"sourceUsername ==[c] %@", username]];
    if (people.count > 0)
        [parts addObject:[NSCompoundPredicate orPredicateWithSubpredicates:people]];
    return parts.count > 0 ? [NSCompoundPredicate andPredicateWithSubpredicates:parts] : nil;
}

#pragma mark - Sheet

- (NSArray<SPKSetting *> *)typeCirclesWithChange:(void (^)(void))change {
    return @[
        SPKGalleryFilterCircle(@"Photos", @"photo", self.types, SPKGalleryMediaTypeImage, change),
        SPKGalleryFilterCircle(@"Videos", @"video", self.types, SPKGalleryMediaTypeVideo, change),
        SPKGalleryFilterCircle(@"Audio", @"audio", self.types, SPKGalleryMediaTypeAudio, change)
    ];
}

- (NSArray<SPKSetting *> *)sourceCirclesWithChange:(void (^)(void))change {
    NSMutableArray<SPKSetting *> *circles = [NSMutableArray array];
    for (NSNumber *source in [SPKGalleryFile allSources]) {
        if (!SPKGallerySourceIsHidden(source.integerValue))
            [circles addObject:SPKGalleryFilterCircle([SPKGalleryFile labelForSource:source.integerValue], [SPKGalleryFile symbolNameForSource:source.integerValue], self.sources, source.integerValue, change)];
    }
    return circles;
}

- (SPKSetting *)peopleRowWithPeople:(NSArray<NSString *> *)people change:(void (^)(void))change {
    SPKSetting *row = [SPKSetting buttonCellWithTitle:@"People" subtitle:nil icon:SPKSettingsIcon(@"users") action:^{
        [self presentPeople:people change:change];
    }];
    row.keepsPanel = YES;
    row.accessoryTextProvider = ^NSString * {
        NSUInteger count = self.usernames.count;
        return count == 0 ? @"Everyone" : count == 1 ? self.usernames.anyObject : [NSString stringWithFormat:@"%lu", (unsigned long)count];
    };
    row.hiddenProvider = ^BOOL {
        return people.count < 2;
    };
    return row;
}

// The list has its own sheet, to be as tall as the screen.
- (void)presentPeople:(NSArray<NSString *> *)people change:(void (^)(void))change {
    SPKGalleryUserPickerViewController *picker = [[SPKGalleryUserPickerViewController alloc] initWithUsernames:people selected:self.usernames];
    picker.selectionChanged = ^(NSSet<NSString *> *selected) {
        [self.usernames setSet:selected];
        change();
        SPKSettingsRefreshOpenPages();
    };
    UINavigationController *navigation = [[SPKChromeNavigationController alloc] initWithRootViewController:picker];
    navigation.modalPresentationStyle = UIModalPresentationPageSheet;
    navigation.sheetPresentationController.prefersGrabberVisible = YES;
    [SPKSettingsTopPresenter() presentViewController:navigation animated:YES completion:nil];
}

- (void)presentFromController:(UIViewController *)controller people:(NSArray<NSString *> *)people change:(void (^)(void))change {
    SPKSetting *favorites = SPKSwitchSetting(@"Favorites only", @"heart", @"");
    favorites.switchValueProvider = ^BOOL {
        return self.favoritesOnly;
    };
    favorites.switchChangeHandler = ^(BOOL isOn) {
        self.favoritesOnly = isOn;
        change();
    };
    SPKSetting *clear = SPKSheetAction(@"Clear filters", SPKSettingsIcon(@"xmark"), ^{
        [self clear];
        change();
    });
    clear.keepsPanel = YES;
    clear.tintColor = [SPKUtils SPKColor_InstagramDestructive];
    clear.hiddenProvider = ^BOOL {
        return !self.isActive;
    };

    NSArray<SPKSetting *> *types = [self typeCirclesWithChange:change], *sources = [self sourceCirclesWithChange:change];
    NSArray<SPKSetting *> *rows = @[ [self peopleRowWithPeople:people change:change], favorites, clear ];
    SPKPresentSheet(controller, @"Filter", nil, ^NSArray<NSDictionary *> * {
        return @[ SPKPanelCircles(@"Type", types), SPKPanelCircles(@"From", sources), SPKPanelIconRows(rows) ];
    });
}

@end
