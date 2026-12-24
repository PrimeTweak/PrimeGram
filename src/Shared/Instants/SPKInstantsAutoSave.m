#import "../UI/SPKDialog.h"
#import "SPKInstantsAutoSave.h"

#import "../../Networking/SPKInstagramAPI.h"
#import "../../Utils.h"
#import "../ActionButton/ActionButtonCore.h"
#import "../ActionButton/ActionButtonLookupUtils.h"
#import "../AutoSave/SPKAutoSave.h"
#import "../AutoSave/SPKAutoSaveFilter.h"
#import "../Downloads/SPKDownloadDuplicatePolicy.h"
#import "../Downloads/SPKDownloadTypes.h"
#import "../Gallery/SPKGalleryFile.h"
#import "../Gallery/SPKGallerySaveMetadata.h"
#import "../Messages/SPKDirectUserResolver.h"
#import "../UI/SPKIGAlertPresenter.h"
#import "../UI/SPKNotificationCenter.h"
#import "../UI/SPKUserListViewController.h"

static NSString *const kSPKInstantsAutoSaveEnabledKey = @"instants_auto_save";

#pragma mark - Filter

SPKAutoSaveFilterConfig *SPKInstantsAutoSaveFilterConfig(void) {
    static SPKAutoSaveFilterConfig *config = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        config = [SPKAutoSaveFilterConfig new];
        config.enabledKey = kSPKInstantsAutoSaveEnabledKey;
        config.filterModeKey = @"instants_auto_save_filter_mode";
        config.excludedKey = @"instants_auto_save_excluded";
        config.includedKey = @"instants_auto_save_included";
        config.identityField = @"username";
        config.sortField = @"username";
        config.subjectPlural = @"users";
        config.ruleNotificationIdentifier = kSPKNotificationInstantsAutoSaveUserRule;
    });
    return config;
}

BOOL SPKInstantsAutoSaveAllUsersMode(void) {
    return SPKAutoSaveFilterAllMode(SPKInstantsAutoSaveFilterConfig());
}

NSString *SPKInstantsAutoSaveListTitle(void) {
    return SPKAutoSaveFilterListTitle(SPKInstantsAutoSaveFilterConfig());
}

BOOL SPKInstantsAutoSaveAppliesToUsername(NSString *username) {
    return SPKAutoSaveFilterApplies(SPKInstantsAutoSaveFilterConfig(), username);
}

NSString *SPKInstantsAutoSaveSettingsSummary(void) {
    return SPKAutoSaveFilterSummary(SPKInstantsAutoSaveFilterConfig());
}

#pragma mark - Current-user rule (action menu)

static NSMutableSet<NSString *> *SPKInstantsAutoSaveSessionKeys(void);

/// Finds the full name and picture of a username added from the viewer.
static void SPKInstantsAutoSaveEnrichEntryForUsername(NSString *username) {
    NSString *normalized = SPKAutoSaveFilterNormalizedUsername(username);
    if (normalized.length == 0)
        return;

    SPKAutoSaveFilterConfig *config = SPKInstantsAutoSaveFilterConfig();
    for (NSDictionary *entry in SPKAutoSaveFilterList(config)) {
        if ([SPKAutoSaveFilterNormalizedUsername(entry[@"username"]) isEqualToString:normalized]) {
            // Already known.
            if (SPKStringFromValue(entry[@"pk"]).length > 0)
                return;
            break;
        }
    }

    [SPKInstagramAPI resolveUserForUsername:normalized
                                 completion:^(NSDictionary *user, NSError *error) {
                                     if (![user isKindOfClass:[NSDictionary class]] || error)
                                         return;
                                     NSString *pk = SPKStringFromValue(user[@"pk"] ?: user[@"id"]);
                                     NSString *fullName = SPKStringFromValue(user[@"full_name"] ?: user[@"fullName"]);
                                     NSString *profilePicUrl = SPKStringFromValue(user[@"profile_pic_url"] ?: user[@"profile_pic_url_hd"]);
                                     if (pk.length == 0 && fullName.length == 0 && profilePicUrl.length == 0)
                                         return;

                                     dispatch_async(dispatch_get_main_queue(), ^{
                                         // Read again, since the list can have changed
                                         // meanwhile.
                                         NSArray<NSDictionary *> *current = SPKAutoSaveFilterList(config);
                                         NSMutableArray<NSDictionary *> *updated = [NSMutableArray arrayWithCapacity:current.count];
                                         BOOL changed = NO;
                                         for (NSDictionary *entry in current) {
                                             if (!changed && [SPKAutoSaveFilterNormalizedUsername(entry[@"username"]) isEqualToString:normalized]) {
                                                 NSMutableDictionary *enriched = [entry mutableCopy];
                                                 if (pk.length > 0)
                                                     enriched[@"pk"] = pk;
                                                 if (fullName.length > 0)
                                                     enriched[@"fullName"] = fullName;
                                                 if (profilePicUrl.length > 0)
                                                     enriched[@"profilePicUrl"] = profilePicUrl;
                                                 [updated addObject:enriched.copy];
                                                 changed = YES;
                                                 continue;
                                             }
                                             [updated addObject:entry];
                                         }
                                         if (changed)
                                             SPKAutoSaveFilterSetList(config, updated);
                                     });
                                 }];
}

