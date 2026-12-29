#import "SPKActionButtonConfiguration.h"
#import "../../Settings/SPKPreferences.h"
#import "../../Utils.h"
#import "SPKActionDescriptor.h"

static NSArray<NSString *> *SPKFilteredActionArray(NSArray *values, NSArray<NSString *> *supported) {
    NSMutableOrderedSet<NSString *> *filtered = [NSMutableOrderedSet orderedSet];
    for (id value in values) {
        if ([value isKindOfClass:[NSString class]] && [supported containsObject:value]) {
            [filtered addObject:value];
        }
    }
    return filtered.array;
}

static NSArray<NSString *> *SPKFilteredUniqueActionArray(NSArray *values, NSArray<NSString *> *supported) {
    return SPKFilteredActionArray(values, supported);
}

NSString *const kSPKActionMenuQuickSectionIdentifier = @"quick";
NSString *const kSPKActionMenuTopLevelSectionIdentifier = @"menu";
NSString *const kSPKActionMenuBulkSectionIdentifier = @"bulk";

// The version of the saved menu, so an older one is converted once.
static NSString *const kSPKActionConfigModelVersionKey = @"model_version";
static const NSInteger kSPKActionConfigFirstLevelVersion = 2;  // the first one with a first level
static const NSInteger kSPKActionConfigModelVersion = 3;       // each action has a single place

NSUInteger const SPKActionMenuMaxCircles = 4;

static NSArray<NSString *> *SPKActionMenuDefaultCircleActions(void) {
    return @[ kSPKActionDownloadLibrary, kSPKActionDownloadGallery, kSPKActionDownloadShare, kSPKActionCopyDownloadLink ];
}

NSArray<NSString *> *SPKActionMenuCircleActions(void) {
    return [SPKActionMenuDefaultCircleActions() arrayByAddingObjectsFromArray:@[
        kSPKActionCopyMedia, kSPKActionCopyCaption, kSPKActionEditSave, kSPKActionTrimSave, kSPKActionExpand
    ]];
}

NSString *SPKActionMenuCircleTitle(NSString *identifier) {
    return @{
        kSPKActionDownloadLibrary : @"Photos",
        kSPKActionDownloadGallery : @"Gallery",
        kSPKActionDownloadShare : @"Share",
        kSPKActionCopyDownloadLink : @"Link",
        kSPKActionCopyMedia : @"Copy",
        kSPKActionCopyCaption : @"Caption",
        kSPKActionEditSave : @"Edit",
        kSPKActionTrimSave : @"Trim",
        kSPKActionExpand : @"Expand",
        kSPKActionDownloadAllLibrary : @"Photos",
        kSPKActionDownloadAllGallery : @"Gallery",
        kSPKActionDownloadAllShare : @"Share",
        kSPKActionDownloadAllLinks : @"Link"
    }[identifier] ?: @"";
}

BOOL SPKActionMenuBulkActionIsCircle(NSString *identifier) {
    return SPKActionMenuCircleTitle(identifier).length > 0;
}

NSString *SPKActionButtonTopicKeyForSource(SPKActionButtonSource source) {
    switch (source) {
    case SPKActionButtonSourceFeed:
        return @"feed";
    case SPKActionButtonSourceReels:
        return @"reels";
    case SPKActionButtonSourceStories:
        return @"stories";
    case SPKActionButtonSourceDirect:
        return @"msgs";
    case SPKActionButtonSourceProfile:
        return @"profile";
    case SPKActionButtonSourceInstants:
        return @"instants";
    }
}

NSString *SPKActionButtonTopicTitleForSource(SPKActionButtonSource source) {
    switch (source) {
    case SPKActionButtonSourceFeed:
        return @"Feed";
    case SPKActionButtonSourceReels:
        return @"Reels";
    case SPKActionButtonSourceStories:
        return @"Stories";
    case SPKActionButtonSourceDirect:
        return @"Messages";
    case SPKActionButtonSourceProfile:
        return @"Profile";
    case SPKActionButtonSourceInstants:
        return @"Instants";
    }
}

