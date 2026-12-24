#import "../../InstagramHeaders.h"
#import "../../Utils.h"
#import "ExternalShareOptionHiding.h"

static inline BOOL SPKHideMetaAIDirect(void) {
    return [SPKUtils getBoolPref:@"general_hide_meta_ai_msgs"];
}

static inline BOOL SPKHideMetaAIExplore(void) {
    return [SPKUtils getBoolPref:@"general_hide_meta_ai_explore"];
}

static inline BOOL SPKHideMetaAIComments(void) {
    return [SPKUtils getBoolPref:@"general_hide_meta_ai_comments"];
}

static inline BOOL SPKHideMetaAICreation(void) {
    return [SPKUtils getBoolPref:@"general_hide_meta_ai_creation"];
}

static inline BOOL SPKHideMetaAIGlobal(void) {
    return [SPKUtils getBoolPref:@"general_hide_meta_ai_global"];
}

// The list without the rows that belong to Meta AI.
static NSArray *SPKHideMetaAIRows(NSArray *rows, BOOL (^isMetaAI)(id row)) {
    NSMutableArray *kept = [NSMutableArray arrayWithCapacity:rows.count];
    for (id row in rows) {
        if (!isMetaAI(row))
            [kept addObject:row];
    }
    return [kept copy];
}

// Writes one field of an Instagram configuration object. The fields are generated at build
// time, so a name that no longer exists raises an exception.
static void SPKHideMetaAISet(id config, NSString *field, id value) {
    @try {
        [config setValue:value forKeyPath:field];
    } @catch (NSException *exception) {
        SPKLog(@"General", @"Could not hide a Meta AI button: %@", exception.reason);
    }
}

// Removes "Restyle" (31) and "Make AI image" (41) from a message's long-press menu.
static NSArray *SPKHideMetaAIDirectMenuOptions(NSArray *options) {
    if (!SPKHideMetaAIDirect() || ![options isKindOfClass:NSArray.class])
        return options;
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"NOT (SELF IN %@)", @[ @(31), @(41) ]];
    return [options filteredArrayUsingPredicate:predicate];
}

// YES for a search bar that belongs to the messages.
static BOOL SPKHideMetaAISearchBarIsInMessages(UIView *view) {
    while (view && ![view isKindOfClass:%c(IGSearchBar)])
        view = view.superview;
    id delegate = [(IGSearchBar *)view rightAccessoryButtonDelegate];
    return delegate && [NSStringFromClass([delegate class]) containsString:@"IGDirect"];
}

// YES for a person of the list who is in fact an AI.
static BOOL SPKHideMetaAIRecipientIsBot(id recipient) {
    return ([recipient respondsToSelector:@selector(isMetaAiBot)] && [(IGDirectShareRecipient *)recipient isMetaAiBot]) ||
           ([recipient respondsToSelector:@selector(isConnectedAIBot)] && [(IGDirectShareRecipient *)recipient isConnectedAIBot]) ||
           [SPKUtils getIvarForObj:recipient name:"_genAIBotMetadata"] != nil;
}

%group SPKHideMetaAIHooks

#pragma mark - Messages

// The Meta AI button of the search bars in messages, when it is still on screen.
%hook _TtC31IGDirectInboxSearchBarPresenter31IGDirectInboxSearchBarPresenter
- (void)searchBarMetaAIButtonTappedOnSearchBar:(id)searchBar {
    if (!SPKHideMetaAIDirect())
        %orig;
}

- (void)searchBarMetaAIVoiceButtonTappedOnSearchBar:(id)searchBar {
    if (!SPKHideMetaAIDirect())
        %orig;
}
%end

%hook IGDirectInboxSearchController
- (void)searchBarMetaAIButtonTappedOnSearchBar:(id)searchBar {
    if (!SPKHideMetaAIDirect())
        %orig;
}

- (void)searchBarMetaAIVoiceButtonTappedOnSearchBar:(id)searchBar {
    if (!SPKHideMetaAIDirect())
        %orig;
}
%end