// With everyone saved, the list leaves people out; otherwise it names them.
NSString *SPKInstantsAutoSaveActionTitleForUsername(NSString *username) {
    NSString *normalized = SPKAutoSaveFilterNormalizedUsername(username);
    if (normalized.length == 0)
        return nil;
    return SPKInstantsAutoSaveAppliesToUsername(normalized) ? @"Stop auto-saving Instants" : @"Auto-save Instants";
}

NSString *SPKInstantsAutoSaveConfirmationTitleForUsername(NSString *username) {
    return SPKInstantsAutoSaveActionTitleForUsername(username);
}

NSString *SPKInstantsAutoSaveConfirmationMessageForUsername(NSString *username) {
    NSString *normalized = SPKAutoSaveFilterNormalizedUsername(username);
    if (normalized.length == 0)
        return nil;
    return SPKInstantsAutoSaveAppliesToUsername(normalized)
               ? [NSString stringWithFormat:@"Instants from @%@ are no longer saved as you open them.", normalized]
               : [NSString stringWithFormat:@"Every instant from @%@ is saved as you open it.", normalized];
}

BOOL SPKInstantsToggleAutoSaveForUsername(NSString *username,
                                          NSString **notificationTitle,
                                          NSString **notificationSubtitle) {
    NSString *normalized = SPKAutoSaveFilterNormalizedUsername(username);
    if (normalized.length == 0)
        return NO;

    BOOL appliedBefore = SPKInstantsAutoSaveAppliesToUsername(normalized);
    // The username is enough; the rest comes later.
    BOOL listed = SPKAutoSaveFilterToggleEntry(SPKInstantsAutoSaveFilterConfig(), @{@"username" : normalized});
    if (listed)
        SPKInstantsAutoSaveEnrichEntryForUsername(normalized);

    // The Instant on screen must be checked again.
    if (!appliedBefore)
        [SPKInstantsAutoSaveSessionKeys() removeAllObjects];

    if (notificationTitle) {
        *notificationTitle = appliedBefore
                                 ? [NSString stringWithFormat:@"Auto-save off for @%@", normalized]
                                 : [NSString stringWithFormat:@"Auto-save on for @%@", normalized];
    }
    if (notificationSubtitle)
        *notificationSubtitle = SPKInstantsAutoSaveListTitle();
    return YES;
}

#pragma mark - Auto-saver

// The Instants already checked, saved or not.
static NSMutableSet<NSString *> *SPKInstantsAutoSaveSessionKeys(void) {
    static NSMutableSet<NSString *> *keys = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        keys = [NSMutableSet set];
    });
    return keys;
}

void SPKInstantsAutoSaveViewerSessionDidEnd(void) {
    [SPKInstantsAutoSaveSessionKeys() removeAllObjects];
}