NSArray<NSString *> *SPKActionButtonSupportedActionsForSource(SPKActionButtonSource source) {
    switch (source) {
    case SPKActionButtonSourceFeed:
    case SPKActionButtonSourceReels:
        return @[
            kSPKActionDownloadLibrary,
            kSPKActionDownloadShare,
            kSPKActionCopyDownloadLink,
            kSPKActionCopyMedia,
            kSPKActionDownloadGallery,
            kSPKActionTrimSave,
            kSPKActionEditSave,
            kSPKActionDownloadAudio,
            kSPKActionDownloadAudioShare,
            kSPKActionDownloadAudioGallery,
            kSPKActionPlayAudio,
            kSPKActionCopyAudioURL,
            kSPKActionExpand,
            kSPKActionViewThumbnail,
            kSPKActionCopyCaption,
            kSPKActionOpenTopicSettings,
            kSPKActionRepost
        ];
    case SPKActionButtonSourceStories:
        return @[
            kSPKActionDownloadLibrary,
            kSPKActionDownloadShare,
            kSPKActionCopyDownloadLink,
            kSPKActionCopyMedia,
            kSPKActionDownloadGallery,
            kSPKActionTrimSave,
            kSPKActionEditSave,
            kSPKActionDownloadAudio,
            kSPKActionDownloadAudioShare,
            kSPKActionDownloadAudioGallery,
            kSPKActionPlayAudio,
            kSPKActionCopyAudioURL,
            kSPKActionExpand,
            kSPKActionViewThumbnail,
            kSPKActionCopyLink,
            kSPKActionStoryMentionsSheet,
            kSPKActionToggleStorySeenUserRule,
            kSPKActionToggleStoryAutoSaveUserRule,
            kSPKActionOpenTopicSettings
        ];
    case SPKActionButtonSourceDirect:
        return @[
            kSPKActionDownloadLibrary,
            kSPKActionDownloadShare,
            kSPKActionCopyDownloadLink,
            kSPKActionCopyMedia,
            kSPKActionDownloadGallery,
            kSPKActionTrimSave,
            kSPKActionEditSave,
            kSPKActionDownloadAudio,
            kSPKActionDownloadAudioShare,
            kSPKActionDownloadAudioGallery,
            kSPKActionPlayAudio,
            kSPKActionCopyAudioURL,
            kSPKActionExpand,
            kSPKActionViewThumbnail,
            kSPKActionDeletedMessagesLog,
            kSPKActionToggleDirectAutoSaveThreadRule,
            kSPKActionOpenTopicSettings
        ];
    case SPKActionButtonSourceInstants:
        return @[
            kSPKActionDownloadLibrary,
            kSPKActionDownloadShare,
            kSPKActionCopyDownloadLink,
            kSPKActionCopyMedia,
            kSPKActionDownloadGallery,
            kSPKActionTrimSave,
            kSPKActionEditSave,
            kSPKActionExpand,
            kSPKActionViewThumbnail,
            kSPKActionToggleInstantsAutoSaveUserRule,
            kSPKActionOpenTopicSettings
        ];
    case SPKActionButtonSourceProfile:
        return @[
            kSPKActionDownloadLibrary,
            kSPKActionDownloadShare,
            kSPKActionCopyDownloadLink,
            kSPKActionCopyMedia,
            kSPKActionDownloadGallery,
            kSPKActionEditSave,
            kSPKActionExpand,
            kSPKActionProfileCopyInfo,
            kSPKActionToggleProfileStorySeenUserRule,
            kSPKActionToggleProfileMessagesSeenUserRule,
            kSPKActionOpenTopicSettings
        ];
    }
}

NSArray<NSString *> *SPKActionButtonBulkDownloadSupportedActionsForSource(SPKActionButtonSource source) {
    switch (source) {
    case SPKActionButtonSourceFeed:
    case SPKActionButtonSourceReels:
    case SPKActionButtonSourceStories:
    case SPKActionButtonSourceInstants:
    case SPKActionButtonSourceDirect:
        return @[
            kSPKActionDownloadAllLibrary,
            kSPKActionDownloadAllShare,
            kSPKActionDownloadAllGallery
        ];
    case SPKActionButtonSourceProfile:
        return @[];
    }
}

NSArray<NSString *> *SPKActionButtonBulkCopySupportedActionsForSource(SPKActionButtonSource source) {
    switch (source) {
    case SPKActionButtonSourceFeed:
    case SPKActionButtonSourceReels:
    case SPKActionButtonSourceStories:
    case SPKActionButtonSourceInstants:
    case SPKActionButtonSourceDirect:
        return @[
            kSPKActionDownloadAllClipboard,
            kSPKActionDownloadAllLinks
        ];
    case SPKActionButtonSourceProfile:
        return @[];
    }
}

