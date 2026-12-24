#import "SPKDirectAutoSave.h"

#import "../../Utils.h"
#import "../ActionButton/ActionButtonCore.h"
#import "../ActionButton/ActionButtonLookupUtils.h"
#import "../AutoSave/SPKAutoSave.h"
#import "../AutoSave/SPKAutoSaveFilter.h"
#import "../Downloads/SPKDownloadDuplicatePolicy.h"
#import "../Downloads/SPKDownloadTypes.h"
#import "../Gallery/SPKGalleryFile.h"
#import "../Gallery/SPKGallerySaveMetadata.h"
#import "../UI/SPKIGAlertPresenter.h"
#import "../UI/SPKNotificationCenter.h"
#import "../UI/SPKUserListViewController.h"
#import "SPKDirectAddThreadPrompt.h"
#import "SPKDirectSeenContext.h"
#import "SPKDirectUserResolver.h"

static NSString *const kSPKDirectAutoSaveEnabledKey = @"msgs_auto_save";

#pragma mark - Filter

SPKAutoSaveFilterConfig *SPKDirectAutoSaveFilterConfig(void) {
    static SPKAutoSaveFilterConfig *config = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        config = [SPKAutoSaveFilterConfig new];
        config.enabledKey = kSPKDirectAutoSaveEnabledKey;
        config.filterModeKey = @"msgs_auto_save_filter_mode";
        config.excludedKey = @"msgs_auto_save_excluded";
        config.includedKey = @"msgs_auto_save_included";
        config.identityField = @"threadId";
        config.sortField = @"threadName";
        config.subjectPlural = @"chats";
        config.ruleNotificationIdentifier = kSPKNotificationDirectAutoSaveThreadRule;
    });
    return config;
}

BOOL SPKDirectAutoSaveAllChatsMode(void) {
    return SPKAutoSaveFilterAllMode(SPKDirectAutoSaveFilterConfig());
}

NSString *SPKDirectAutoSaveListTitle(void) {
    return SPKAutoSaveFilterListTitle(SPKDirectAutoSaveFilterConfig());
}

BOOL SPKDirectAutoSaveAppliesToThread(NSString *threadId) {
    return SPKAutoSaveFilterApplies(SPKDirectAutoSaveFilterConfig(), threadId);
}

NSString *SPKDirectAutoSaveSettingsSummary(void) {
    return SPKAutoSaveFilterSummary(SPKDirectAutoSaveFilterConfig());
}

#pragma mark - Auto-saver

// What was already checked, saved or not.
static NSMutableSet<NSString *> *SPKDirectAutoSaveSessionKeys(void) {
    static NSMutableSet<NSString *> *keys = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        keys = [NSMutableSet set];
    });
    return keys;
}

void SPKDirectAutoSaveViewerSessionDidEnd(void) {
    [SPKDirectAutoSaveSessionKeys() removeAllObjects];
}

void SPKDirectAutoSaveConsiderController(UIViewController *controller) {
    if (!controller)
        return;
    if (![SPKUtils getBoolPref:kSPKDirectAutoSaveEnabledKey])
        return;

    SPKDirectThreadContext *thread = SPKDirectThreadContextFromSource(controller);
    NSString *threadId = SPKStringFromValue(thread.threadId);
    if (threadId.length == 0)
        return;
    if (!SPKDirectAutoSaveAppliesToThread(threadId))
        return;

    id media = SPKDirectResolvedMediaFromController(controller);
    if (!media)
        return;

    NSString *username = SPKDirectUsernameFromController(controller);
    NSURL *photoURL = nil;
    NSURL *videoURL = nil;
    SPKGallerySaveMetadata *metadata = nil;
    if (!SPKResolveGalleryDownloadForMedia(media, SPKActionButtonSourceDirect, username,
                                           &photoURL, &videoURL, &metadata)) {
        return;
    }
    BOOL isVideo = (videoURL != nil);

    // Some photos have no number, so their address is used.
    NSString *itemKey = SPKStringFromValue(metadata.sourceMediaPK);
    if (itemKey.length == 0)
        itemKey = (videoURL ?: photoURL).absoluteString;
    if (itemKey.length == 0)
        return;

    NSMutableSet<NSString *> *sessionKeys = SPKDirectAutoSaveSessionKeys();
    if ([sessionKeys containsObject:itemKey])
        return;
    // Noted first, so it is saved once.
    [sessionKeys addObject:itemKey];

    // For the previous sessions.
    SPKGalleryMediaType mediaType = isVideo ? SPKGalleryMediaTypeVideo : SPKGalleryMediaTypeImage;
    SPKDownloadDestination destination = SPKAutoSaveDestination();
    if ([SPKDownloadDuplicatePolicy destinationContainsMediaForMetadata:metadata
                                                              mediaType:mediaType
                                                            destination:destination]) {
        return;
    }

    if (!SPKAutoSaveSubmitMedia(media, SPKActionButtonSourceDirect, username, kSPKNotificationDirectAutoSave)) {
        // Not saved, so it can be tried again.
        [sessionKeys removeObject:itemKey];
    }
}

