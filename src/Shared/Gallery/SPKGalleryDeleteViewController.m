#import "../../Shared/UI/SPKDialog.h"
#import "SPKGalleryDeleteViewController.h"
#import "../../AssetUtils.h"
#import "../../Settings/SPKSettingsViewController.h"
#import "../../Utils.h"
#import "SPKGalleryCoreDataStack.h"
#import "SPKGalleryFile.h"

typedef NS_ENUM(NSInteger, SPKGalleryDeleteSection) {
    SPKGalleryDeleteSectionGlobal = 0,
    SPKGalleryDeleteSectionType,
    SPKGalleryDeleteSectionSource,
    SPKGalleryDeleteSectionUser,
    SPKGalleryDeleteSectionCount
};

@interface SPKGalleryDeleteAction : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *iconName;
@property (nonatomic, strong, nullable) NSPredicate *predicate;
@property (nonatomic, copy, nullable) NSString *successTitle;
@property (nonatomic, assign) BOOL navigatesToUsers;
@end

@implementation SPKGalleryDeleteAction
@end

@interface SPKGalleryDeleteUserItem : NSObject
@property (nonatomic, copy) NSString *displayName;
@property (nonatomic, copy, nullable) NSString *username;
@property (nonatomic, assign) NSInteger count;
@end

@implementation SPKGalleryDeleteUserItem
@end

@interface SPKGalleryDeleteViewController ()
@property (nonatomic, assign) SPKGalleryDeletePageMode mode;
@property (nonatomic, strong) NSArray<NSArray<SPKGalleryDeleteAction *> *> *sections;
@property (nonatomic, strong) NSArray<SPKGalleryDeleteUserItem *> *users;
@property (nonatomic, strong) NSDictionary<NSString *, NSNumber *> *countCache;
@end

@implementation SPKGalleryDeleteViewController

- (UIView *)selectionBackgroundView {
    UIView *view = [[UIView alloc] initWithFrame:CGRectZero];
    view.backgroundColor = [SPKUtils SPKColor_InstagramPressedBackground];
    return view;
}

- (instancetype)initWithMode:(SPKGalleryDeletePageMode)mode {
    if ((self = [super initWithStyle:UITableViewStyleGrouped])) {
        _mode = mode;
        _countCache = @{};
        _sections = @[];
        _users = @[];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.mode == SPKGalleryDeletePageModeRoot ? @"Delete files" : @"Delete by user";
    self.view.backgroundColor = [SPKUtils SPKColor_InstagramBackground];
    self.tableView.backgroundColor = [SPKUtils SPKColor_InstagramBackground];
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.tintColor = [SPKUtils SPKColor_InstagramBlue];
    [self reloadDataModel];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadDataModel];
    [self.tableView reloadData];
}

- (SPKGalleryDeleteAction *)actionWithTitle:(NSString *)title
                                   iconName:(NSString *)iconName
                                  predicate:(nullable NSPredicate *)predicate
                               successTitle:(nullable NSString *)successTitle {
    SPKGalleryDeleteAction *action = [SPKGalleryDeleteAction new];
    action.title = title;
    action.iconName = iconName;
    action.predicate = predicate;
    action.successTitle = successTitle;
    return action;
}