// The same action for several photos, or nil.
static NSString *SPKBulkAllIdentifierForBaseAction(NSString *identifier) {
    if ([identifier isEqualToString:kSPKActionDownloadLibrary])
        return kSPKActionDownloadAllLibrary;
    if ([identifier isEqualToString:kSPKActionDownloadShare])
        return kSPKActionDownloadAllShare;
    if ([identifier isEqualToString:kSPKActionDownloadGallery])
        return kSPKActionDownloadAllGallery;
    if ([identifier isEqualToString:kSPKActionCopyMedia])
        return kSPKActionDownloadAllClipboard;
    if ([identifier isEqualToString:kSPKActionCopyDownloadLink])
        return kSPKActionDownloadAllLinks;
    return nil;
}

// A part of the menu, with the actions this page has.
static SPKActionMenuSection *SPKMenuPart(NSString *identifier, NSString *title, NSString *iconName, BOOL collapsible, NSArray<NSString *> *actions, SPKActionButtonSource source) {
    return [SPKActionMenuSection sectionWithIdentifier:identifier title:title iconName:iconName collapsible:collapsible actions:SPKFilteredActionArray(actions, SPKActionButtonSupportedActionsForSource(source))];
}

static SPKActionMenuSection *SPKQuickPart(NSArray<NSString *> *actions, SPKActionButtonSource source) {
    return SPKMenuPart(kSPKActionMenuQuickSectionIdentifier, @"Quick actions", @"action", NO, actions, source);
}

static SPKActionMenuSection *SPKFirstLevelPart(NSArray<NSString *> *actions, SPKActionButtonSource source) {
    return SPKMenuPart(kSPKActionMenuTopLevelSectionIdentifier, @"Menu", @"action", NO, actions, source);
}

static SPKActionMenuSection *SPKAudioPart(SPKActionButtonSource source) {
    return SPKMenuPart(@"audio", @"Audio", @"audio_upload", YES, @[ kSPKActionDownloadAudio, kSPKActionDownloadAudioShare, kSPKActionDownloadAudioGallery, kSPKActionPlayAudio, kSPKActionCopyAudioURL ], source);
}

// The actions about a person, a chat or a story, before what closes "More".
static SPKActionMenuSection *SPKMorePart(NSArray<NSString *> *first, NSArray<NSString *> *last, SPKActionButtonSource source) {
    NSArray<NSString *> *actions = @[
        kSPKActionStoryMentionsSheet, kSPKActionToggleStorySeenUserRule, kSPKActionToggleStoryAutoSaveUserRule,
        kSPKActionDeletedMessagesLog, kSPKActionToggleDirectAutoSaveThreadRule,
        kSPKActionToggleProfileStorySeenUserRule, kSPKActionToggleProfileMessagesSeenUserRule,
        kSPKActionToggleInstantsAutoSaveUserRule
    ];
    actions = [[first arrayByAddingObjectsFromArray:actions] arrayByAddingObjectsFromArray:last];
    return SPKMenuPart(@"more", @"More", @"more", YES, actions, source);
}

static NSArray<SPKActionMenuSection *> *SPKMenuWithoutEmptyParts(NSArray<SPKActionMenuSection *> *parts) {
    return [parts filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(SPKActionMenuSection *part, __unused NSDictionary *bindings) {
                      return !part.collapsible || part.actions.count > 0;
                  }]];
}

// The icons, then the actions on a line of their own, then the submenus. Repost is only in "Add",
// since Instagram already has its button on the post.
NSArray<SPKActionMenuSection *> *SPKActionButtonDefaultSectionsForSource(SPKActionButtonSource source) {
    NSMutableArray<NSString *> *lines = [@[ kSPKActionEditSave, kSPKActionTrimSave, kSPKActionExpand ] mutableCopy];
    SPKActionMenuSection *copies = SPKMenuPart(@"copy", @"Copy", @"copy", YES, @[ kSPKActionCopyLink, kSPKActionCopyMedia, kSPKActionCopyCaption ], source);
    // Not a submenu for a single action.
    if (copies.actions.count == 1) {
        [lines addObjectsFromArray:copies.actions];
        [copies.actions removeAllObjects];
    }
    [lines addObject:kSPKActionProfileCopyInfo];
    return SPKMenuWithoutEmptyParts(@[
        SPKQuickPart(SPKActionMenuDefaultCircleActions(), source),
        SPKFirstLevelPart(lines, source),
        copies,
        SPKAudioPart(source),
        SPKMorePart(@[], @[ kSPKActionViewThumbnail, kSPKActionOpenTopicSettings ], source)
    ]);
}