// The AI sections of the message search.
%hook IGDirectInboxSearchSectionComponentHelpers
+ (id)querySectionPartitioningComponentsWithEnableUnconnectedChannelRecommendations:(BOOL)channels
                                                                   includeGenAIBots:(BOOL)bots
                                                            includeAskMetaAISection:(BOOL)askMetaAI
                                                        includeMetaAISnippetSection:(BOOL)snippet
                                                             enableNewSecionTitles:(BOOL)newTitles
                                                     enableMoreAccountsSectionTitle:(BOOL)moreAccounts
                                                             maxInitialGenAIResults:(long long)maxBots
                                                   maxInitialTypeaheadPromptResults:(long long)maxPrompts
                                                             suggestedSectionParams:(id)suggested
                                                              discoverSectionParams:(id)discover
                                                    interestBasedChatsSectionParams:(id)interests
                                                                       sectionOrder:(id)order {
    BOOL allowed = !SPKHideMetaAIDirect();
    return %orig(channels, bots && allowed, askMetaAI && allowed, snippet && allowed, newTitles, moreAccounts,
                 maxBots, maxPrompts, suggested, discover, interests, order);
}
%end

// The AI chats entry and the suggested AIs of the new message page. A title is removed too when
// nothing is left under it.
%hook IGDirectThreadCreationViewController
- (id)objectsForListAdapter:(id)arg1 {
    NSArray *rows = %orig;
    if (!SPKHideMetaAIDirect())
        return rows;

    NSMutableArray *kept = [NSMutableArray arrayWithCapacity:rows.count];
    BOOL removedUnderTitle = NO;
    for (id row in rows) {
        if ([row isKindOfClass:%c(IGLabelItemViewModel)]) {
            if (removedUnderTitle && [kept.lastObject isKindOfClass:%c(IGLabelItemViewModel)])
                [kept removeLastObject];
            removedUnderTitle = NO;
        } else if (([row isKindOfClass:%c(IGDirectCreateChatCellViewModel)] && [[row diffIdentifier] isEqual:@"agents"]) ||
                   ([row isKindOfClass:%c(IGDirectRecipientCellViewModel)] && SPKHideMetaAIRecipientIsBot([row recipient]))) {
            removedUnderTitle = YES;
            continue;
        }
        [kept addObject:row];
    }
    if (removedUnderTitle && [kept.lastObject isKindOfClass:%c(IGLabelItemViewModel)])
        [kept removeLastObject];
    return [kept copy];
}
%end

// The "Summarize" button above new messages. Instagram has two versions of it.
%hook _TtC48IGDirectThreadViewMetaAISummaryFeatureController48IGDirectThreadViewMetaAISummaryFeatureController
- (BOOL)shouldShowInThreadFloatingButtonForNewMessagesSeparatorViewModel:(id)viewModel entryPointIsInboxSummaryShortcut:(BOOL)fromInbox {
    return SPKHideMetaAIDirect() ? NO : %orig;
}
%end

%hook _TtC54IGDirectThreadViewMetaAISummaryModernFeatureController54IGDirectThreadViewMetaAISummaryModernFeatureController
- (BOOL)shouldShowInThreadFloatingButtonForNewMessagesSeparatorViewModel:(id)viewModel entryPointIsInboxSummaryShortcut:(BOOL)fromInbox {
    return SPKHideMetaAIDirect() ? NO : %orig;
}
%end

// The same summary, inside the conversation.
%hook _TtC26IGDirectMetaAISummaryUtils26IGDirectMetaAISummaryUtils
+ (BOOL)isAISummaryEnabledForUser:(id)user
                              launcherSet:(id)launcherSet
                           threadMetadata:(id)metadata
      isGroupThreadOrEligible1To1Thread:(BOOL)eligible
            recipientsIncludeBusinessUser:(BOOL)business
    canShareChatMessagesWithMetaAiAir131:(BOOL)canShare {
    return SPKHideMetaAIDirect() ? NO : %orig;
}
%end

// Meta AI and /imagine in the composer's command list.
%hook IGDirectCommandSystemListViewController
- (id)objectsForListAdapter:(id)arg1 {
    NSArray *rows = %orig;
    if (!SPKHideMetaAIDirect())
        return rows;
    return SPKHideMetaAIRows(rows, ^BOOL(id row) {
        if (![row isKindOfClass:%c(IGDirectCommandSystemViewModel)])
            return NO;
        IGDirectCommandSystemRow *commandRow = (IGDirectCommandSystemRow *)[(IGDirectCommandSystemViewModel *)row row];
        IGDirectCommandSystemResult *command = MSHookIvar<IGDirectCommandSystemResult *>(commandRow, "_commandResult_command");
        return [[command title] isEqualToString:@"Meta AI"] || [[command commandString] hasPrefix:@"/imagine"];
    });
}
%end