- (void)reloadDataModel {
    if (self.mode == SPKGalleryDeletePageModeUsers) {
        [self reloadUsers];
        return;
    }

    self.sections = @[
        @[ [self actionWithTitle:@"Delete all files" iconName:@"trash" predicate:nil successTitle:@"All files deleted"] ],
        @[
            [self actionWithTitle:@"Delete all images"
                         iconName:@"photo"
                        predicate:[NSPredicate predicateWithFormat:@"mediaType == %d", SPKGalleryMediaTypeImage]
                     successTitle:@"Images deleted"],
            [self actionWithTitle:@"Delete all videos"
                         iconName:@"video"
                        predicate:[NSPredicate predicateWithFormat:@"mediaType == %d", SPKGalleryMediaTypeVideo]
                     successTitle:@"Videos deleted"],
            [self actionWithTitle:@"Delete all audio"
                         iconName:@"audio"
                        predicate:[NSPredicate predicateWithFormat:@"mediaType == %d", SPKGalleryMediaTypeAudio]
                     successTitle:@"Audio deleted"]
        ],
        @[
            [self actionWithTitle:@"Delete feed posts"
                         iconName:@"feed"
                        predicate:[NSPredicate predicateWithFormat:@"source == %d", SPKGallerySourceFeed]
                     successTitle:@"Feed posts deleted"],
            [self actionWithTitle:@"Delete stories"
                         iconName:@"story"
                        predicate:[NSPredicate predicateWithFormat:@"source == %d", SPKGallerySourceStories]
                     successTitle:@"Stories deleted"],
            [self actionWithTitle:@"Delete Reels"
                         iconName:@"reels"
                        predicate:[NSPredicate predicateWithFormat:@"source == %d", SPKGallerySourceReels]
                     successTitle:@"Reels deleted"],
            [self actionWithTitle:@"Delete thumbnails"
                         iconName:@"photo_gallery"
                        predicate:[NSPredicate predicateWithFormat:@"source == %d", SPKGallerySourceThumbnail]
                     successTitle:@"Thumbnails deleted"],
            [self actionWithTitle:@"Delete DM media"
                         iconName:@"messages"
                        predicate:[NSPredicate predicateWithFormat:@"source == %d", SPKGallerySourceDMs]
                     successTitle:@"DM media deleted"],
            [self actionWithTitle:@"Delete profile pictures"
                         iconName:@"user_circle"
                        predicate:[NSPredicate predicateWithFormat:@"source == %d", SPKGallerySourceProfile]
                     successTitle:@"Profile pictures deleted"],
            [self actionWithTitle:@"Delete Instants"
                         iconName:@"instants"
                        predicate:[NSPredicate predicateWithFormat:@"source == %d", SPKGallerySourceInstants]
                     successTitle:@"Instants deleted"],
            [self actionWithTitle:@"Delete audio page media"
                         iconName:@"audio_page"
                        predicate:[NSPredicate predicateWithFormat:@"source == %d", SPKGallerySourceAudioPage]
                     successTitle:@"Audio page media deleted"],
            [self actionWithTitle:@"Delete comment media"
                         iconName:@"comment"
                        predicate:[NSPredicate predicateWithFormat:@"source == %d", SPKGallerySourceComments]
                     successTitle:@"Comment media deleted"]
        ],
        @[]
    ];

    SPKGalleryDeleteAction *usersAction = [self actionWithTitle:@"Delete by user" iconName:@"users" predicate:nil successTitle:nil];
    usersAction.navigatesToUsers = YES;
    self.sections = @[
        self.sections[0],
        self.sections[1],
        self.sections[2],
        @[ usersAction ]
    ];

    [self rebuildCountCache];
}

- (void)rebuildCountCache {
    NSManagedObjectContext *ctx = [SPKGalleryCoreDataStack shared].viewContext;
    NSMutableDictionary<NSString *, NSNumber *> *counts = [NSMutableDictionary dictionary];
    for (NSArray<SPKGalleryDeleteAction *> *section in self.sections) {
        for (SPKGalleryDeleteAction *action in section) {
            if (action.navigatesToUsers) {
                continue;
            }
            NSFetchRequest *req = [[NSFetchRequest alloc] initWithEntityName:@"SPKGalleryFile"];
            req.predicate = action.predicate;
            NSInteger count = [ctx countForFetchRequest:req error:nil];
            counts[action.title] = @(MAX(count, 0));
        }
    }

    NSFetchRequest *distinctReq = [[NSFetchRequest alloc] initWithEntityName:@"SPKGalleryFile"];
    distinctReq.resultType = NSDictionaryResultType;
    distinctReq.propertiesToFetch = @[ @"sourceUsername" ];
    distinctReq.returnsDistinctResults = YES;
    NSArray<NSDictionary *> *rows = [ctx executeFetchRequest:distinctReq error:nil] ?: @[];
    NSInteger userCount = 0;
    for (__unused NSDictionary *row in rows) {
        userCount += 1;
    }
    counts[@"Delete by user"] = @(userCount);
    self.countCache = counts;
}

