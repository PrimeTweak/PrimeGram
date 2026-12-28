#import "SPKStoryLocalSeen.h"
#import "SPKStoryContext.h"


#import "../../InstagramHeaders.h"
#import "../../Settings/SPKSetting.h"
#import "../../Utils.h"
#import "../ActionButton/ActionButtonLookupUtils.h"
#import "../Messages/SPKDirectUserResolver.h"
#import "../UI/SPKDialog.h"
#import "../UI/SPKMediaChrome.h"
#import "../UI/SPKUserListViewController.h"

// Marks a story as seen on this phone, the way Instagram does, without telling its author. The
// previous date is kept, to undo it.

static NSString *const kSPKStoryLocalSeenRecordsKey = @"stories_local_seen_reels";
static NSString *const kSPKStoryLocalSeenPreviousDateKey = @"previousDate";
static NSString *const kSPKStoryLocalSeenMediaIdsKey = @"mediaIds";
static NSString *const kSPKStoryLocalSeenUpdatedKey = @"updatedAt";
static NSString *const kSPKStoryLocalSeenOwnerPKKey = @"ownerPK";
static NSString *const kSPKStoryLocalSeenUsernameKey = @"username";
// Kept one day more than the story.
static const NSTimeInterval kSPKStoryLocalSeenRecordLifetime = 48 * 60 * 60;

BOOL SPKStoryLocalSeenEnabled(void) {
    return SPKStoryManualSeenEnabled() && [SPKUtils getBoolPref:@"stories_manual_seen_keep_local"];
}

static id SPKStoryLocalSeenObject(id target, NSString *selectorName) {
    SEL selector = NSSelectorFromString(selectorName);
    if (!target || ![target respondsToSelector:selector])
        return nil;
    return ((id (*)(id, SEL))objc_msgSend)(target, selector);
}

static NSString *SPKStoryLocalSeenMediaID(id item) {
    id mediaID = SPKStoryLocalSeenObject(item, @"mediaId");
    if ([mediaID isKindOfClass:NSString.class] && [mediaID length] > 0)
        return mediaID;
    id pk = SPKStoryLocalSeenObject(item, @"pk");
    if ([pk isKindOfClass:NSNumber.class])
        pk = [pk stringValue];
    if (![pk isKindOfClass:NSString.class] || [pk length] == 0)
        return nil;
    // The number of the story, without the account.
    return [pk componentsSeparatedByString:@"_"].firstObject;
}

static NSString *SPKStoryLocalSeenReelPK(id sectionController) {
    NSString *reelPK = SPKStoryLocalSeenObject(SPKStoryLocalSeenObject(sectionController, @"viewModel"), @"reelPK");
    return [reelPK isKindOfClass:NSString.class] && reelPK.length > 0 ? reelPK : nil;
}

static IGStorySeenStateStore *SPKStoryLocalSeenStore(void) {
    id store = SPKStoryLocalSeenObject([SPKUtils activeUserSession], @"storySeenStateStore");
    return [store isKindOfClass:NSClassFromString(@"IGStorySeenStateStore")] ? store : nil;
}

static IGStoryPogSeenStateStore *SPKStoryLocalSeenPogStore(IGStorySeenStateStore *store) {
    id pogStore = store ? [SPKUtils getIvarForObj:store name:"_pogSeenStateStore"] : nil;
    return [pogStore respondsToSelector:@selector(setLatestSeenMediaDateForceUpdate:forReelPK:)] ? pogStore : nil;
}

#pragma mark - Records