#pragma mark - Current-thread rule (DM viewer action menu)

// Without "@", since it can be the name of a group.
static NSString *SPKDirectAutoSaveThreadDisplayName(SPKDirectThreadContext *context) {
    NSString *name = SPKDirectDisplayNameForThreadContext(context);
    if (name.length > 0)
        return name;
    return context.isGroup ? @"this group" : @"this chat";
}

BOOL SPKDirectAutoSaveAppliesToCurrentThread(SPKDirectThreadContext *context) {
    NSString *threadId = SPKStringFromValue(context.threadId);
    if (threadId.length == 0)
        return NO;
    return SPKDirectAutoSaveAppliesToThread(threadId);
}

// With all chats saved, the list leaves chats out; otherwise it names them.
NSString *SPKDirectAutoSaveCurrentThreadActionTitle(SPKDirectThreadContext *context) {
    NSString *threadId = SPKStringFromValue(context.threadId);
    if (threadId.length == 0)
        return nil;
    return SPKDirectAutoSaveAppliesToCurrentThread(context) ? @"Stop auto-saving this chat" : @"Auto-save this chat";
}

NSString *SPKDirectAutoSaveCurrentThreadConfirmationTitle(SPKDirectThreadContext *context) {
    return SPKDirectAutoSaveCurrentThreadActionTitle(context);
}

NSString *SPKDirectAutoSaveCurrentThreadConfirmationMessage(SPKDirectThreadContext *context) {
    NSString *threadId = SPKStringFromValue(context.threadId);
    if (threadId.length == 0)
        return nil;
    NSString *name = SPKDirectAutoSaveThreadDisplayName(context);
    return SPKDirectAutoSaveAppliesToThread(threadId)
               ? [NSString stringWithFormat:@"View-once media from %@ stops being saved automatically.", name]
               : [NSString stringWithFormat:@"Every view-once photo and video from %@ is saved automatically.", name];
}

BOOL SPKDirectToggleAutoSaveCurrentThread(SPKDirectThreadContext *context,
                                          NSString **notificationTitle,
                                          NSString **notificationSubtitle) {
    NSDictionary *entry = SPKDirectThreadEntryFromContext(context);
    if (!entry)
        return NO;

    NSString *threadId = SPKStringFromValue(context.threadId);
    BOOL appliedBefore = SPKDirectAutoSaveAppliesToThread(threadId);
    SPKAutoSaveFilterToggleEntry(SPKDirectAutoSaveFilterConfig(), entry);

    NSString *name = SPKDirectAutoSaveThreadDisplayName(context);
    if (notificationTitle) {
        *notificationTitle = appliedBefore ? [NSString stringWithFormat:@"Auto-save off for %@", name]
                                           : [NSString stringWithFormat:@"Auto-save on for %@", name];
    }
    if (notificationSubtitle)
        *notificationSubtitle = SPKDirectAutoSaveListTitle();
    return YES;
}

void SPKDirectPresentAutoSaveThreadRuleToggle(SPKDirectThreadContext *context) {
    NSString *title = SPKDirectAutoSaveCurrentThreadConfirmationTitle(context);
    NSString *message = SPKDirectAutoSaveCurrentThreadConfirmationMessage(context);
    if (title.length == 0 || message.length == 0) {
        SPKNotify(kSPKNotificationDirectAutoSaveThreadRule, @"Chat not found", nil, @"error_filled", SPKNotificationToneError);
        return;
    }

    [SPKUtils
        showConfirmation:^{
            NSString *notificationTitle = nil;
            NSString *notificationSubtitle = nil;
            if (!SPKDirectToggleAutoSaveCurrentThread(context, &notificationTitle, &notificationSubtitle)) {
                SPKNotify(kSPKNotificationDirectAutoSaveThreadRule, @"Chat not found", nil, @"error_filled", SPKNotificationToneError);
                return;
            }
            SPKNotify(kSPKNotificationDirectAutoSaveThreadRule, notificationTitle, notificationSubtitle, @"circle_check_filled",
                      SPKNotificationToneSuccess);
            // Starts with the next photo.
        }
                   title:title
                 message:message];
}

#pragma mark - Auto-save chats list

@interface SPKDirectAutoSaveChatsViewController : SPKAutoSaveFilterListViewController
@end

@implementation SPKDirectAutoSaveChatsViewController