- (void)reloadUsers {
    NSManagedObjectContext *ctx = [SPKGalleryCoreDataStack shared].viewContext;
    NSFetchRequest *req = [[NSFetchRequest alloc] initWithEntityName:@"SPKGalleryFile"];
    NSArray<SPKGalleryFile *> *files = [ctx executeFetchRequest:req error:nil] ?: @[];

    NSMutableDictionary<NSString *, SPKGalleryDeleteUserItem *> *items = [NSMutableDictionary dictionary];
    for (SPKGalleryFile *file in files) {
        NSString *username = [file.sourceUsername stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSString *key = username.length > 0 ? username : @"__unknown__";
        SPKGalleryDeleteUserItem *item = items[key];
        if (!item) {
            item = [SPKGalleryDeleteUserItem new];
            item.username = username.length > 0 ? username : nil;
            item.displayName = username.length > 0 ? username : @"Unknown user";
            items[key] = item;
        }
        item.count += 1;
    }

    self.users = [[items allValues] sortedArrayUsingComparator:^NSComparisonResult(SPKGalleryDeleteUserItem *lhs, SPKGalleryDeleteUserItem *rhs) {
        return [lhs.displayName localizedCaseInsensitiveCompare:rhs.displayName];
    }];
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (self.mode == SPKGalleryDeletePageModeUsers) {
        return nil;
    }
    switch (section) {
    case SPKGalleryDeleteSectionGlobal:
        return nil;
    case SPKGalleryDeleteSectionType:
        return @"Delete by type";
    case SPKGalleryDeleteSectionSource:
        return @"Delete by source";
    case SPKGalleryDeleteSectionUser:
        return @"Delete by user";
    }
    return nil;
}

// The settings pages' template: their headers, and bands between groups.
- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    return SPKSettingsSectionHeaderView([self tableView:tableView titleForHeaderInSection:section], section, nil, NULL);
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return SPKSettingsSectionHeaderHeight([self tableView:tableView viewForHeaderInSection:section], section, tableView);
}

- (UIView *)tableView:(UITableView *)tableView viewForFooterInSection:(NSInteger)section {
    return SPKSettingsGroupBandView();
}