// Only for a person: a highlight is always gray.
static BOOL SPKStoryLocalSeenIsUserReel(NSString *reelPK) {
    if (reelPK.length == 0)
        return NO;
    return [reelPK rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location == NSNotFound;
}

static NSString *SPKStoryLocalSeenAccountPK(void) {
    return [SPKUtils currentUserPK];
}

static NSString *SPKStoryLocalSeenRecordKey(NSString *accountPK, NSString *reelPK) {
    return [NSString stringWithFormat:@"%@|%@", accountPK, reelPK];
}

// The same storage for all accounts, since each entry names its own.
static NSMutableDictionary<NSString *, NSDictionary *> *SPKStoryLocalSeenRecords(void) {
    NSDictionary *stored = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kSPKStoryLocalSeenRecordsKey];
    NSMutableDictionary *records = [NSMutableDictionary dictionary];
    NSDate *cutoff = [NSDate dateWithTimeIntervalSinceNow:-kSPKStoryLocalSeenRecordLifetime];
    [stored enumerateKeysAndObjectsUsingBlock:^(NSString *key, NSDictionary *record, BOOL *stop) {
        if (![key isKindOfClass:NSString.class] || ![record isKindOfClass:NSDictionary.class])
            return;
        // Leaves out anything else.
        NSRange separator = [key rangeOfString:@"|"];
        if (separator.location == NSNotFound || !SPKStoryLocalSeenIsUserReel([key substringFromIndex:NSMaxRange(separator)]))
            return;
        NSDate *updatedAt = record[kSPKStoryLocalSeenUpdatedKey];
        if ([updatedAt isKindOfClass:NSDate.class] && [updatedAt compare:cutoff] == NSOrderedAscending)
            return;
        records[key] = record;
    }];
    return records;
}

static void SPKStoryLocalSeenSaveRecords(NSDictionary *records) {
    if (records.count > 0)
        [[NSUserDefaults standardUserDefaults] setObject:records forKey:kSPKStoryLocalSeenRecordsKey];
    else
        [[NSUserDefaults standardUserDefaults] removeObjectForKey:kSPKStoryLocalSeenRecordsKey];
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:SPKSettingAccessoryTextDidChangeNotification object:nil];
    });
}

#pragma mark - Marking

void SPKStoryLocalSeenMarkItem(id sectionController, id item) {
    NSString *accountPK = SPKStoryLocalSeenAccountPK();
    NSString *reelPK = SPKStoryLocalSeenReelPK(sectionController);
    if (reelPK && !SPKStoryLocalSeenIsUserReel(reelPK))
        return;
    NSString *mediaID = SPKStoryLocalSeenMediaID(item);
    IGStorySeenStateStore *store = SPKStoryLocalSeenStore();
    IGStoryPogSeenStateStore *pogStore = SPKStoryLocalSeenPogStore(store);
    id mediaStore = store ? [SPKUtils getIvarForObj:store name:"_mediaSeenStateStore"] : nil;
    NSDate *takenAt = SPKStoryLocalSeenObject(item, @"takenAtDate");
    if (accountPK.length == 0 || !reelPK || !mediaID || !pogStore || ![mediaStore respondsToSelector:@selector(setSeenMediaId:forReelPK:)] ||
        ![takenAt isKindOfClass:NSDate.class]) {
        return;
    }

    NSMutableDictionary *records = SPKStoryLocalSeenRecords();
    NSString *recordKey = SPKStoryLocalSeenRecordKey(accountPK, reelPK);
    NSMutableDictionary *record = [records[recordKey] mutableCopy];
    if (!record) {
        record = [NSMutableDictionary dictionary];
        NSDate *previousDate = [pogStore latestSeenMediaDateForReelPK:reelPK];
        if ([previousDate isKindOfClass:NSDate.class])
            record[kSPKStoryLocalSeenPreviousDateKey] = previousDate;
    }
    // Whose stories they are, for the list.
    NSString *ownerPK = SPKStoryUserPKFromMediaObject(item);
    NSString *username = SPKUsernameFromMediaObject(item);
    if (ownerPK.length > 0)
        record[kSPKStoryLocalSeenOwnerPKKey] = ownerPK;
    if (username.length > 0)
        record[kSPKStoryLocalSeenUsernameKey] = username;
    NSMutableOrderedSet *mediaIDs = [NSMutableOrderedSet orderedSetWithArray:record[kSPKStoryLocalSeenMediaIdsKey] ?: @[]];
    [mediaIDs addObject:mediaID];
    record[kSPKStoryLocalSeenMediaIdsKey] = mediaIDs.array;
    record[kSPKStoryLocalSeenUpdatedKey] = [NSDate date];
    records[recordKey] = record;

    // The date only moves forward.
    @try {
        [store addSeenDateForStoryItem:item reelPK:reelPK];
        [pogStore setLatestSeenMediaDate:takenAt forReelPK:reelPK];
        [mediaStore setSeenMediaId:mediaID forReelPK:reelPK];
    } @catch (NSException *exception) {
        SPKLog(@"Stories", @"Could not mark a story as seen: %@", exception.reason);
        return;
    }
    SPKStoryLocalSeenSaveRecords(records);
}