- (instancetype)init {
    if ((self = [super initWithConfig:SPKDirectAutoSaveFilterConfig()])) {
        BOOL allChats = SPKDirectAutoSaveAllChatsMode();
        self.showsAddButton = YES;
        self.infoText = allChats
                            ? @"Filter mode is All chats, so every view-once photo and video you open is saved except in "
                              @"chats in this list. Media you already have is skipped."
                            : @"Filter mode is Selected chats, so only view-once media in chats in this list is saved. "
                              @"Media you already have is skipped.";
        self.emptyTitle = @"No chats yet";
        self.emptySubtitle = allChats
                                 ? @"Add chats whose view-once media should never be auto-saved."
                                 : @"Add chats whose view-once media should be saved automatically as you open it.";
    }
    return self;
}

- (NSString *)displayNameForEntry:(NSDictionary *)entry {
    return SPKDirectDisplayNameForThreadEntry(entry) ?: @"Unknown chat";
}

- (NSString *)removalDisplayNameForEntry:(NSDictionary *)entry {
    return [self displayNameForEntry:entry];
}

// A group has no profile.
- (void)didSelectItem:(SPKUserListItem *)item {
    SPKDirectOpenProfileForThreadEntry(item.representedObject);
}

- (NSArray<SPKUserListItem *> *)buildItems {
    NSMutableArray<SPKUserListItem *> *items = [NSMutableArray array];
    for (NSDictionary *entry in SPKAutoSaveFilterList(self.config)) {
        SPKUserListItem *item = [SPKUserListItem new];
        item.representedObject = entry;

        if ([entry[@"isGroup"] boolValue]) {
            item.isGroup = YES;
            item.title = [self displayNameForEntry:entry];
            item.subtitle = SPKDirectParticipantSubtitleForThreadEntry(entry);
            NSString *threadId = SPKStringFromValue(entry[@"threadId"]);
            // The same picture as in the other lists.
            if (threadId.length > 0)
                item.pk = [@"grp_" stringByAppendingString:threadId];
            item.avatarURLString = SPKStringFromValue(entry[@"groupPhotoUrl"]);
            [items addObject:item];
            continue;
        }

        NSArray *users = [entry[@"users"] isKindOfClass:[NSArray class]] ? entry[@"users"] : @[];
        NSDictionary *user = users.firstObject;
        NSString *pk = SPKStringFromValue(user[@"pk"]);
        NSString *username = SPKStringFromValue(user[@"username"]);
        NSString *fullName = SPKStringFromValue(user[@"fullName"]);
        NSString *profilePicUrl = SPKStringFromValue(user[@"profilePicUrl"]);
        if (profilePicUrl.length == 0 && pk.length > 0)
            profilePicUrl = spkDirectUserResolverProfilePicURLStringForPK(pk);

        item.pk = pk;
        item.title = username.length > 0 ? [@"@" stringByAppendingString:username] : [self displayNameForEntry:entry];
        item.subtitle = fullName.length > 0 ? fullName : nil;
        item.avatarURLString = profilePicUrl;
        [items addObject:item];
    }
    return items;
}

- (void)didTapAdd {
    SPKDirectAddThreadPromptCopy *copy = [SPKDirectAddThreadPromptCopy new];
    copy.promptTitle = @"Add chat";
    copy.promptMessage = @"Enter the Instagram username for a 1:1 DM thread. Group chats can be added from the viewer's action menu.";
    copy.confirmTitle = @"Auto-save this chat";
    copy.errorTitle = @"Unable to add chat";
    copy.userNotFoundFormat = @"User '%@' was not found.";
    copy.noThreadFormat = @"No 1:1 DM thread was found with @%@.";
    copy.unresolvedUserText = @"Could not resolve this user's Instagram ID.";

    __weak typeof(self) weakSelf = self;
    SPKDirectPresentAddThreadPrompt(self, copy, ^(NSDictionary *entry, NSString *username) {
        [weakSelf addResolvedEntry:entry username:username];
    });
}

- (void)addResolvedEntry:(NSDictionary *)entry username:(NSString *)username {
    if (SPKAutoSaveFilterListContains(self.config, entry[@"threadId"]))
        return;
    SPKAutoSaveFilterToggleEntry(self.config, entry);
    SPKNotify(kSPKNotificationDirectAutoSaveThreadRule,
              [NSString stringWithFormat:@"Added @%@", username],
              SPKDirectAutoSaveListTitle(),
              @"circle_check_filled",
              SPKNotificationToneSuccess);
    [self reloadItems];
}

@end

UIViewController *SPKDirectAutoSaveListViewController(void) {
    return [[SPKDirectAutoSaveChatsViewController alloc] init];
}