// The default menu of version 2, to know the saved ones nobody changed.
static NSArray<SPKActionMenuSection *> *SPKFormerDefaultSectionsForSource(SPKActionButtonSource source) {
    return SPKMenuWithoutEmptyParts(@[
        SPKFirstLevelPart(@[], source),
        SPKMenuPart(@"download", @"Download", @"download", YES, @[ kSPKActionDownloadLibrary, kSPKActionDownloadShare, kSPKActionDownloadGallery, kSPKActionEditSave, kSPKActionTrimSave ], source),
        SPKMenuPart(@"copy", @"Copy", @"copy", YES, @[ kSPKActionCopyLink, kSPKActionCopyDownloadLink, kSPKActionCopyMedia, kSPKActionCopyCaption, kSPKActionProfileCopyInfo ], source),
        SPKMorePart(@[ kSPKActionRepost ], @[ kSPKActionOpenTopicSettings ], source),
        SPKAudioPart(source),
        SPKMenuPart(@"zoom", @"Zoom", @"zoom", YES, @[ kSPKActionExpand, kSPKActionViewThumbnail ], source)
    ]);
}

@implementation SPKActionButtonConfiguration

+ (instancetype)configurationForSource:(SPKActionButtonSource)source
                            topicTitle:(NSString *)topicTitle
                      supportedActions:(NSArray<NSString *> *)supportedActions
                       defaultSections:(NSArray<SPKActionMenuSection *> *)defaultSections {
    SPKActionButtonConfiguration *configuration = [[self alloc] init];
    configuration.source = source;
    configuration.topicTitle = topicTitle.length > 0 ? topicTitle : SPKActionButtonTopicTitleForSource(source);
    configuration.supportedActions = supportedActions.count > 0 ? supportedActions : SPKActionButtonSupportedActionsForSource(source);
    configuration.sections = [NSMutableArray array];
    configuration.disabledActions = [NSMutableArray array];
    configuration.unassignedActions = [NSMutableArray array];
    configuration.excludedBulkActions = [NSMutableArray array];

    id storedValue = SPKPreferenceObjectForKey([configuration configDefaultsKey]);
    NSDictionary *stored = [storedValue isKindOfClass:[NSDictionary class]] ? storedValue : nil;
    if ([stored isKindOfClass:[NSDictionary class]]) {
        NSArray *storedSections = [stored[@"sections"] isKindOfClass:[NSArray class]] ? stored[@"sections"] : @[];
        for (NSDictionary *dictionary in storedSections) {
            SPKActionMenuSection *section = [SPKActionMenuSection sectionFromDictionary:dictionary];
            if (section)
                [configuration.sections addObject:section];
        }
        [configuration.disabledActions addObjectsFromArray:SPKFilteredActionArray(stored[@"disabled_actions"], configuration.supportedActions)];
        for (id value in ([stored[@"excluded_bulk_actions"] isKindOfClass:[NSArray class]] ? stored[@"excluded_bulk_actions"] : @[])) {
            if ([value isKindOfClass:[NSString class]] && ![configuration.excludedBulkActions containsObject:value])
                [configuration.excludedBulkActions addObject:value];
        }
    }

    BOOL isSavedMenu = configuration.sections.count > 0;
    if (!isSavedMenu) {
        for (SPKActionMenuSection *section in (defaultSections.count > 0 ? defaultSections : SPKActionButtonDefaultSectionsForSource(source))) {
            [configuration.sections addObject:[section copy]];
        }
    }

    // Adds "Bulk" where several photos can be downloaded, to a saved menu too. Not on a
    // profile.
    if (SPKActionButtonBulkDownloadSupportedActionsForSource(source).count > 0 ||
        SPKActionButtonBulkCopySupportedActionsForSource(source).count > 0) {
        BOOL hasBulkSection = NO;
        for (SPKActionMenuSection *section in configuration.sections) {
            if ([section.identifier isEqualToString:kSPKActionMenuBulkSectionIdentifier]) {
                hasBulkSection = YES;
                break;
            }
        }
        if (!hasBulkSection) {
            SPKActionMenuSection *bulkSection = [SPKActionMenuSection sectionWithIdentifier:kSPKActionMenuBulkSectionIdentifier
                                                                                      title:@"Bulk"
                                                                                   iconName:@"carousel"
                                                                                collapsible:YES
                                                                                    actions:@[]];
            // Always last.
            [configuration.sections addObject:bulkSection];
        }
    }

    NSNumber *storedVersion = [stored[kSPKActionConfigModelVersionKey] isKindOfClass:[NSNumber class]] ? stored[kSPKActionConfigModelVersionKey] : nil;
    if (isSavedMenu && storedVersion.integerValue < kSPKActionConfigFirstLevelVersion)
        [configuration migrateToConfigureMenuModel];
    if (isSavedMenu && storedVersion.integerValue < kSPKActionConfigModelVersion)
        [configuration giveEachActionOnePlace];

    [configuration seedBulkSectionIfNeeded];
    [configuration normalize];
    return configuration;
}

