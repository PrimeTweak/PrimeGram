#import "SPKInstantsSavedUsersViewController.h"

#import "../../Utils.h"
#import "../ActionButton/ActionButtonLookupUtils.h"
#import "../Gallery/SPKGalleryCoreDataStack.h"
#import "../Gallery/SPKGalleryFile.h"
#import "../Gallery/SPKGalleryLockViewController.h"
#import "../Gallery/SPKGalleryManager.h"
#import "../Gallery/SPKGalleryViewController.h"
#import "../Messages/SPKDirectUserResolver.h"
#import "../UI/SPKChrome.h"
#import "../UI/SPKMediaChrome.h"

/// One person, with how many Instants.
@interface SPKInstantsSavedUser : NSObject
@property (nonatomic, copy) NSString *username;
@property (nonatomic, copy, nullable) NSString *pk;
@property (nonatomic, assign) NSUInteger count;
@property (nonatomic, strong, nullable) NSDate *lastSaved;
@end

@implementation SPKInstantsSavedUser
@end

/// Reads only what the list needs.
static NSArray<SPKInstantsSavedUser *> *SPKInstantsSavedUsers(void) {
    NSManagedObjectContext *ctx = [SPKGalleryCoreDataStack shared].viewContext;
    if (!ctx)
        return @[];

    NSFetchRequest *request = [[NSFetchRequest alloc] initWithEntityName:@"SPKGalleryFile"];
    request.resultType = NSDictionaryResultType;
    request.propertiesToFetch = @[ @"sourceUsername", @"sourceUserPK", @"dateAdded" ];
    request.predicate = [NSPredicate predicateWithFormat:@"source == %@ AND sourceUsername != nil AND sourceUsername != %@",
                                                         @(SPKGallerySourceInstants), @""];

    NSArray<NSDictionary *> *rows = [ctx executeFetchRequest:request error:nil];
    if (rows.count == 0)
        return @[];

    // "Name" and "name" are the same person.
    NSMutableDictionary<NSString *, SPKInstantsSavedUser *> *byKey = [NSMutableDictionary dictionary];
    for (NSDictionary *row in rows) {
        NSString *username = [SPKStringFromValue(row[@"sourceUsername"])
            stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (username.length == 0)
            continue;

        NSString *key = username.lowercaseString;
        SPKInstantsSavedUser *entry = byKey[key];
        if (!entry) {
            entry = [SPKInstantsSavedUser new];
            entry.username = username;
            byKey[key] = entry;
        }
        entry.count++;
        if (entry.pk.length == 0)
            entry.pk = SPKStringFromValue(row[@"sourceUserPK"]);

        NSDate *dateAdded = [row[@"dateAdded"] isKindOfClass:NSDate.class] ? row[@"dateAdded"] : nil;
        if (dateAdded && (!entry.lastSaved || [dateAdded compare:entry.lastSaved] == NSOrderedDescending))
            entry.lastSaved = dateAdded;
    }

    // The latest saved first.
    return [byKey.allValues sortedArrayUsingComparator:^NSComparisonResult(SPKInstantsSavedUser *a, SPKInstantsSavedUser *b) {
        if (a.lastSaved && b.lastSaved && ![a.lastSaved isEqualToDate:b.lastSaved])
            return [b.lastSaved compare:a.lastSaved];
        if (a.lastSaved && !b.lastSaved)
            return NSOrderedAscending;
        if (!a.lastSaved && b.lastSaved)
            return NSOrderedDescending;
        return [a.username localizedCaseInsensitiveCompare:b.username];
    }];
}

@implementation SPKInstantsSavedUsersViewController

+ (void)presentFromViewController:(UIViewController *)presenter {
    if (!presenter)
        presenter = topMostController();
    while (presenter.presentedViewController)
        presenter = presenter.presentedViewController;
    if (!presenter)
        return;

    __weak UIViewController *weakPresenter = presenter;
    void (^present)(void) = ^{
        // The first screen may be gone after the lock.
        UIViewController *target = weakPresenter.view.window ? weakPresenter : topMostController();
        while (target.presentedViewController)
            target = target.presentedViewController;
        if (!target)
            return;
        SPKInstantsSavedUsersViewController *vc = [[SPKInstantsSavedUsersViewController alloc] init];
        UINavigationController *nav = [[SPKChromeNavigationController alloc] initWithRootViewController:vc];
        nav.modalPresentationStyle = UIModalPresentationPageSheet;
        [target presentViewController:nav animated:YES completion:nil];
    };

    // Same lock as the Gallery, asked first.
    SPKGalleryManager *manager = [SPKGalleryManager sharedManager];
    if (manager.isLockEnabled && !manager.isUnlocked) {
        [SPKGalleryLockViewController presentUnlockFromViewController:presenter
                                                          completion:^(BOOL success) {
                                                              if (success)
                                                                  present();
                                                          }];
    } else {
        present();
    }
}

- (instancetype)init {
    if ((self = [super init])) {
        self.title = @"Saved Instants";
        self.allowsDelete = NO;
        self.emptyTitle = @"No saved instants";
        self.emptySubtitle = @"Instants you save or auto-save show up here, grouped by who sent them.";
        self.emptySearchSubtitle = @"No accounts match your search.";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    SPKMediaChromeSetLeadingTopBarItems(self.navigationItem,
                                        @[ SPKMediaChromeTopBarButtonItem(@"xmark", self, @selector(spk_closeTapped)) ]);
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    // The numbers can have changed.
    [self reloadItems];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    // Locks again when it closes, like the Gallery.
    if ((self.isBeingDismissed || self.navigationController.isBeingDismissed) &&
        [SPKGalleryManager sharedManager].isLockEnabled) {
        [[SPKGalleryManager sharedManager] lockGallery];
    }
}

- (void)spk_closeTapped {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (NSArray<SPKUserListItem *> *)buildItems {
    NSMutableArray<SPKUserListItem *> *items = [NSMutableArray array];
    for (SPKInstantsSavedUser *user in SPKInstantsSavedUsers()) {
        SPKUserListItem *item = [SPKUserListItem new];
        item.pk = user.pk;
        item.title = [@"@" stringByAppendingString:user.username];
        item.subtitle = user.count == 1 ? @"1 instant"
                                        : [NSString stringWithFormat:@"%lu instants", (unsigned long)user.count];
        if (user.pk.length > 0)
            item.avatarURLString = spkDirectUserResolverProfilePicURLStringForPK(user.pk);
        item.representedObject = user;
        [items addObject:item];
    }
    return items;
}

- (void)didSelectItem:(SPKUserListItem *)item {
    SPKInstantsSavedUser *user = [item.representedObject isKindOfClass:SPKInstantsSavedUser.class] ? item.representedObject : nil;
    if (user.username.length == 0)
        return;
    // Opens in the same sheet, with a back button.
    SPKGalleryViewController *gallery =
        [SPKGalleryViewController galleryFilteredToSources:[NSSet setWithObject:@(SPKGallerySourceInstants)]
                                                usernames:[NSSet setWithObject:user.username]
                                                    title:item.title];
    [self.navigationController pushViewController:gallery animated:YES];
}

@end