void SPKStoryLocalSeenNoteItemSent(id sectionController, id item) {
    NSString *accountPK = SPKStoryLocalSeenAccountPK();
    NSString *reelPK = SPKStoryLocalSeenReelPK(sectionController);
    NSString *mediaID = SPKStoryLocalSeenMediaID(item);
    if (accountPK.length == 0 || !reelPK || !mediaID)
        return;

    NSMutableDictionary *records = SPKStoryLocalSeenRecords();
    NSString *recordKey = SPKStoryLocalSeenRecordKey(accountPK, reelPK);
    NSMutableDictionary *record = [records[recordKey] mutableCopy];
    if (!record)
        return;

    // Its author knows, so it cannot be undone.
    NSMutableArray *mediaIDs = [record[kSPKStoryLocalSeenMediaIdsKey] mutableCopy] ?: [NSMutableArray array];
    [mediaIDs removeObject:mediaID];
    NSDate *takenAt = SPKStoryLocalSeenObject(item, @"takenAtDate");
    NSDate *previousDate = record[kSPKStoryLocalSeenPreviousDateKey];
    if ([takenAt isKindOfClass:NSDate.class] && (!previousDate || [takenAt compare:previousDate] == NSOrderedDescending))
        record[kSPKStoryLocalSeenPreviousDateKey] = takenAt;

    if (mediaIDs.count == 0) {
        [records removeObjectForKey:recordKey];
    } else {
        record[kSPKStoryLocalSeenMediaIdsKey] = mediaIDs;
        record[kSPKStoryLocalSeenUpdatedKey] = [NSDate date];
        records[recordKey] = record;
    }
    SPKStoryLocalSeenSaveRecords(records);
}

#pragma mark - Reset

static NSArray<NSString *> *SPKStoryLocalSeenRecordKeysForAccount(NSDictionary *records, NSString *accountPK) {
    if (accountPK.length == 0)
        return @[];
    NSString *prefix = [accountPK stringByAppendingString:@"|"];
    NSMutableArray *keys = [NSMutableArray array];
    for (NSString *key in records) {
        if ([key hasPrefix:prefix])
            [keys addObject:key];
    }
    return keys;
}

NSUInteger SPKStoryLocalSeenUserCount(void) {
    return SPKStoryLocalSeenRecordKeysForAccount(SPKStoryLocalSeenRecords(), SPKStoryLocalSeenAccountPK()).count;
}

// Makes these stories unseen again, for this account only.
static void SPKStoryLocalSeenResetRecordKeys(NSArray<NSString *> *keys) {
    NSString *accountPK = SPKStoryLocalSeenAccountPK();
    IGStorySeenStateStore *store = SPKStoryLocalSeenStore();
    IGStoryPogSeenStateStore *pogStore = SPKStoryLocalSeenPogStore(store);
    if (accountPK.length == 0 || !pogStore) {
        return;
    }

    NSString *prefix = [accountPK stringByAppendingString:@"|"];
    NSMutableDictionary *records = SPKStoryLocalSeenRecords();
    for (NSString *key in keys) {
        NSDictionary *record = records[key];
        if (!record || ![key hasPrefix:prefix])
            continue;
        NSString *reelPK = [key substringFromIndex:prefix.length];
        // Never seen before: a very old date.
        NSDate *previousDate = record[kSPKStoryLocalSeenPreviousDateKey] ?: [NSDate distantPast];
        NSArray *mediaIDs = record[kSPKStoryLocalSeenMediaIdsKey] ?: @[];
        @try {
            // The rings update by themselves.
            [pogStore setLatestSeenMediaDateForceUpdate:previousDate forReelPK:reelPK];
            // A list without order is expected here.
            [store removeSeenMediaIds:[NSSet setWithArray:mediaIDs] forReelPk:reelPK];
        } @catch (NSException *exception) {
            SPKLog(@"Stories", @"Could not reset a story: %@", exception.reason);
        }
        [records removeObjectForKey:key];
    }
    @try {
        [pogStore archive];
    } @catch (NSException *exception) {
        SPKLog(@"Stories", @"Could not save the reset stories: %@", exception.reason);
    }
    SPKStoryLocalSeenSaveRecords(records);
}