// Converts an older menu once. Every action stays: in its place, at the first level, or among
// the ones out of the menu.
- (void)migrateToConfigureMenuModel {
    NSMutableArray<NSString *> *risingActions = [NSMutableArray array];
    NSMutableArray<SPKActionMenuSection *> *submenus = [NSMutableArray array];
    SPKActionMenuSection *bulk = nil;
    SPKActionMenuSection *existingTop = nil;

    for (SPKActionMenuSection *section in self.sections) {
        if ([section.identifier isEqualToString:kSPKActionMenuBulkSectionIdentifier])
            bulk = section;
        else if ([section.identifier isEqualToString:kSPKActionMenuTopLevelSectionIdentifier])
            existingTop = section;
        else if (section.collapsible)
            [submenus addObject:section];
        else
            [risingActions addObjectsFromArray:section.actions];   // this group becomes the first level
    }

    SPKActionMenuSection *top = existingTop ?: SPKFirstLevelPart(@[], self.source);
    top.collapsible = NO;
    for (NSString *identifier in risingActions) {
        if (![top.actions containsObject:identifier])
            [top.actions addObject:identifier];
    }

    NSMutableArray<SPKActionMenuSection *> *ordered = [NSMutableArray arrayWithObject:top];
    [ordered addObjectsFromArray:submenus];
    if (bulk)
        [ordered addObject:bulk];
    self.sections = ordered;

    // An action turned off is taken out of the menu.
    for (SPKActionMenuSection *section in self.sections)
        [section.actions removeObjectsInArray:self.disabledActions];
    [self.disabledActions removeAllObjects];
}

// Converts the menus where an icon at the top was also in a submenu. A menu nobody changed becomes
// the new default. In the others the icons leave the submenus, and everything else keeps its place.
- (void)giveEachActionOnePlace {
    SPKActionMenuSection *bulk = [self bulkSection];
    NSMutableArray<SPKActionMenuSection *> *parts = [self.sections mutableCopy];
    [parts removeObject:bulk];
    NSArray *former = [SPKFormerDefaultSectionsForSource(self.source) valueForKey:@"dictionaryRepresentation"];
    if ([[parts valueForKey:@"dictionaryRepresentation"] isEqualToArray:former]) {
        parts = [SPKActionButtonDefaultSectionsForSource(self.source) mutableCopy];
    } else {
        NSMutableArray<NSString *> *icons = [NSMutableArray array];
        for (NSString *identifier in SPKActionMenuDefaultCircleActions()) {
            if ([self sectionIdentifierForAction:identifier])
                [icons addObject:identifier];
        }
        for (SPKActionMenuSection *part in [parts copy]) {
            BOOL hadActions = part.actions.count > 0;
            [part.actions removeObjectsInArray:icons];
            if (part.collapsible && hadActions && part.actions.count == 0)
                [parts removeObject:part];
        }
        [parts insertObject:SPKQuickPart(icons, self.source) atIndex:0];
    }
    if (bulk) {
        // Its icons in the same order as the ones at the top, unless that was changed too.
        if ([bulk.actions isEqualToArray:@[ kSPKActionDownloadAllLibrary, kSPKActionDownloadAllShare, kSPKActionDownloadAllGallery, kSPKActionDownloadAllLinks, kSPKActionDownloadAllClipboard ]])
            [bulk.actions exchangeObjectAtIndex:1 withObjectAtIndex:2];
        [parts addObject:bulk];
    }
    self.sections = parts;
}

- (NSString *)configDefaultsKey {
    return SPKPrefActionButtonConfigKey(SPKActionButtonTopicKeyForSource(self.source));
}