// The Imagine tile of the photo picker.
%hook IGDirectMediaPickerViewController
- (id)initWithUserSession:(id)arg1
                        config:(IGDirectMediaPickerConfig *)config
                  capabilities:(id)arg3
                threadMetadata:(id)arg4
                 messageSender:(id)arg5
        cutoutOptimisticSender:(id)arg6
    cutoutStickerFactorySender:(id)arg7
         threadAnalyticsLogger:(id)arg8
          multimodalPerfLogger:(id)arg9
          localSendSpeedLogger:(id)arg10
        sendAttributionFactory:(id)arg11 {
    if (SPKHideMetaAIDirect())
        SPKHideMetaAISet(config, @"galleryConfig.isImagineEntryPointEnabled", @NO);
    return %orig(arg1, [config copy], arg3, arg4, arg5, arg6, arg7, arg8, arg9, arg10, arg11);
}
%end

// "Write with Meta AI" in the composer.
%hook _TtC16IGDirectComposer16IGDirectComposer
- (void)setConfig:(id)config {
    if (SPKHideMetaAIDirect())
        SPKHideMetaAISet(config, @"writeWithAIEnabled", @NO);
    %orig;
}

- (id)initWithLayoutSpecProvider:(id)arg1 userSession:(id)arg2 mobileConfig:(id)arg3 config:(id)config style:(id)arg5 text:(id)arg6 shouldUpdateModeLater:(BOOL)arg7 {
    if (SPKHideMetaAIDirect())
        SPKHideMetaAISet(config, @"writeWithAIEnabled", @NO);
    return %orig;
}
%end

// The rewrite button of story replies.
%hook _TtC11IGAIRewrite32IGAIRewriteStoryRepliesPresenter
- (BOOL)shouldShowAIRewriteButton:(id)arg1 input:(id)arg2 {
    return SPKHideMetaAIDirect() ? NO : %orig;
}
%end

// AI stickers in the sticker tray.
%hook IGStickerTrayListAdapterDataSource
- (id)objectsForListAdapter:(id)arg1 {
    NSArray *rows = %orig;
    if (!SPKHideMetaAIDirect())
        return rows;
    return SPKHideMetaAIRows(rows, ^BOOL(id row) {
        return [row isKindOfClass:%c(IGDirectUnifiedComposerAIStickerModel)];
    });
}
%end

// The long-press menu of a message.
%hook _TtC32IGDirectMessageMenuConfiguration32IGDirectMessageMenuConfiguration
+ (id)menuConfigurationWithEligibleOptions:(id)options
                          messageViewModel:(id)arg2
                               contentType:(id)arg3
                                 isSticker:(_Bool)arg4
                            isMusicSticker:(_Bool)arg5
                          directNuxManager:(id)arg6
                       sessionUserDefaults:(id)arg7
                              mobileConfig:(id)arg8
                               userSession:(id)arg9
                                tapHandler:(id)arg10
                     moreSubmenuTapHandler:(id)arg11
                 moreSubmenuItemTapHandler:(id)arg12 {
    return %orig(SPKHideMetaAIDirectMenuOptions(options), arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9, arg10, arg11, arg12);
}
%end

// The Restyle button of a photo opened from a chat.
%hook _TtC44IGDirectAggregatedMediaViewerComponentsSwift63IGDirectAggregatedMediaViewerViewControllerTitleViewModelObject
- (id)initWithAuthorProfileImage:(id)arg1
                  authorUsername:(id)arg2
                      canForward:(_Bool)arg3
                         canSave:(_Bool)arg4
                   canAddToStory:(_Bool)arg5
                canShowAIRestyle:(_Bool)arg6
                       canUnsend:(_Bool)arg7
                       canReport:(_Bool)arg8
                   displayConfig:(id)arg9
                       isPending:(_Bool)arg10
             isMoreMenuListStyle:(_Bool)arg11
             senderIsCurrentUser:(_Bool)arg12
             shouldHideInfoViews:(_Bool)arg13
                        subtitle:(id)arg14
                      entryPoint:(long long)arg15
                    canTapAuthor:(_Bool)arg16 {
    BOOL showAiRestyle = SPKHideMetaAIDirect() ? false : arg6;

    return %orig(arg1, arg2, arg3, arg4, arg5, showAiRestyle, arg7, arg8, arg9, arg10, arg11, arg12, arg13, arg14, arg15, arg16);
}
%end

