#import "SPKGalleryDeleteViewController.h"

#import <CoreData/CoreData.h>

#import "../../Settings/SPKTopicSettingsSupport.h"
#import "../../Utils.h"
#import "../UI/SPKDialog.h"
#import "SPKGalleryCoreDataStack.h"
#import "SPKGalleryFile.h"

// The number of files and their size.
@interface SPKGalleryDeleteTotal : NSObject
@property (nonatomic, assign) NSInteger count;
@property (nonatomic, assign) long long size;
@end

@implementation SPKGalleryDeleteTotal

- (NSString *)text {
    return [NSString stringWithFormat:@"%ld · %@", (long)self.count, [NSByteCountFormatter stringFromByteCount:self.size countStyle:NSByteCountFormatterCountStyleFile]];
}

@end

@interface SPKGalleryDeleteViewController ()
// YES for the page with one row per person.
@property (nonatomic, assign) BOOL listsPeople;
@end

@implementation SPKGalleryDeleteViewController

- (instancetype)init {
    return [super initWithTitle:@"Delete files" sections:@[]];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadRows];
}

- (void)reloadRows {
    [self replaceSections:self.listsPeople ? [self peopleSections] : [self mainSections]];
}

#pragma mark - Totals

// The totals for each value of a field, counted without loading the files.
- (NSDictionary<id, SPKGalleryDeleteTotal *> *)totalsByField:(NSString *)field {
    NSExpressionDescription *count = [NSExpressionDescription new];
    count.name = @"count";
    count.expression = [NSExpression expressionForFunction:@"count:" arguments:@[ [NSExpression expressionForKeyPath:@"mediaType"] ]];
    count.expressionResultType = NSInteger64AttributeType;
    NSExpressionDescription *size = [NSExpressionDescription new];
    size.name = @"size";
    size.expression = [NSExpression expressionForFunction:@"sum:" arguments:@[ [NSExpression expressionForKeyPath:@"fileSize"] ]];
    size.expressionResultType = NSInteger64AttributeType;

    NSFetchRequest *request = [[NSFetchRequest alloc] initWithEntityName:@"SPKGalleryFile"];
    request.resultType = NSDictionaryResultType;
    request.propertiesToGroupBy = @[ field ];
    request.propertiesToFetch = @[ field, count, size ];
    NSMutableDictionary<id, SPKGalleryDeleteTotal *> *totals = [NSMutableDictionary dictionary];
    for (NSDictionary *row in [[SPKGalleryCoreDataStack shared].viewContext executeFetchRequest:request error:nil]) {
        id value = row[field] ?: @"";
        SPKGalleryDeleteTotal *total = totals[value] ?: [SPKGalleryDeleteTotal new];
        total.count += [row[@"count"] integerValue];
        total.size += [row[@"size"] longLongValue];
        totals[value] = total;
    }
    return totals;
}

#pragma mark - Rows

- (SPKSetting *)rowWithTitle:(NSString *)title icon:(NSString *)iconName total:(SPKGalleryDeleteTotal *)total predicate:(NSPredicate *)predicate question:(NSString *)question {
    __weak typeof(self) weakSelf = self;
    SPKSetting *row = [SPKSetting buttonCellWithTitle:title subtitle:nil icon:SPKSettingsIcon(iconName) action:^{
        [weakSelf askToDeleteFilesMatching:predicate count:total.count question:question];
    }];
    row.trailingIcon = SPKSettingsIcon(@"trash");
    row.accessoryTextProvider = ^NSString * {
        return total.text;
    };
    return row;
}