- (NSDictionary *)dictionaryRepresentation {
    NSMutableArray *sectionDictionaries = [NSMutableArray array];
    for (SPKActionMenuSection *section in self.sections) {
        [sectionDictionaries addObject:[section dictionaryRepresentation]];
    }
    return @{
        @"sections" : sectionDictionaries,
        @"disabled_actions" : [self.disabledActions copy] ?: @[],
        @"excluded_bulk_actions" : [self.excludedBulkActions copy] ?: @[],
        kSPKActionConfigModelVersionKey : @(kSPKActionConfigModelVersion)
    };
}

- (void)save {
    [self normalize];
    SPKPreferenceSetObject([self dictionaryRepresentation], [self configDefaultsKey]);
    [[NSNotificationCenter defaultCenter] postNotificationName:SPKActionButtonConfigurationDidChangeNotification object:nil];
}

- (void)normalize {
    NSArray<NSString *> *supported = self.supportedActions ?: @[];
    NSMutableOrderedSet<NSString *> *seen = [NSMutableOrderedSet orderedSet];
    NSMutableArray<SPKActionMenuSection *> *normalizedSections = [NSMutableArray array];

    for (SPKActionMenuSection *section in self.sections ?: @[]) {
        if (![section isKindOfClass:[SPKActionMenuSection class]])
            continue;
        if (section.identifier.length == 0)
            section.identifier = NSUUID.UUID.UUIDString;
        if (section.title.length == 0)
            section.title = @"Section";
        if (section.iconName.length == 0)
            section.iconName = @"more";

        // "Bulk" has its own actions.
        if ([section.identifier isEqualToString:kSPKActionMenuBulkSectionIdentifier]) {
            NSArray<NSString *> *supportedBulk = [self supportedBulkActions];
            NSMutableArray<NSString *> *keptBulk = [NSMutableArray array];
            for (NSString *identifier in section.actions) {
                if ([supportedBulk containsObject:identifier] && ![keptBulk containsObject:identifier])
                    [keptBulk addObject:identifier];
            }
            section.actions = keptBulk;
            [normalizedSections addObject:section];
            continue;
        }

        NSArray<NSString *> *filteredActions = SPKFilteredActionArray(section.actions, supported);
        NSMutableArray<NSString *> *uniqueActions = [NSMutableArray array];
        for (NSString *identifier in filteredActions) {
            if ([seen containsObject:identifier])
                continue;
            [seen addObject:identifier];
            [uniqueActions addObject:identifier];
        }
        section.actions = uniqueActions;
        [normalizedSections addObject:section];
    }

    self.sections = normalizedSections;
    self.disabledActions = [SPKFilteredActionArray(self.disabledActions, supported) mutableCopy];

    // Every action that is in no part of the menu.
    self.unassignedActions = [supported mutableCopy];
    [self.unassignedActions removeObjectsInArray:seen.array];
}

// MARK: - Parts of the menu

- (SPKActionMenuSection *)quickSection {
    SPKActionMenuSection *quick = [self sectionWithIdentifier:kSPKActionMenuQuickSectionIdentifier];
    if (!quick) {
        quick = SPKQuickPart(@[], self.source);
        [self.sections insertObject:quick atIndex:0];
    }
    return quick;
}

- (SPKActionMenuSection *)topLevelSection {
    SPKActionMenuSection *top = [self sectionWithIdentifier:kSPKActionMenuTopLevelSectionIdentifier];
    if (!top) {
        top = SPKFirstLevelPart(@[], self.source);
        [self.sections insertObject:top atIndex:0];
    }
    return top;
}

- (NSArray<SPKActionMenuSection *> *)submenuSections {
    NSMutableArray<SPKActionMenuSection *> *submenus = [NSMutableArray array];
    NSArray<NSString *> *others = @[ kSPKActionMenuQuickSectionIdentifier, kSPKActionMenuTopLevelSectionIdentifier, kSPKActionMenuBulkSectionIdentifier ];
    for (SPKActionMenuSection *section in self.sections) {
        if (![others containsObject:section.identifier])
            [submenus addObject:section];
    }
    return submenus;
}

- (nullable SPKActionMenuSection *)bulkSection {
    return [self sectionWithIdentifier:kSPKActionMenuBulkSectionIdentifier];
}