#pragma mark - List

@interface SPKStoryLocalSeenUsersViewController : SPKUserListViewController
@property (nonatomic, strong) UIBarButtonItem *resetAllItem;
@end

@implementation SPKStoryLocalSeenUsersViewController

- (instancetype)init {
    if ((self = [super init])) {
        self.title = @"Grayed-out stories";
        self.emptyTitle = @"No stories yet";
        self.emptySubtitle = @"Stories you watch with Gray out watched stories show up here.";
        self.emptyIconName = @"empty";
    }
    return self;
}

- (NSArray<UIBarButtonItem *> *)additionalTrailingBarItems {
    self.resetAllItem = SPKMediaChromeTopBarButtonItemWithTint(@"trash", self, @selector(spk_resetAllTapped), [SPKUtils SPKColor_InstagramDestructive],
                                                               @"Reset grayed-out stories");
    return @[ self.resetAllItem ];
}

- (NSArray<SPKUserListItem *> *)buildItems {
    NSDictionary *records = SPKStoryLocalSeenRecords();
    NSMutableArray<SPKUserListItem *> *items = [NSMutableArray array];
    for (NSString *key in SPKStoryLocalSeenRecordKeysForAccount(records, SPKStoryLocalSeenAccountPK())) {
        NSDictionary *record = records[key];
        NSString *ownerPK = record[kSPKStoryLocalSeenOwnerPKKey];
        NSString *username = record[kSPKStoryLocalSeenUsernameKey];
        NSUInteger storyCount = [record[kSPKStoryLocalSeenMediaIdsKey] count];

        SPKUserListItem *item = [SPKUserListItem new];
        item.pk = ownerPK;
        item.title = username.length ? [@"@" stringByAppendingString:username] : @"Unknown user";
        item.subtitle = [NSString stringWithFormat:(storyCount == 1 ? @"%lu story" : @"%lu stories"), (unsigned long)storyCount];
        item.avatarURLString = spkDirectUserResolverProfilePicURLStringForPK(ownerPK);
        item.representedObject = key;
        [items addObject:item];
    }
    return items;
}

- (void)listDidUpdateItemCount:(NSUInteger)count {
    self.resetAllItem.enabled = count > 0;
}

// Only the stories of this person.
- (void)didDeleteItem:(SPKUserListItem *)item {
    if ([item.representedObject isKindOfClass:NSString.class])
        SPKStoryLocalSeenResetRecordKeys(@[ item.representedObject ]);
    [self reloadItems];
}

- (void)spk_resetAllTapped {
    __weak typeof(self) weakSelf = self;
    [SPKDialog presentFromController:self
                               title:@"Reset grayed-out stories"
                             message:@"Every story you turned gray looks unseen again. This can't be undone."
                             actions:@[
                                 [SPKDialogAction actionWithTitle:@"Cancel" style:SPKDialogActionStyleCancel handler:nil],
                                 [SPKDialogAction actionWithTitle:@"Reset"
                                                            style:SPKDialogActionStyleDestructive
                                                          handler:^{
                                                              SPKStoryLocalSeenResetRecordKeys(SPKStoryLocalSeenRecordKeysForAccount(SPKStoryLocalSeenRecords(), SPKStoryLocalSeenAccountPK()));
                                                              [weakSelf reloadItems];
                                                          }],
                             ]];
}

@end

UIViewController *SPKStoryLocalSeenListViewController(void) {
    return [[SPKStoryLocalSeenUsersViewController alloc] init];
}