- (NSArray<NSDictionary *> *)mainSections {
    NSDictionary<id, SPKGalleryDeleteTotal *> *byType = [self totalsByField:@"mediaType"];
    SPKGalleryDeleteTotal *everything = [SPKGalleryDeleteTotal new];
    for (SPKGalleryDeleteTotal *total in byType.allValues) {
        everything.count += total.count;
        everything.size += total.size;
    }
    if (everything.count == 0)
        return @[ SPKTopicSection(@"", @[ [SPKSetting staticCellWithTitle:@"No files in the Gallery" subtitle:@"" icon:nil] ], nil) ];

    NSMutableArray<SPKSetting *> *types = [NSMutableArray array];
    for (NSArray *type in @[
             @[ @(SPKGalleryMediaTypeImage), @"Photos", @"photo", @"photo", @"photos" ],
             @[ @(SPKGalleryMediaTypeVideo), @"Videos", @"video", @"video", @"videos" ],
             @[ @(SPKGalleryMediaTypeAudio), @"Audio", @"audio", @"audio file", @"audio files" ]
         ]) {
        SPKGalleryDeleteTotal *total = byType[type[0]];
        if (total)
            [types addObject:[self rowWithTitle:type[1] icon:type[2] total:total predicate:[NSPredicate predicateWithFormat:@"mediaType == %@", type[0]] question:[NSString stringWithFormat:@"Delete %ld %@", (long)total.count, total.count == 1 ? type[3] : type[4]]]];
    }

    NSDictionary<id, SPKGalleryDeleteTotal *> *bySource = [self totalsByField:@"source"];
    NSMutableArray<SPKSetting *> *sources = [NSMutableArray array];
    for (NSNumber *source in [SPKGalleryFile allSources]) {
        if (bySource[source])
            [sources addObject:[self rowWithName:[SPKGalleryFile labelForSource:source.integerValue] icon:[SPKGalleryFile symbolNameForSource:source.integerValue] total:bySource[source] predicate:[NSPredicate predicateWithFormat:@"source == %@", source]]];
    }

    __weak typeof(self) weakSelf = self;
    SPKSetting *people = [SPKSetting buttonCellWithTitle:@"People" subtitle:nil icon:SPKSettingsIcon(@"users") action:^{
        [weakSelf openPeople];
    }];
    NSUInteger peopleCount = [self totalsByField:@"sourceUsername"].count;
    people.accessoryTextProvider = ^NSString * {
        return [NSString stringWithFormat:@"%lu", (unsigned long)peopleCount];
    };

    SPKSetting *all = [self rowWithTitle:@"Delete everything" icon:@"trash" total:everything predicate:nil question:@"Delete everything"];
    all.trailingIcon = nil;
    all.userInfo = @{ @"hidesDisclosure" : @YES };
    all.tintColor = [SPKUtils SPKColor_InstagramDestructive];
    all.iconTintColor = all.tintColor;
    return @[ SPKTopicSection(@"Type", types, nil), SPKTopicSection(@"From", sources, nil), SPKTopicSection(@"", @[ people ], nil), SPKTopicSection(@"", @[ all ], nil) ];
}

- (SPKSetting *)rowWithName:(NSString *)name icon:(NSString *)iconName total:(SPKGalleryDeleteTotal *)total predicate:(NSPredicate *)predicate {
    return [self rowWithTitle:name icon:iconName total:total predicate:predicate question:[NSString stringWithFormat:@"Delete %ld file%@ from %@", (long)total.count, total.count == 1 ? @"" : @"s", name]];
}

- (NSArray<NSDictionary *> *)peopleSections {
    NSDictionary<id, SPKGalleryDeleteTotal *> *totals = [self totalsByField:@"sourceUsername"];
    NSMutableArray<SPKSetting *> *rows = [NSMutableArray array];
    for (NSString *username in [totals.allKeys sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)]) {
        BOOL isKnown = username.length > 0;
        NSPredicate *predicate = isKnown ? [NSPredicate predicateWithFormat:@"sourceUsername == %@", username]
                                         : [NSPredicate predicateWithFormat:@"sourceUsername == nil OR sourceUsername == ''"];
        [rows addObject:[self rowWithName:isKnown ? username : @"Unknown user" icon:@"user" total:totals[username] predicate:predicate]];
    }
    return @[ SPKTopicSection(@"", rows, nil) ];
}

- (void)openPeople {
    SPKGalleryDeleteViewController *people = [SPKGalleryDeleteViewController new];
    people.title = @"People";
    people.listsPeople = YES;
    people.onDidDelete = self.onDidDelete;
    [self.navigationController pushViewController:people animated:YES];
}

#pragma mark - Deletion

- (void)askToDeleteFilesMatching:(NSPredicate *)predicate count:(NSInteger)count question:(NSString *)question {
    [SPKDialog presentFromController:self
                               title:question
                             message:count == 1 ? @"It leaves the Gallery for good." : @"They leave the Gallery for good."
                             actions:@[
                                 [SPKDialogAction actionWithTitle:@"Cancel" style:SPKDialogActionStyleCancel handler:nil],
                                 [SPKDialogAction actionWithTitle:@"Delete" style:SPKDialogActionStyleDestructive handler:^{
                                     [self deleteFilesMatching:predicate];
                                 }]
                             ]];
}

- (void)deleteFilesMatching:(NSPredicate *)predicate {
    NSManagedObjectContext *context = [SPKGalleryCoreDataStack shared].viewContext;
    NSFetchRequest *request = [[NSFetchRequest alloc] initWithEntityName:@"SPKGalleryFile"];
    request.predicate = predicate;
    NSArray<SPKGalleryFile *> *files = [context executeFetchRequest:request error:nil];
    for (SPKGalleryFile *file in files) {
        [[NSFileManager defaultManager] removeItemAtPath:file.filePath error:nil];
        [[NSFileManager defaultManager] removeItemAtPath:file.thumbnailPath error:nil];
        [context deleteObject:file];
    }
    [context save:nil];
    [self reloadRows];
    if (self.onDidDelete)
        self.onDidDelete();
    SPKNotify(kSPKNotificationGalleryBulkDelete, [NSString stringWithFormat:@"Deleted %lu file%@", (unsigned long)files.count, files.count == 1 ? @"" : @"s"], nil, @"circle_check_filled", SPKNotificationToneSuccess);
}

@end
