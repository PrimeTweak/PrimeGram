#import "SPKGallerySort.h"

#import "../UI/SPKSheet.h"

NSArray<NSSortDescriptor *> *SPKGallerySortDescriptors(SPKGallerySortMode mode, BOOL groupsByType) {
    NSMutableArray<NSSortDescriptor *> *descriptors = [NSMutableArray array];
    if (groupsByType)
        [descriptors addObject:[NSSortDescriptor sortDescriptorWithKey:@"mediaType" ascending:YES]];

    switch (mode) {
    case SPKGallerySortModeDateAddedDesc:
    case SPKGallerySortModeTypeAsc:
    case SPKGallerySortModeTypeDesc:
        [descriptors addObject:[NSSortDescriptor sortDescriptorWithKey:@"dateAdded" ascending:NO]];
        break;
    case SPKGallerySortModeDateAddedAsc:
        [descriptors addObject:[NSSortDescriptor sortDescriptorWithKey:@"dateAdded" ascending:YES]];
        break;
    case SPKGallerySortModeNameAsc:
    case SPKGallerySortModeNameDesc:
        [descriptors addObject:[NSSortDescriptor sortDescriptorWithKey:@"relativePath" ascending:mode == SPKGallerySortModeNameAsc selector:@selector(localizedCaseInsensitiveCompare:)]];
        break;
    case SPKGallerySortModeSizeDesc:
    case SPKGallerySortModeSizeAsc:
        [descriptors addObject:[NSSortDescriptor sortDescriptorWithKey:@"fileSize" ascending:mode == SPKGallerySortModeSizeAsc]];
        break;
    }
    return descriptors;
}

void SPKGalleryPresentSort(UIViewController *controller, SPKGallerySortMode mode, BOOL groupsByType, void (^change)(SPKGallerySortMode mode, BOOL groupsByType)) {
    NSMutableArray<NSArray<NSString *> *> *orders = [NSMutableArray array];
    for (NSString *title in @[ @"Newest first", @"Oldest first", @"Name A-Z", @"Name Z-A", @"Largest first", @"Smallest first" ])
        [orders addObject:@[ title, @(orders.count).stringValue ]];

    __block SPKGallerySortMode pickedMode = mode;
    __block BOOL groups = groupsByType;
    SPKSetting *order = SPKSheetChoice(@"Sort", orders, @(mode).stringValue, ^(NSString *value) {
        pickedMode = (SPKGallerySortMode)value.integerValue;
        change(pickedMode, groups);
    });
    SPKSetting *grouping = SPKSwitchSetting(@"Group by type", @"photo_gallery", @"");
    grouping.switchValueProvider = ^BOOL {
        return groups;
    };
    grouping.switchChangeHandler = ^(BOOL isOn) {
        groups = isOn;
        change(pickedMode, groups);
    };
    SPKPresentSheet(controller, @"Sort", nil, ^NSArray<NSDictionary *> * {
        return @[ SPKTopicSection(@"", @[ order, grouping ], nil) ];
    });
}