void SPKInstantsAutoSaveConsiderSnap(id snap, NSString *username, NSString *snapKey) {
    if (!snap)
        return;
    if (![SPKUtils getBoolPref:kSPKInstantsAutoSaveEnabledKey])
        return;

    NSString *normalized = SPKAutoSaveFilterNormalizedUsername(username);
    if (normalized.length == 0)
        return;

    if (snapKey.length == 0)
        return;

    NSMutableSet<NSString *> *sessionKeys = SPKInstantsAutoSaveSessionKeys();
    if ([sessionKeys containsObject:snapKey])
        return;

    if (!SPKInstantsAutoSaveAppliesToUsername(normalized)) {
        [sessionKeys addObject:snapKey];
        return;
    }

    // Noted first, so it is saved once.
    [sessionKeys addObject:snapKey];

    NSURL *photoURL = nil;
    NSURL *videoURL = nil;
    SPKGallerySaveMetadata *metadata = nil;
    if (!SPKResolveGalleryDownloadForMedia(snap, SPKActionButtonSourceInstants, normalized,
                                           &photoURL, &videoURL, &metadata)) {
        return;
    }

    // For the previous sessions.
    SPKGalleryMediaType mediaType = videoURL ? SPKGalleryMediaTypeVideo : SPKGalleryMediaTypeImage;
    SPKDownloadDestination destination = SPKAutoSaveDestination();
    if ([SPKDownloadDuplicatePolicy destinationContainsMediaForMetadata:metadata
                                                              mediaType:mediaType
                                                            destination:destination]) {
        return;
    }

    if (!SPKAutoSaveSubmitMedia(snap, SPKActionButtonSourceInstants, normalized, kSPKNotificationInstantsAutoSave)) {
        // Not saved, so it can be tried again.
        [sessionKeys removeObject:snapKey];
    }
}

#pragma mark - Auto-save users list

@interface SPKInstantsAutoSaveUsersViewController : SPKAutoSaveFilterListViewController
@end

@implementation SPKInstantsAutoSaveUsersViewController

- (instancetype)init {
    if ((self = [super initWithConfig:SPKInstantsAutoSaveFilterConfig()])) {
        BOOL allUsers = SPKInstantsAutoSaveAllUsersMode();
        self.showsAddButton = YES;
        self.infoText = allUsers
                            ? @"Filter mode is All users, so every instant you open is saved except from users in this "
                              @"list. Instants you already have are skipped."
                            : @"Filter mode is Selected users, so only instants from users in this list are saved. "
                              @"Instants you already have are skipped.";
        self.emptyTitle = @"No users yet";
        self.emptySubtitle = allUsers
                                 ? @"Add users whose instants should never be auto-saved, here or from the instant "
                                   @"action menu."
                                 : @"Add users whose instants should be saved automatically as you open them, here or "
                                   @"from the instant action menu.";
    }
    return self;
}

- (NSString *)removalDisplayNameForEntry:(NSDictionary *)entry {
    NSString *username = SPKStringFromValue(entry[@"username"]);
    return username.length > 0 ? [@"@" stringByAppendingString:username] : nil;
}

- (NSArray<SPKUserListItem *> *)buildItems {
    NSMutableArray<SPKUserListItem *> *items = [NSMutableArray array];
    for (NSDictionary *entry in SPKAutoSaveFilterList(self.config)) {
        NSString *username = SPKStringFromValue(entry[@"username"]);
        NSString *pk = SPKStringFromValue(entry[@"pk"]);
        NSString *fullName = SPKStringFromValue(entry[@"fullName"]);
        NSString *profilePicUrl = SPKStringFromValue(entry[@"profilePicUrl"]);
        if (profilePicUrl.length == 0 && pk.length > 0)
            profilePicUrl = spkDirectUserResolverProfilePicURLStringForPK(pk);

        SPKUserListItem *item = [SPKUserListItem new];
        item.pk = pk;
        item.title = username.length > 0 ? [@"@" stringByAppendingString:username] : @"Unknown user";
        item.subtitle = fullName.length > 0 ? fullName : nil;
        item.avatarURLString = profilePicUrl;
        item.representedObject = entry;
        [items addObject:item];
    }
    return items;
}

