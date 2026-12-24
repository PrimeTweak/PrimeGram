#import "../UI/SPKDialog.h"
#import "SPKStoryAutoSave.h"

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
#import "SPKStoryContext.h"

static NSString *const kSPKStoryAutoSaveEnabledKey = @"stories_auto_save";
static NSString *const kSPKStoryAutoSaveFilterModeKey = @"stories_auto_save_filter_mode";

#pragma mark - Filter

// The list uses the number of each account.
SPKAutoSaveFilterConfig *SPKStoryAutoSaveFilterConfig(void) {
    static SPKAutoSaveFilterConfig *config = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        config = [SPKAutoSaveFilterConfig new];
        config.enabledKey = kSPKStoryAutoSaveEnabledKey;
        config.filterModeKey = kSPKStoryAutoSaveFilterModeKey;
        config.excludedKey = @"stories_auto_save_excluded";
        config.includedKey = @"stories_auto_save_included";
        config.identityField = @"pk";
        config.sortField = @"username";
        config.subjectPlural = @"users";
        config.ruleNotificationIdentifier = kSPKNotificationStoryAutoSaveUserRule;
    });
    return config;
}

BOOL SPKStoryAutoSaveAllUsersMode(void) {
    return SPKAutoSaveFilterAllMode(SPKStoryAutoSaveFilterConfig());
}

NSString *SPKStoryAutoSaveListTitle(void) {
    return SPKAutoSaveFilterListTitle(SPKStoryAutoSaveFilterConfig());
}

NSArray<NSDictionary *> *SPKStoryAutoSaveUserList(void) {
    return SPKAutoSaveFilterList(SPKStoryAutoSaveFilterConfig());
}

BOOL SPKStoryAutoSaveListContainsUser(NSString *pk) {
    return SPKAutoSaveFilterListContains(SPKStoryAutoSaveFilterConfig(), pk);
}

BOOL SPKStoryAutoSaveAppliesToUser(NSString *pk) {
    return SPKAutoSaveFilterApplies(SPKStoryAutoSaveFilterConfig(), pk);
}

void SPKStoryToggleAutoSaveForPK(NSString *pk, NSString *username, NSString *fullName, NSString *profilePicUrl) {
    if (pk.length == 0)
        return;
    NSMutableDictionary *entry = [NSMutableDictionary dictionary];
    entry[@"pk"] = pk;
    NSString *normalized = SPKAutoSaveFilterNormalizedUsername(username);
    if (normalized.length > 0)
        entry[@"username"] = normalized;
    entry[@"fullName"] = fullName ?: @"";
    if (profilePicUrl.length > 0)
        entry[@"profilePicUrl"] = profilePicUrl;
    SPKAutoSaveFilterToggleEntry(SPKStoryAutoSaveFilterConfig(), entry);
}

#pragma mark - Auto-saver

// What was already checked, saved or not.
static NSMutableSet<NSString *> *SPKStoryAutoSaveSessionKeys(void) {
    static NSMutableSet<NSString *> *keys = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        keys = [NSMutableSet set];
    });
    return keys;
}

void SPKStoryAutoSaveViewerSessionDidEnd(void) {
    [SPKStoryAutoSaveSessionKeys() removeAllObjects];
}

void SPKStoryAutoSaveConsiderOverlay(UIView *overlayView) {
    if (!overlayView)
        return;
    if (![SPKUtils getBoolPref:kSPKStoryAutoSaveEnabledKey])
        return;

    // Remembered, so it is quick the next time.
    SPKStoryContext *context = SPKStoryContextFromOverlay(overlayView);
    if (!context.media)
        return;

    NSString *mediaID = SPKStoryMediaIdentifierForContext(context);
    if (mediaID.length == 0)
        return;

    NSMutableSet<NSString *> *sessionKeys = SPKStoryAutoSaveSessionKeys();
    if ([sessionKeys containsObject:mediaID])
        return;

    NSString *userPK = SPKStoryUserPKFromMediaObject(context.media);
    if (!SPKStoryAutoSaveAppliesToUser(userPK)) {
        [sessionKeys addObject:mediaID];
        return;
    }

    // Noted first, so it is saved once.
    [sessionKeys addObject:mediaID];

    NSString *username = SPKStoryUsernameForContext(context);
    NSURL *videoURL = nil;
    SPKGallerySaveMetadata *metadata = nil;
    if (!SPKResolveGalleryDownloadForMedia(context.media, SPKActionButtonSourceStories, username,
                                           NULL, &videoURL, &metadata)) {
        return;
    }
    BOOL isVideo = (videoURL != nil);

    // For the previous sessions.
    SPKGalleryMediaType mediaType = isVideo ? SPKGalleryMediaTypeVideo : SPKGalleryMediaTypeImage;
    SPKDownloadDestination destination = SPKAutoSaveDestination();
    if ([SPKDownloadDuplicatePolicy destinationContainsMediaForMetadata:metadata
                                                              mediaType:mediaType
                                                            destination:destination]) {
        return;
    }

    if (!SPKAutoSaveSubmitMedia(context.media, SPKActionButtonSourceStories, username, kSPKNotificationStoryAutoSave)) {
        // Not saved, so it can be tried again.
        [sessionKeys removeObject:mediaID];
    }
}