- (CGFloat)tableView:(UITableView *)tableView heightForFooterInSection:(NSInteger)section {
    return SPKSettingsGroupBandHeight();
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.mode == SPKGalleryDeletePageModeUsers ? 1 : self.sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (self.mode == SPKGalleryDeletePageModeUsers) {
        return self.users.count;
    }
    return self.sections[section].count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"cell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"cell"];
    }
    cell.backgroundColor = [SPKUtils SPKColor_InstagramBackground];
    cell.selectedBackgroundView = [self selectionBackgroundView];
    cell.textLabel.textColor = [SPKUtils SPKColor_InstagramDestructive];
    cell.detailTextLabel.text = nil;
    cell.detailTextLabel.textColor = [SPKUtils SPKColor_InstagramSecondaryText];
    cell.detailTextLabel.font = SPKSettingsValueFont();
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.imageView.tintColor = [SPKUtils SPKColor_InstagramDestructive];

    if (self.mode == SPKGalleryDeletePageModeUsers) {
        SPKGalleryDeleteUserItem *item = self.users[indexPath.row];
        cell.textLabel.text = item.displayName;
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%ld", (long)item.count];
        cell.imageView.image = [SPKAssetUtils instagramIconNamed:@"user" pointSize:24.0];
        return cell;
    }

    SPKGalleryDeleteAction *action = self.sections[indexPath.section][indexPath.row];
    cell.textLabel.text = action.title;
    NSNumber *count = self.countCache[action.title];
    if (count) {
        cell.detailTextLabel.text = count.integerValue > 0 ? [NSString stringWithFormat:@"%ld", (long)count.integerValue] : nil;
    }
    cell.imageView.image = [SPKAssetUtils instagramIconNamed:action.iconName pointSize:24.0];
    cell.accessoryType = action.navigatesToUsers ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];

    if (self.mode == SPKGalleryDeletePageModeUsers) {
        SPKGalleryDeleteUserItem *item = self.users[indexPath.row];
        NSPredicate *predicate = item.username.length > 0
                                     ? [NSPredicate predicateWithFormat:@"sourceUsername == %@", item.username]
                                     : [NSPredicate predicateWithFormat:@"sourceUsername == nil OR sourceUsername == ''"];
        NSString *title = [NSString stringWithFormat:@"Delete %@?", item.displayName];
        [self confirmDeleteWithTitle:title predicate:predicate successTitle:@"User files deleted"];
        return;
    }

    SPKGalleryDeleteAction *action = self.sections[indexPath.section][indexPath.row];
    if (action.navigatesToUsers) {
        SPKGalleryDeleteViewController *vc = [[SPKGalleryDeleteViewController alloc] initWithMode:SPKGalleryDeletePageModeUsers];
        vc.onDidDelete = self.onDidDelete;
        [self.navigationController pushViewController:vc animated:YES];
        return;
    }

    [self confirmDeleteWithTitle:action.title predicate:action.predicate successTitle:action.successTitle ?: @"Files deleted"];
}

- (void)confirmDeleteWithTitle:(NSString *)title predicate:(nullable NSPredicate *)predicate successTitle:(NSString *)successTitle {
    NSManagedObjectContext *ctx = [SPKGalleryCoreDataStack shared].viewContext;
    NSFetchRequest *req = [[NSFetchRequest alloc] initWithEntityName:@"SPKGalleryFile"];
    req.predicate = predicate;
    NSArray<SPKGalleryFile *> *files = [ctx executeFetchRequest:req error:nil] ?: @[];
    if (files.count == 0) {
        SPKNotify(kSPKNotificationGalleryBulkDelete, @"No files to delete", nil, @"error_filled", SPKNotificationToneError);
        return;
    }

    NSString *message = [NSString stringWithFormat:@"This will permanently remove %ld file%@.", (long)files.count, files.count == 1 ? @"" : @"s"];
    [SPKDialog presentFromController:self
                                                  title:title
                                                message:message
                                                actions:@[
                                                    [SPKDialogAction actionWithTitle:@"Cancel"
                                                                                style:SPKDialogActionStyleCancel
                                                                              handler:nil],
                                                    [SPKDialogAction actionWithTitle:@"Delete"
                                                                                style:SPKDialogActionStyleDestructive
                                                                              handler:^{
                                                                                  NSFileManager *fm = [NSFileManager defaultManager];
                                                                                  for (SPKGalleryFile *file in files) {
                                                                                      NSString *filePath = file.filePath;
                                                                                      if ([fm fileExistsAtPath:filePath]) {
                                                                                          [fm removeItemAtPath:filePath error:nil];
                                                                                      }
                                                                                      NSString *thumbPath = file.thumbnailPath;
                                                                                      if ([fm fileExistsAtPath:thumbPath]) {
                                                                                          [fm removeItemAtPath:thumbPath error:nil];
                                                                                      }
                                                                                      [ctx deleteObject:file];
                                                                                  }
                                                                                  [ctx save:nil];
                                                                                  [self reloadDataModel];
                                                                                  [self.tableView reloadData];
                                                                                  if (self.onDidDelete) {
                                                                                      self.onDidDelete();
                                                                                  }
                                                                                  SPKNotify(kSPKNotificationGalleryBulkDelete, successTitle, nil, @"circle_check_filled", SPKNotificationToneSuccess);
                                                                              }],
                                                ]];
}

@end