- (void)presentError:(NSString *)message {
    [SPKDialog presentFromController:self
                                                  title:@"Unable to add user"
                                                message:message
                                                actions:@[ [SPKDialogAction actionWithTitle:@"OK" style:SPKDialogActionStyleCancel handler:nil] ]];
}

- (void)didTapAdd {
    __weak typeof(self) weakSelf = self;
    [SPKDialog presentTextInputFromController:self
                                                           title:@"Add user"
                                                         message:@"Enter the Instagram username whose instants should be auto-saved."
                                                     placeholder:@"username"
                                                     initialText:nil
                                                 autocapitalized:NO
                                                    confirmTitle:@"Search"
                                                     cancelTitle:@"Cancel"
                                                    confirmStyle:SPKDialogActionStyleDefault
                                                    confirmBlock:^(NSString *text) {
                                                        [weakSelf lookupUsername:text];
                                                    }
                                                     cancelBlock:nil];
}

// Only for the picture and to find a wrong name. The entry works without it.
- (void)lookupUsername:(NSString *)rawUsername {
    NSString *username = [SPKUtils usernameFromUserInput:rawUsername];
    if (username.length == 0) {
        [self presentError:@"Invalid username"];
        return;
    }

    __weak typeof(self) weakSelf = self;
    [SPKInstagramAPI resolveUserForUsername:username
                                  completion:^(NSDictionary *user, NSError *error) {
                                      __strong typeof(weakSelf) strongSelf = weakSelf;
                                      if (!strongSelf)
                                          return;
                                      if (![user isKindOfClass:[NSDictionary class]] || error) {
                                          [strongSelf presentError:[NSString stringWithFormat:@"User '%@' was not found.", username]];
                                          return;
                                      }

                                      NSString *resolvedUsername = SPKStringFromValue(user[@"username"]) ?: username;
                                      NSString *fullName = SPKStringFromValue(user[@"full_name"] ?: user[@"fullName"]) ?: @"";
                                      NSString *message = fullName.length > 0
                                                              ? [NSString stringWithFormat:@"@%@ (%@)", resolvedUsername, fullName]
                                                              : [@"@" stringByAppendingString:resolvedUsername];
                                      NSMutableDictionary *entry = [@{@"username" : resolvedUsername, @"fullName" : fullName} mutableCopy];
                                      NSString *pk = SPKStringFromValue(user[@"pk"] ?: user[@"id"]);
                                      if (pk.length > 0)
                                          entry[@"pk"] = pk;
                                      NSString *profilePicUrl = SPKStringFromValue(user[@"profile_pic_url"] ?: user[@"profile_pic_url_hd"]);
                                      if (profilePicUrl.length > 0)
                                          entry[@"profilePicUrl"] = profilePicUrl;

                                      [SPKDialog presentFromController:strongSelf
                                                                                    title:@"Auto-save Instants"
                                                                                  message:message
                                                                                  actions:@[
                                                                                      [SPKDialogAction actionWithTitle:@"Cancel"
                                                                                                                  style:SPKDialogActionStyleCancel
                                                                                                                handler:nil],
                                                                                      [SPKDialogAction actionWithTitle:@"Add"
                                                                                                                  style:SPKDialogActionStyleDefault
                                                                                                                handler:^{
                                                                                                                    [strongSelf addResolvedEntry:entry.copy username:resolvedUsername];
                                                                                                                }],
                                                                                  ]];
                                  }];
}

- (void)addResolvedEntry:(NSDictionary *)entry username:(NSString *)username {
    if (SPKAutoSaveFilterListContains(self.config, username))
        return;
    SPKAutoSaveFilterToggleEntry(self.config, entry);
    SPKNotify(kSPKNotificationInstantsAutoSaveUserRule,
              [NSString stringWithFormat:@"Added @%@", username],
              SPKInstantsAutoSaveListTitle(),
              @"circle_check_filled",
              SPKNotificationToneSuccess);
    [self reloadItems];
}

@end

UIViewController *SPKInstantsAutoSaveListViewController(void) {
    return [[SPKInstantsAutoSaveUsersViewController alloc] init];
}