// The actions of "Bulk", in the chosen order. Filled once from the others.
- (NSArray<NSString *> *)bulkActionsInOrder {
    SPKActionMenuSection *bulk = [self bulkSection];
    return bulk ? [bulk.actions copy] : @[];
}

- (NSArray<NSString *> *)bulkSelectionActions {
    NSArray<NSString *> *chosen = [self bulkActionsInOrder];
    return chosen.count > 0 ? chosen : [self supportedBulkActions];
}

// Uses this menu only. Loading another one here would start again without end.
- (void)seedBulkSectionIfNeeded {
    SPKActionMenuSection *bulk = [self bulkSection];
    if (!bulk || bulk.actions.count > 0)
        return;

    NSArray<NSString *> *supportedDownload = SPKActionButtonBulkDownloadSupportedActionsForSource(self.source);
    NSArray<NSString *> *supportedCopy = SPKActionButtonBulkCopySupportedActionsForSource(self.source);

    // In the order of the menu.
    NSMutableOrderedSet<NSString *> *derived = [NSMutableOrderedSet orderedSet];
    for (SPKActionMenuSection *section in self.sections) {
        if ([section.identifier isEqualToString:kSPKActionMenuBulkSectionIdentifier])
            continue;
        for (NSString *identifier in section.actions) {
            if ([self.disabledActions containsObject:identifier] ||
                [self.unassignedActions containsObject:identifier])
                continue;
            NSString *bulkIdentifier = SPKBulkAllIdentifierForBaseAction(identifier);
            if (bulkIdentifier.length == 0)
                continue;
            if ([self.excludedBulkActions containsObject:bulkIdentifier])
                continue;   // removed before: stays out
            if ([supportedDownload containsObject:bulkIdentifier] || [supportedCopy containsObject:bulkIdentifier])
                [derived addObject:bulkIdentifier];
        }
    }

    // Downloads first, then copies.
    NSMutableArray<NSString *> *seed = [NSMutableArray array];
    for (NSString *identifier in derived.array) {
        if ([supportedDownload containsObject:identifier])
            [seed addObject:identifier];
    }
    for (NSString *identifier in derived.array) {
        if (![supportedDownload containsObject:identifier] && [supportedCopy containsObject:identifier])
            [seed addObject:identifier];
    }
    bulk.actions = seed;
}

- (NSArray<NSString *> *)supportedBulkActions {
    return [SPKActionButtonBulkDownloadSupportedActionsForSource(self.source) arrayByAddingObjectsFromArray:SPKActionButtonBulkCopySupportedActionsForSource(self.source)];
}

// What is left out is remembered, or an empty "Bulk" would be filled again.
- (void)setBulkActions:(NSArray<NSString *> *)actions {
    [self bulkSection].actions = [actions mutableCopy];
    self.excludedBulkActions = [[self supportedBulkActions] mutableCopy];
    [self.excludedBulkActions removeObjectsInArray:actions];
}

- (SPKActionMenuSection *)addSubmenu {
    SPKActionMenuSection *submenu = [SPKActionMenuSection sectionWithIdentifier:NSUUID.UUID.UUIDString
                                                                          title:@"New submenu"
                                                                       iconName:@"more"
                                                                    collapsible:YES
                                                                        actions:@[]];
    SPKActionMenuSection *bulk = [self bulkSection];
    NSInteger insertionIndex = bulk ? (NSInteger)[self.sections indexOfObject:bulk] : (NSInteger)self.sections.count;
    [self.sections insertObject:submenu atIndex:(NSUInteger)MAX(0, insertionIndex)];
    return submenu;
}

// The icons and the first level stay first, and "Bulk" last.
- (void)moveSubmenuFromIndex:(NSInteger)sourceIndex toIndex:(NSInteger)destinationIndex {
    NSArray<SPKActionMenuSection *> *submenus = [self submenuSections];
    if (sourceIndex < 0 || destinationIndex < 0 ||
        sourceIndex >= (NSInteger)submenus.count || destinationIndex >= (NSInteger)submenus.count)
        return;

    NSMutableArray<SPKActionMenuSection *> *reordered = [submenus mutableCopy];
    SPKActionMenuSection *moved = reordered[(NSUInteger)sourceIndex];
    [reordered removeObjectAtIndex:(NSUInteger)sourceIndex];
    [reordered insertObject:moved atIndex:(NSUInteger)destinationIndex];

    NSMutableArray<SPKActionMenuSection *> *ordered = [NSMutableArray arrayWithObjects:[self quickSection], [self topLevelSection], nil];
    [ordered addObjectsFromArray:reordered];
    SPKActionMenuSection *bulk = [self bulkSection];
    if (bulk)
        [ordered addObject:bulk];
    self.sections = ordered;
}