#pragma mark - Current-user rule (story action menu)

static BOOL SPKStoryAutoSaveResolveCurrentUser(SPKStoryContext *context, NSString **outUsername, NSString **outPK) {
    NSString *username = SPKStoryUsernameForContext(context);
    if (username.length == 0)
        return NO;
    NSString *pk = SPKStoryUserPKFromMediaObject(context.media);
    if (pk.length == 0)
        return NO;
    if (outUsername)
        *outUsername = username;
    if (outPK)
        *outPK = pk;
    return YES;
}

BOOL SPKStoryAutoSaveAppliesToCurrentUser(SPKStoryContext *context) {
    NSString *pk = nil;
    if (!SPKStoryAutoSaveResolveCurrentUser(context, NULL, &pk) || pk.length == 0)
        return NO;
    return SPKStoryAutoSaveAppliesToUser(pk);
}

// With everyone saved, the list leaves people out; otherwise it names them.
NSString *SPKStoryAutoSaveCurrentUserActionTitle(SPKStoryContext *context) {
    NSString *pk = nil;
    if (!SPKStoryAutoSaveResolveCurrentUser(context, NULL, &pk))
        return nil;
    return SPKStoryAutoSaveAppliesToCurrentUser(context) ? @"Stop auto-saving stories" : @"Auto-save stories";
}

NSString *SPKStoryAutoSaveCurrentUserConfirmationTitle(SPKStoryContext *context) {
    return SPKStoryAutoSaveCurrentUserActionTitle(context);
}

NSString *SPKStoryAutoSaveCurrentUserConfirmationMessage(SPKStoryContext *context) {
    NSString *username = nil;
    NSString *pk = nil;
    if (!SPKStoryAutoSaveResolveCurrentUser(context, &username, &pk))
        return nil;
    return SPKStoryAutoSaveAppliesToUser(pk)
               ? [NSString stringWithFormat:@"Stories from @%@ stop being saved automatically.", username]
               : [NSString stringWithFormat:@"Every story @%@ posts is saved automatically.", username];
}

BOOL SPKStoryToggleAutoSaveCurrentUser(SPKStoryContext *context, NSString **notificationTitle, NSString **notificationSubtitle) {
    NSString *username = nil;
    NSString *pk = nil;
    if (!SPKStoryAutoSaveResolveCurrentUser(context, &username, &pk))
        return NO;

    BOOL appliedBefore = SPKStoryAutoSaveAppliesToUser(pk);
    NSString *fullName = SPKStoryFullNameForContext(context);
    // The picture is found later.
    NSString *profilePicUrl = spkDirectUserResolverProfilePicURLStringForPK(pk);

    SPKStoryToggleAutoSaveForPK(pk, username, fullName, profilePicUrl);

    // The story on screen is checked again.
    if (!appliedBefore) {
        NSString *mediaID = SPKStoryMediaIdentifierForContext(context);
        if (mediaID.length > 0)
            [SPKStoryAutoSaveSessionKeys() removeObject:mediaID];
        SPKStoryAutoSaveConsiderOverlay(context.overlayView);
    }

    if (notificationTitle) {
        *notificationTitle = appliedBefore
                                 ? [NSString stringWithFormat:@"Auto-save off for @%@", username]
                                 : [NSString stringWithFormat:@"Auto-save on for @%@", username];
    }
    if (notificationSubtitle)
        *notificationSubtitle = SPKStoryAutoSaveListTitle();
    return YES;
}

#pragma mark - Auto-save users list

@interface SPKStoryAutoSaveUsersViewController : SPKAutoSaveFilterListViewController
@end

@implementation SPKStoryAutoSaveUsersViewController