// The "create with AI" entry of the chat theme picker.
%hook IGDirectThreadThemePickerViewController
- (id)objectsForListAdapter:(id)arg1 {
    NSArray *rows = %orig;
    if (!SPKHideMetaAIDirect())
        return rows;
    return SPKHideMetaAIRows(rows, ^BOOL(id row) {
        return [row isKindOfClass:%c(IGDirectThreadThemePickerOption)] &&
               [[row valueForKey:@"themeId"] isEqualToString:@"direct_ai_theme_creation"];
    });
}
%end

// Meta AI in the list of people to share with.
%hook IGDirectRecipientListViewController
- (id)objectsForListAdapter:(id)arg1 {
    NSArray *rows = %orig;
    if (!SPKHideMetaAIDirect())
        return rows;
    return SPKHideMetaAIRows(rows, ^BOOL(id row) {
        return [row isKindOfClass:%c(IGDirectRecipientCellViewModel)] &&
               ([[[row recipient] threadName] isEqualToString:@"Meta AI"] || SPKHideMetaAIRecipientIsBot([row recipient]));
    });
}

- (void)searchBarMetaAIButtonTappedOnSearchBar:(id)searchBar {
    if (!SPKHideMetaAIDirect())
        %orig;
}

- (void)searchBarMetaAIVoiceButtonTappedOnSearchBar:(id)searchBar {
    if (!SPKHideMetaAIDirect())
        %orig;
}
%end

%hook IGDirectRecipientPickerViewController
- (void)searchBarMetaAIButtonTappedOnSearchBar:(id)searchBar {
    if (!SPKHideMetaAIDirect())
        %orig;
}

- (void)searchBarMetaAIVoiceButtonTappedOnSearchBar:(id)searchBar {
    if (!SPKHideMetaAIDirect())
        %orig;
}
%end

#pragma mark - Explore

// The Meta AI summary above search results.
%hook IGDiscoveryListKitGQLDataSource
- (id)objectsForListAdapter:(id)arg1 {
    NSArray *rows = %orig;
    if (!SPKHideMetaAIExplore())
        return rows;
    return SPKHideMetaAIRows(rows, ^BOOL(id row) {
        return [row isKindOfClass:%c(IGSearchMetaAIHCMModel)];
    });
}
%end

// The Meta AI ring in the search bar. In messages, it follows the option for messages.
%hook IGSearchBarDonutButton
- (void)didMoveToWindow {
    %orig;

    if (SPKHideMetaAIExplore() || (SPKHideMetaAIDirect() && SPKHideMetaAISearchBarIsInMessages(self))) {
        [self removeFromSuperview];
    }
}
%end

#pragma mark - Comments

// Suggested AI searches above the comments.
%hook IGCommentConfig
- (id)initWithUserSession:(id)session
       commentThreadConfiguration:(IGCommentThreadConfiguration *)threadConfig
    sponsoredSupportConfiguration:(id)supportConfig
              CTAPresenterContext:(id)context
                        replyText:(id)text
                  loggingDelegate:(id)loggingDelegate
         presentingViewController:(id)vc
       childCommentThreadDelegate:(id)threadDelegate {
    if (SPKHideMetaAIComments())
        SPKHideMetaAISet(threadConfig, @"disableMetaAICarousel", @YES);
    return %orig;
}
%end

%hook _TtC34IGCommentThreadAICarouselPillSwift30IGCommentThreadAICarouselSwift
- (id)initWithLauncherSet:(id)arg1 hasSearchPrefix:(BOOL)arg2 floatsAsCenteredPill:(BOOL)arg3 {
    if (SPKHideMetaAIComments()) {
        return nil;
    }

    return %orig;
}
%end

#pragma mark - Creation

// The AI tools of the gallery's toolbar.
%hook _TtC27IGGalleryDestinationToolbar31IGGalleryDestinationToolbarView
- (void)setTools:(id)tools {
    if (SPKHideMetaAICreation()) {
        NSPredicate *predicate = [NSPredicate predicateWithFormat:@"NOT (SELF IN %@)", @[ @(9), @(10), @(11) ]];
        tools = [tools filteredArrayUsingPredicate:predicate];
    }
    %orig(tools);
}
%end