- (nullable SPKActionMenuSection *)sectionWithIdentifier:(NSString *)identifier {
    for (SPKActionMenuSection *section in self.sections) {
        if ([section.identifier isEqualToString:identifier])
            return section;
    }
    return nil;
}

- (NSArray<SPKActionMenuSection *> *)visibleSections {
    NSMutableArray<SPKActionMenuSection *> *visible = [NSMutableArray array];
    for (SPKActionMenuSection *section in self.sections) {
        NSMutableArray<NSString *> *actions = [NSMutableArray array];
        BOOL isBulk = [section.identifier isEqualToString:kSPKActionMenuBulkSectionIdentifier];
        for (NSString *identifier in section.actions) {
            if (isBulk || (![self.disabledActions containsObject:identifier] && ![self.unassignedActions containsObject:identifier])) {
                [actions addObject:identifier];
            }
        }
        if (actions.count == 0)
            continue;
        [visible addObject:[SPKActionMenuSection sectionWithIdentifier:section.identifier
                                                                 title:section.title
                                                              iconName:section.iconName
                                                           collapsible:section.collapsible
                                                               actions:actions]];
    }
    return visible;
}

- (nullable NSString *)sectionIdentifierForAction:(NSString *)identifier {
    for (SPKActionMenuSection *section in self.sections) {
        if ([section.actions containsObject:identifier]) {
            return section.identifier;
        }
    }
    return nil;
}

- (void)setAction:(NSString *)identifier assignedToSectionIdentifier:(NSString *)sectionIdentifier {
    if (![self.supportedActions containsObject:identifier])
        return;

    for (SPKActionMenuSection *section in self.sections) {
        [section.actions removeObject:identifier];
    }
    if (sectionIdentifier.length > 0)
        [[self sectionWithIdentifier:sectionIdentifier].actions addObject:identifier];
    [self normalize];
}

- (void)arrangeActionsInSectionIdentifier:(NSString *)sectionIdentifier like:(NSArray<NSString *> *)order {
    [[self sectionWithIdentifier:sectionIdentifier].actions sortUsingComparator:^NSComparisonResult(NSString *first, NSString *second) {
        return [@([order indexOfObject:first]) compare:@([order indexOfObject:second])];
    }];
}

- (void)moveActionInSectionIdentifier:(NSString *)sectionIdentifier fromIndex:(NSInteger)sourceIndex toIndex:(NSInteger)destinationIndex {
    SPKActionMenuSection *section = [self sectionWithIdentifier:sectionIdentifier];
    if (!section)
        return;
    if (sourceIndex < 0 || destinationIndex < 0 || sourceIndex >= section.actions.count || destinationIndex >= section.actions.count)
        return;
    NSString *identifier = section.actions[sourceIndex];
    [section.actions removeObjectAtIndex:sourceIndex];
    [section.actions insertObject:identifier atIndex:destinationIndex];
}

@end

NSArray<NSString *> *SPKProfileCopyInfoSupportedActions(void) {
    return @[
        kSPKActionProfileCopyID,
        kSPKActionProfileCopyUsername,
        kSPKActionProfileCopyName,
        kSPKActionProfileCopyBio,
        kSPKActionProfileCopyLink
    ];
}

NSArray<NSString *> *SPKProfileConfiguredCopyInfoActions(void) {
    NSArray<NSString *> *supported = SPKProfileCopyInfoSupportedActions();
    id storedValue = SPKPreferenceObjectForKey(@"profile_action_btn_copy_info_submenu_actions");
    NSArray *stored = [storedValue isKindOfClass:[NSArray class]] ? storedValue : nil;
    NSArray<NSString *> *filtered = SPKFilteredUniqueActionArray(stored, supported);
    return filtered.count > 0 ? filtered : supported;
}

void SPKProfileSetConfiguredCopyInfoActions(NSArray<NSString *> *actions) {
    SPKPreferenceSetObject(SPKFilteredUniqueActionArray(actions, SPKProfileCopyInfoSupportedActions()),
                           @"profile_action_btn_copy_info_submenu_actions");
    [[NSNotificationCenter defaultCenter] postNotificationName:SPKActionButtonConfigurationDidChangeNotification object:nil];
}