- (instancetype)init {
    if ((self = [super initWithConfig:SPKStoryAutoSaveFilterConfig()])) {
        BOOL allUsers = SPKStoryAutoSaveAllUsersMode();
        self.showsAddButton = YES;
        self.infoText = allUsers
                            ? @"Filter mode is All users, so every story you watch is saved except from users in this "
                              @"list. Stories you already have are skipped, so re-watching never saves one twice."
                            : @"Filter mode is Selected users, so only stories from users in this list are saved. "
                              @"Stories you already have are skipped, so re-watching never saves one twice.";
        self.emptyTitle = @"No users yet";
        self.emptySubtitle = allUsers
                                 ? @"Add users whose stories should never be auto-saved."
                                 : @"Add users whose stories should be saved automatically as you watch them.";
    }
    return self;
}

- (NSString *)removalDisplayNameForEntry:(NSDictionary *)entry {
    NSString *username = SPKStringFromValue(entry[@"username"]);
    return username.length > 0 ? [@"@" stringByAppendingString:username] : nil;
}

- (NSArray<SPKUserListItem *> *)buildItems {
    NSMutableArray<SPKUserListItem *> *items = [NSMutableArray array];
    for (NSDictionary *entry in SPKStoryAutoSaveUserList()) {
        NSString *username = entry[@"username"];
        NSString *pk = [entry[@"pk"] isKindOfClass:[NSString class]] ? entry[@"pk"] : nil;
        NSString *fullName = entry[@"fullName"];
        NSString *profilePicUrl = entry[@"profilePicUrl"];
        if (profilePicUrl.length == 0 && pk.length > 0)
            profilePicUrl = spkDirectUserResolverProfilePicURLStringForPK(pk);

        SPKUserListItem *item = [SPKUserListItem new];
        item.pk = pk;
        item.title = username.length ? [@"@" stringByAppendingString:username] : @"Unknown user";
        item.subtitle = fullName.length ? fullName : nil;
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
                                                         message:@"Enter the Instagram username whose stories should be auto-saved."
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

                                      NSString *pk = SPKStringFromValue(user[@"pk"] ?: user[@"id"]);
                                      if (pk.length == 0) {
                                          [strongSelf presentError:@"Could not resolve this user's Instagram ID."];
                                          return;
                                      }
                                      NSString *resolvedUsername = SPKStringFromValue(user[@"username"]) ?: username;
                                      NSString *fullName = SPKStringFromValue(user[@"full_name"] ?: user[@"fullName"]) ?: @"";
                                      NSString *profilePicUrl = SPKStringFromValue(user[@"profile_pic_url"] ?: user[@"profile_pic_url_hd"]);

                                      NSString *message = fullName.length > 0
                                                              ? [NSString stringWithFormat:@"@%@ (%@)", resolvedUsername, fullName]
                                                              : [@"@" stringByAppendingString:resolvedUsername];

                                      [SPKDialog presentFromController:strongSelf
                                                                                    title:@"Auto-save stories"
                                                                                  message:message
                                                                                  actions:@[
                                                                                      [SPKDialogAction actionWithTitle:@"Cancel"
                                                                                                                  style:SPKDialogActionStyleCancel
                                                                                                                handler:nil],
                                                                                      [SPKDialogAction actionWithTitle:@"Add"
                                                                                                                  style:SPKDialogActionStyleDefault
                                                                                                                handler:^{
                                                                                                                    [strongSelf addResolvedUserPK:pk username:resolvedUsername fullName:fullName profilePicUrl:profilePicUrl];
                                                                                                                }],
                                                                                  ]];
                                   }];
}

- (void)addResolvedUserPK:(NSString *)pk username:(NSString *)username fullName:(NSString *)fullName profilePicUrl:(NSString *)profilePicUrl {
    if (SPKStoryAutoSaveListContainsUser(pk))
        return;
    SPKStoryToggleAutoSaveForPK(pk, username, fullName, profilePicUrl);
    SPKNotify(kSPKNotificationStoryAutoSaveUserRule,
              [NSString stringWithFormat:@"Added @%@", username],
              SPKStoryAutoSaveListTitle(),
              @"circle_check_filled",
              SPKNotificationToneSuccess);
    [self reloadItems];
}

@end

UIViewController *SPKStoryAutoSaveListViewController(void) {
    return [[SPKStoryAutoSaveUsersViewController alloc] init];
}

NSString *SPKStoryAutoSaveSettingsSummary(void) {
    return SPKAutoSaveFilterSummary(SPKStoryAutoSaveFilterConfig());
}