// The AI fonts of the story text tool.
%hook _TtC30IGStoryPostCaptureTextControls22IGCreationTextToolView
- (id)initWithMenuConfiguration:(unsigned long long)configuration
                    launcherSet:(id)launcherSet
             creationEntryPoint:(long long)entryPoint
               isAIFontsEnabled:(BOOL)aiFonts
                genAINuxManager:(id)nuxManager
                  showFontBadge:(BOOL)badge {
    return %orig(configuration, launcherSet, entryPoint, aiFonts && !SPKHideMetaAICreation(), nuxManager, badge);
}
%end

// Text and image rewriting in the story text tool.
%hook IGStoryTextMentionLocationPickerView
- (id)initWithIsTextRewriteEnabled:(_Bool)arg1
             isImageRewriteEnabled:(_Bool)arg2
      isStackedToolSelectorEnabled:(_Bool)arg3
          isMentionLocationVisible:(_Bool)arg4
           isEnabledForFeedCaption:(_Bool)arg5
                  isFeedEntryPoint:(_Bool)arg6 {
    BOOL allowed = !SPKHideMetaAICreation();
    return %orig(arg1 && allowed, arg2 && allowed, arg3, arg4, arg5, arg6);
}
%end

// The story editor's buttons without the AI background and Restyle. An entry is either a
// button or a wrapper that holds a button and its label.
static NSArray *SPKCreationToolbarButtonsWithoutAI(id buttons) {
    if (!SPKHideMetaAICreation() || ![buttons isKindOfClass:NSArray.class])
        return buttons;

    static NSSet<NSString *> *hiddenIdentifiers;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        hiddenIdentifiers = [NSSet setWithObjects:@"contextual-background", @"ai-modify", nil];
    });

    return [(NSArray *)buttons filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(id obj, NSDictionary *bindings) {
                                   id button = obj;
                                   if (![button isKindOfClass:UIView.class])
                                       button = [obj respondsToSelector:@selector(button)] ? [(IGCreationActionBarLabeledButton *)obj button] : nil;
                                   if (![button isKindOfClass:UIView.class])
                                       return YES;
                                   NSString *identifier = ((UIView *)button).accessibilityIdentifier;
                                   return !(identifier && [hiddenIdentifiers containsObject:identifier]);
                               }]];
}

%hook _TtC17IGCreationOSSwift19IGCreationHeaderBar
- (void)setButtons:(id)buttons {
    %orig(SPKCreationToolbarButtonsWithoutAI(buttons));
}

- (void)setButtons:(id)buttons maxItems:(NSInteger)max {
    %orig(SPKCreationToolbarButtonsWithoutAI(buttons), max);
}
%end

#pragma mark - Everywhere

// Turns a search bar branded with Meta AI back into a plain one.
static id SPKHideMetaAISearchBarConfig(id config) {
    if (!SPKHideMetaAIGlobal())
        return config;
    if ([[config valueForKey:@"placeholder"] containsString:@"Meta AI"]) {
        SPKHideMetaAISet(config, @"placeholder", @"Search");
        SPKHideMetaAISet(config, @"shouldAnimatePlaceholder", @NO);
        SPKHideMetaAISet(config, @"leftIconStyle", @0);
        SPKHideMetaAISet(config, @"rightButtonStyle", @0);
    }
    return [config copy];
}

%hook IGSearchBar
- (id)initWithConfig:(id)config {
    return %orig(SPKHideMetaAISearchBarConfig(config));
}

- (id)initWithConfig:(id)config userSession:(id)arg2 {
    return %orig(SPKHideMetaAISearchBarConfig(config), arg2);
}

- (void)setConfig:(id)config {
    %orig(SPKHideMetaAISearchBarConfig(config));
}
%end

@interface IGDirectMessageCellShortcutView : UIView
@end

@interface IGDirectMessageCellShortcutManager : NSObject
@end

// Recognizes the Restyle shortcut beside a message by its tap action, its type, its picture,
// its identifier, then its English label.
static BOOL SPKShortcutViewIsMetaAI(UIView *shortcutView) {
    if (![shortcutView isKindOfClass:UIView.class])
        return NO;
    @try {
        UIButton *iconButton = MSHookIvar<UIButton *>(shortcutView, "_iconButton");
        if (iconButton == nil)
            return NO;
        if ([SPKUtils control:iconButton hasTapActionContaining:@"Restyle"])
            return YES;
        if (MSHookIvar<long long>(shortcutView, "_shortcutType") == 6)
            return YES;
        if ([[SPKUtils igImageNameForImage:iconButton.currentImage] containsString:@"gen_ai"])
            return YES;

        NSString *identifier = iconButton.accessibilityIdentifier ?: @"";
        if ([identifier containsString:@"restyle"] || [identifier containsString:@"meta_ai"])
            return YES;

        NSString *label = iconButton.accessibilityLabel ?: @"";
        return ([label caseInsensitiveCompare:@"Restyle"] == NSOrderedSame ||
                [label caseInsensitiveCompare:@"Create with Meta AI"] == NSOrderedSame);
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

// Removes the shortcut from the manager's own list, before layout, so the other shortcuts
// take its place.
%hook IGDirectMessageCellShortcutManager
- (void)configureWithEligibleViewModels:(id)models
          needsUserInterfaceStyleUpdate:(BOOL)update
                      reactionPillColor:(id)pillColor
                        normalTintColor:(id)tintColor {
    %orig;

    if (!(SPKHideMetaAIDirect() || SPKHideMetaAIGlobal()))
        return;

    @try {
        NSMutableArray *order = MSHookIvar<NSMutableArray *>(self, "_shortcutViewsInDisplayOrder");
        NSMutableDictionary *byType = MSHookIvar<NSMutableDictionary *>(self, "_viewsByType");
        if (![order isKindOfClass:NSArray.class])
            return;

        for (UIView *shortcutView in [order copy]) {
            if (!SPKShortcutViewIsMetaAI(shortcutView))
                continue;

            [order removeObjectIdenticalTo:shortcutView];
            if ([byType isKindOfClass:NSDictionary.class]) {
                for (id key in [byType allKeys]) {
                    if (byType[key] == shortcutView)
                        [byType removeObjectForKey:key];
                }
            }
            [shortcutView removeFromSuperview];
        }
    } @catch (NSException *exception) {
        SPKLog(@"General", @"Could not remove the Meta AI shortcut: %@", exception.reason);
    }
}
%end

// Identifiers of Meta AI buttons.
static BOOL SPKHideMetaAIMatchesIdentifier(NSString *identifier) {
    if (!SPKHideMetaAIDirect() && !SPKHideMetaAICreation() && !SPKHideMetaAIGlobal())
        return NO;
    for (NSString *part in @[ @"meta_ai", @"restyle", @"magic_mod", @"imagine" ]) {
        if ([identifier containsString:part])
            return YES;
    }
    return NO;
}

%hook UIButton
- (void)didMoveToWindow {
    %orig;

    if (SPKHideMetaAIMatchesIdentifier(self.accessibilityIdentifier)) {
        self.hidden = YES;
        [self removeFromSuperview];
    }
}

- (void)setAccessibilityIdentifier:(NSString *)accessibilityIdentifier {
    %orig;

    if (SPKHideMetaAIMatchesIdentifier(accessibilityIdentifier)) {
        self.hidden = YES;
        [self removeFromSuperview];
    }
}
%end

// The Meta AI destination of the share sheet.
%hook _TtC22IGExternalShareOptions26IGExternalShareOptionsView
- (void)layoutSubviews {
    %orig;
    if (!SPKHideMetaAIGlobal())
        return;
    SPKExternalShareOptionsViewCollapseMatching(self, ^BOOL(NSString *loggingName) {
        return [loggingName isEqualToString:@"meta_ai"];
    });
}
%end

%end

extern "C" void SPKInstallHideMetaAIHooksIfEnabled(void) {
    if (!SPKHideMetaAIDirect() &&
        !SPKHideMetaAIExplore() &&
        !SPKHideMetaAIComments() &&
        !SPKHideMetaAICreation() &&
        !SPKHideMetaAIGlobal()) {
        return;
    }

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKHideMetaAIHooks,
                       IGDirectMediaPickerViewController = SPKResolveIGClass(@"IGDirectMediaPicker.IGDirectMediaPickerViewController"));
    });
}
