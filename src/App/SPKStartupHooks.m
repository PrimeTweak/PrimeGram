#import "SPKStartupHooks.h"

#import "../Utils.h"
#import "SPKHookBisect.h"
#import "SPKStabilityGuard.h"

FOUNDATION_EXPORT void SPKInstallLiquidGlassHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallProgressiveBlurHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallFeedActionButtonHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallInboxHeaderButtonHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallFollowingFeedHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallReelsActionButtonHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallStoriesActionButtonHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallStoryAutoSaveHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallDirectAutoSaveHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallMessagesActionButtonHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallAggregatedMediaActionButtonHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallProfileActionButtonHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallProfilePhotoZoomHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallSeenButtonHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallFollowConfirmHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallExternalLinkConfirmHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallProfileFullResPhotoHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallCreateGroupButtonControlHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallConfirmSendHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallSharedLinkCleanupHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallShareLongPressCopyHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallHideMetaAIHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallAccountSwitchHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallAdBlockingEarlyHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallStoryAdBlockingHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallFeedFilteringHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallFeedFilteringFeedHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallNoSuggestedUsersHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallHideMuseHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallLikeConfirmHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallTweakFeedHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallTweakStoryHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallTweakReelsHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallTweakMessagesHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallTweakGeneralUIHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallTweakLaunchCriticalHooks(void);
FOUNDATION_EXPORT void SPKInstallOpenLinkFromClipboardHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallHideExploreGridHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallHideTrendingSearchesHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallNavigationHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallSettingsShortcutsHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallFloatingSettingsButtonHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallNativeSettingsEntryHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallDisableHapticsHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallCopyDescriptionHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallSearchBarIconRemapHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallDetailedColorPickerHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallEnhancedMediaResolutionHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallHideMetricsHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallDisableFeedAutoplayHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallPostCommentConfirmHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallSwipeCloseCommentsHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallCommentActionsHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallCommentSortMenuHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallHideCommentGiftsButtonHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallHideCommentEmojiBarHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallHideMetaAIStoryCameraHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallReelsAutoScrollDefaultHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallHideVisualSearchButtonHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallShareSheetPinsHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallCommentComposerGalleryUploadHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallHideStoryTrayHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallHideRepostButtonHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallDisableHomeButtonRefreshHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallDisableStorySeenHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallStickerInteractConfirmHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallStoryPollVoteCountsHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallHideReelsHeaderHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallReelsPlaybackHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallDisableScrollingReelsHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallFollowIndicatorHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallProfileAnalyzerVisitTrackerHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallProfileAnalyzerAutoRefreshIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallDisableDMStorySeenHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallDisableInstantsCreationHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallInstantsActionButtonHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallInstantsAutoSaveHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallInstantsAllowScreenshotHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallInstantsReactionConfirmHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallInstantsGalleryUploadHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallVisualMsgModifierHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallNoSuggestedChatsHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallChangeThemeConfirmHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallFollowRequestConfirmHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallDisableTypingStatusHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallFullLastActiveHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallShhConfirmHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallHideFriendsMapHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallFakeLocationHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallFriendsMapFakeLocationButtonHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallHiddenChatsHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallCallConfirmHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallDMAudioMsgConfirmHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallDMInteractionConfirmHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallDMRefreshConfirmHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallCaptureHidingHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallProfileHeaderControlsHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallProfileExactFollowerCountHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallAudioPageDownloadHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallNotesActionsHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallHideDirectCallButtonsHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallHideFlagButtonHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallFixDuplicateNotificationsHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallOpenPostNativePushHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallDisableAppIconGestureHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallAppIconResetGuardHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallUnlockStoryPreviewHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallUnlockMessagePreviewHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallHideViewerPlusButtonHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallSearchStoryViewersHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallStoryVideoStickerHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallHideRecentSearchesHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallHideReelsViewerCommentBarHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallHideRecentHighlightsHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallOLEDDarkModeHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallAccurateActiveStatusHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallPresenceNotificationsHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallBackgroundNotificationHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallDirectMessageMenuHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallStoryAudioToggleHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallReelsStopLoopingHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallReelsHoldToPauseHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallRepostDateHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallHideAudioUnavailableToastHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallSquareGridHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallReelsPlaybackControlsHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallStoryPlaybackControlsHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallInstantsManualSeenHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallInstantsHideInInboxHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallTappableTextLinksHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallBrowserLinkRoutingHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallEditsShareFallbackHooksIfNeeded(void);
FOUNDATION_EXPORT void SPKInstallDownloadNotificationRoutingHooks(void);
FOUNDATION_EXPORT void SPKInstallSaveOnLikeHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallExactStoryTimeHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallSendSilentlyHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallSendHDHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallHideMutedIconHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallSwipeUpAccountsHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallInstagramBannerHooksIfEnabled(void);
FOUNDATION_EXPORT void SPKInstallHeaderTapReportHooks(void);

// YES when PrimeGram is off in Tools: no feature is installed, but the settings stay
// reachable.
static BOOL SPKShouldSuppressFeatureHooks(void) {
    return [SPKUtils getBoolPref:@"tools_disable_all"] || SPKStabilityGuardIsSafeStartupMode();
}

// Hooks that open the settings. Always installed.
static void SPKInstallEssentialAccessHooks(void) {
    SPKInstallNavigationHooksIfNeeded();
    // The row in Instagram's settings goes first: the long press is only a fallback when that
    // row could not be added.
    SPKInstallNativeSettingsEntryHooksIfNeeded();
    SPKInstallSettingsShortcutsHooksIfNeeded();
}

// Every installer goes through SPK_INSTALL, so Hook Bisect can skip it at launch.
#define SPK_INSTALL(installer)                                    \
    do {                                                          \
        if (!SPKHookBisectShouldSkipInstaller(#installer))        \
            installer();                                          \
    } while (0)

void SPKInstallLaunchCriticalHooks(void) {
    // Temporary. Also there when PrimeGram is off, to compare.
    SPKInstallHeaderTapReportHooks();
    if (SPKShouldSuppressFeatureHooks()) {
        SPKInstallEssentialAccessHooks();
        return;
    }
    SPKHookBisectSetCurrentSurface(@"Launch");
    // The scroll edge style exists since iOS 26. It is read on every call, so a change applies
    // right away.
    if (SYSTEM_VERSION_GREATER_THAN_OR_EQUAL_TO(@"26.0")) {
        SPK_INSTALL(SPKInstallProgressiveBlurHooksIfEnabled);
    }
    // The glass must be off before Instagram builds its first screen.
    SPK_INSTALL(SPKInstallLiquidGlassHooksIfEnabled);
    // Instagram starts the timer of the green dots while it opens the session.
    SPK_INSTALL(SPKInstallAccurateActiveStatusHooksIfNeeded);
    SPK_INSTALL(SPKInstallTweakLaunchCriticalHooks);
    SPK_INSTALL(SPKInstallFollowingFeedHooksIfEnabled);
    SPK_INSTALL(SPKInstallAdBlockingEarlyHooksIfEnabled);
    // Home asks once, while it is being built, whether it has a row of stories.
    SPK_INSTALL(SPKInstallHideStoryTrayHooksIfEnabled);
    // Home also chooses its row of stories once.
    SPK_INSTALL(SPKInstallUnlockStoryPreviewHooksIfEnabled);
    // Instagram reads the location as soon as the session starts, so the fake one must be in
    // place first.
    SPK_INSTALL(SPKInstallFakeLocationHooksIfNeeded);
    SPK_INSTALL(SPKInstallStoryAdBlockingHooksIfEnabled);
    // Instagram resets the app icon shortly after launch, so the guard goes in first.
    SPK_INSTALL(SPKInstallAppIconResetGuardHooksIfNeeded);
    // A share from Edits can be what opens the app, so its link arrives while the first screen
    // connects.
    SPK_INSTALL(SPKInstallEditsShareFallbackHooksIfNeeded);
    SPK_INSTALL(SPKInstallNavigationHooksIfNeeded);
    SPK_INSTALL(SPKInstallSettingsShortcutsHooksIfNeeded);
    SPK_INSTALL(SPKInstallFloatingSettingsButtonHooksIfNeeded);
    // The row in Instagram's own settings that opens the tweak.
    SPK_INSTALL(SPKInstallNativeSettingsEntryHooksIfNeeded);
}

void SPKInstallFeedSurfaceHooksIfNeeded(void) {
    if (SPKShouldSuppressFeatureHooks()) {
        SPKInstallEssentialAccessHooks();
        return;
    }
    SPKHookBisectSetCurrentSurface(@"Feed");
    SPK_INSTALL(SPKInstallTweakFeedHooksIfNeeded);
    SPK_INSTALL(SPKInstallFeedFilteringFeedHooksIfEnabled);
    SPK_INSTALL(SPKInstallFeedActionButtonHooksIfEnabled);
    SPK_INSTALL(SPKInstallInboxHeaderButtonHooksIfNeeded);
    SPK_INSTALL(SPKInstallLikeConfirmHooksIfNeeded);
    SPK_INSTALL(SPKInstallExternalLinkConfirmHooksIfNeeded);
    SPK_INSTALL(SPKInstallDisableFeedAutoplayHooksIfEnabled);
    SPK_INSTALL(SPKInstallPostCommentConfirmHooksIfEnabled);
    SPK_INSTALL(SPKInstallSwipeCloseCommentsHooksIfEnabled);
    SPK_INSTALL(SPKInstallCommentActionsHooksIfEnabled);
    SPK_INSTALL(SPKInstallCommentSortMenuHooksIfEnabled);
    SPK_INSTALL(SPKInstallHideCommentGiftsButtonHooksIfEnabled);
    SPK_INSTALL(SPKInstallHideCommentEmojiBarHooksIfEnabled);
    SPK_INSTALL(SPKInstallCommentComposerGalleryUploadHooksIfEnabled);
    SPK_INSTALL(SPKInstallHideStoryTrayHooksIfEnabled);
    SPK_INSTALL(SPKInstallHideRepostButtonHooksIfEnabled);
    SPK_INSTALL(SPKInstallDisableHomeButtonRefreshHooksIfEnabled);
    SPK_INSTALL(SPKInstallSaveOnLikeHooksIfEnabled);
    SPK_INSTALL(SPKInstallCopyDescriptionHooksIfEnabled);
    SPK_INSTALL(SPKInstallTappableTextLinksHooksIfEnabled);
    SPK_INSTALL(SPKInstallHideMetricsHooksIfEnabled);
    SPK_INSTALL(SPKInstallDisableAppIconGestureHooksIfEnabled);
}

void SPKInstallStorySurfaceHooksIfNeeded(void) {
    if (SPKShouldSuppressFeatureHooks()) {
        SPKInstallEssentialAccessHooks();
        return;
    }
    SPKHookBisectSetCurrentSurface(@"Stories");
    SPK_INSTALL(SPKInstallTweakStoryHooksIfNeeded);
    SPK_INSTALL(SPKInstallFeedFilteringHooksIfEnabled);
    SPK_INSTALL(SPKInstallStoriesActionButtonHooksIfEnabled);
    SPK_INSTALL(SPKInstallStoryPlaybackControlsHooksIfEnabled);
    SPK_INSTALL(SPKInstallHideAudioUnavailableToastHooksIfEnabled);
    SPK_INSTALL(SPKInstallStoryAutoSaveHooksIfEnabled);
    SPK_INSTALL(SPKInstallSeenButtonHooksIfNeeded);
    SPK_INSTALL(SPKInstallHideMetaAIHooksIfEnabled);
    SPK_INSTALL(SPKInstallHideMetaAIStoryCameraHooksIfNeeded);
    SPK_INSTALL(SPKInstallLikeConfirmHooksIfNeeded);
    SPK_INSTALL(SPKInstallDisableStorySeenHooksIfNeeded);
    SPK_INSTALL(SPKInstallStickerInteractConfirmHooksIfEnabled);
    SPK_INSTALL(SPKInstallStoryPollVoteCountsHooksIfEnabled);
    SPK_INSTALL(SPKInstallExactStoryTimeHooksIfEnabled);
    SPK_INSTALL(SPKInstallDetailedColorPickerHooksIfEnabled);
    SPK_INSTALL(SPKInstallUnlockStoryPreviewHooksIfEnabled);
    SPK_INSTALL(SPKInstallHideViewerPlusButtonHooksIfEnabled);
    SPK_INSTALL(SPKInstallSearchStoryViewersHooksIfEnabled);
    SPK_INSTALL(SPKInstallStoryVideoStickerHooksIfEnabled);
}

void SPKInstallReelsSurfaceHooksIfNeeded(void) {
    if (SPKShouldSuppressFeatureHooks()) {
        SPKInstallEssentialAccessHooks();
        return;
    }
    SPKHookBisectSetCurrentSurface(@"Reels");
    SPK_INSTALL(SPKInstallTweakReelsHooksIfNeeded);
    SPK_INSTALL(SPKInstallReelsActionButtonHooksIfEnabled);
    SPK_INSTALL(SPKInstallFeedFilteringHooksIfEnabled);
    SPK_INSTALL(SPKInstallLikeConfirmHooksIfNeeded);
    SPK_INSTALL(SPKInstallReelsPlaybackHooksIfNeeded);
    SPK_INSTALL(SPKInstallReelsPlaybackControlsHooksIfEnabled);
    SPK_INSTALL(SPKInstallReelsStopLoopingHooksIfNeeded);
    SPK_INSTALL(SPKInstallReelsHoldToPauseHooksIfNeeded);
    SPK_INSTALL(SPKInstallHideReelsHeaderHooksIfEnabled);
    SPK_INSTALL(SPKInstallRepostDateHooksIfEnabled);
    SPK_INSTALL(SPKInstallDisableScrollingReelsHooksIfEnabled);
    SPK_INSTALL(SPKInstallReelsAutoScrollDefaultHooksIfEnabled);
    SPK_INSTALL(SPKInstallHideRepostButtonHooksIfEnabled);
    SPK_INSTALL(SPKInstallHideVisualSearchButtonHooksIfEnabled);
    SPK_INSTALL(SPKInstallHideMetricsHooksIfEnabled);
    SPK_INSTALL(SPKInstallTappableTextLinksHooksIfEnabled);
}

void SPKInstallMessagesSurfaceHooksIfNeeded(void) {
    if (SPKShouldSuppressFeatureHooks()) {
        SPKInstallEssentialAccessHooks();
        return;
    }
    SPKHookBisectSetCurrentSurface(@"Messages");
    SPK_INSTALL(SPKInstallTweakMessagesHooksIfNeeded);
    SPK_INSTALL(SPKInstallDirectAutoSaveHooksIfEnabled);
    SPK_INSTALL(SPKInstallMessagesActionButtonHooksIfEnabled);
    SPK_INSTALL(SPKInstallAggregatedMediaActionButtonHooksIfEnabled);
    SPK_INSTALL(SPKInstallSeenButtonHooksIfNeeded);
    SPK_INSTALL(SPKInstallCreateGroupButtonControlHooksIfEnabled);
    SPK_INSTALL(SPKInstallConfirmSendHooksIfEnabled);
    SPK_INSTALL(SPKInstallHideMetaAIHooksIfEnabled);
    SPK_INSTALL(SPKInstallDisableDMStorySeenHooksIfNeeded);
    SPK_INSTALL(SPKInstallDisableInstantsCreationHooksIfEnabled);
    SPK_INSTALL(SPKInstallInstantsActionButtonHooksIfEnabled);
    SPK_INSTALL(SPKInstallInstantsAutoSaveHooksIfEnabled);
    SPK_INSTALL(SPKInstallInstantsAllowScreenshotHooksIfEnabled);
    SPK_INSTALL(SPKInstallInstantsReactionConfirmHooksIfEnabled);
    SPK_INSTALL(SPKInstallInstantsGalleryUploadHooksIfEnabled);
    SPK_INSTALL(SPKInstallInstantsManualSeenHooksIfEnabled);
    SPK_INSTALL(SPKInstallInstantsHideInInboxHooksIfEnabled);
    SPK_INSTALL(SPKInstallVisualMsgModifierHooksIfEnabled);
    SPK_INSTALL(SPKInstallNoSuggestedChatsHooksIfEnabled);
    SPK_INSTALL(SPKInstallHiddenChatsHooksIfEnabled);
    SPK_INSTALL(SPKInstallChangeThemeConfirmHooksIfEnabled);
    SPK_INSTALL(SPKInstallFollowRequestConfirmHooksIfEnabled);
    SPK_INSTALL(SPKInstallDisableTypingStatusHooksIfEnabled);
    SPK_INSTALL(SPKInstallFullLastActiveHooksIfEnabled);
    SPK_INSTALL(SPKInstallShhConfirmHooksIfNeeded);
    SPK_INSTALL(SPKInstallHideFriendsMapHooksIfEnabled);
    SPK_INSTALL(SPKInstallFriendsMapFakeLocationButtonHooksIfNeeded);
    SPK_INSTALL(SPKInstallCallConfirmHooksIfEnabled);
    SPK_INSTALL(SPKInstallDMAudioMsgConfirmHooksIfEnabled);
    SPK_INSTALL(SPKInstallDMInteractionConfirmHooksIfEnabled);
    SPK_INSTALL(SPKInstallDMRefreshConfirmHooksIfEnabled);
    SPK_INSTALL(SPKInstallNotesActionsHooksIfEnabled);
    SPK_INSTALL(SPKInstallHideDirectCallButtonsHooksIfEnabled);
    SPK_INSTALL(SPKInstallHideFlagButtonHooksIfEnabled);
    SPK_INSTALL(SPKInstallHideMutedIconHooksIfEnabled);
    SPK_INSTALL(SPKInstallSendSilentlyHooksIfEnabled);
    SPK_INSTALL(SPKInstallSendHDHooksIfEnabled);
    SPK_INSTALL(SPKInstallUnlockMessagePreviewHooksIfEnabled);
    SPK_INSTALL(SPKInstallDetailedColorPickerHooksIfEnabled);
    SPK_INSTALL(SPKInstallInboxHeaderButtonHooksIfNeeded);
}

void SPKInstallProfileSurfaceHooksIfNeeded(void) {
    if (SPKShouldSuppressFeatureHooks()) {
        SPKInstallEssentialAccessHooks();
        return;
    }
    SPKHookBisectSetCurrentSurface(@"Profile");
    SPK_INSTALL(SPKInstallProfileActionButtonHooksIfEnabled);
    SPK_INSTALL(SPKInstallProfilePhotoZoomHooksIfEnabled);
    SPK_INSTALL(SPKInstallProfileFullResPhotoHooksIfEnabled);
    SPK_INSTALL(SPKInstallFollowConfirmHooksIfNeeded);
    SPK_INSTALL(SPKInstallNoSuggestedUsersHooksIfEnabled);
    SPK_INSTALL(SPKInstallFollowIndicatorHooksIfEnabled);
    SPK_INSTALL(SPKInstallProfileHeaderControlsHooksIfNeeded);
    SPK_INSTALL(SPKInstallProfileExactFollowerCountHooksIfEnabled);
    SPK_INSTALL(SPKInstallProfileAnalyzerVisitTrackerHooksIfEnabled);
    // Not a hook: refreshes the profile analysis when the last one is too old.
    SPK_INSTALL(SPKInstallProfileAnalyzerAutoRefreshIfNeeded);
    SPK_INSTALL(SPKInstallSettingsShortcutsHooksIfNeeded);
}

void SPKInstallGeneralUIHooksIfNeeded(void) {
    if (SPKShouldSuppressFeatureHooks()) {
        SPKInstallEssentialAccessHooks();
        return;
    }
    SPKHookBisectSetCurrentSurface(@"General UI");
    SPK_INSTALL(SPKInstallAccountSwitchHooksIfNeeded);
    SPK_INSTALL(SPKInstallTweakGeneralUIHooksIfNeeded);
    // Always installed: a download notification can be tapped after the option was turned off.
    SPK_INSTALL(SPKInstallDownloadNotificationRoutingHooks);
    SPK_INSTALL(SPKInstallSharedLinkCleanupHooksIfEnabled);
    // Always installed: the option is read each time a link opens.
    SPK_INSTALL(SPKInstallBrowserLinkRoutingHooksIfNeeded);
    SPK_INSTALL(SPKInstallShareLongPressCopyHooksIfNeeded);
    SPK_INSTALL(SPKInstallShareSheetPinsHooksIfNeeded);
    SPK_INSTALL(SPKInstallHideMetaAIHooksIfEnabled);
    // Always installed: both options are read when needed.
    SPK_INSTALL(SPKInstallHideMuseHooksIfNeeded);
    SPK_INSTALL(SPKInstallNoSuggestedUsersHooksIfEnabled);
    SPK_INSTALL(SPKInstallOpenLinkFromClipboardHooksIfEnabled);
    SPK_INSTALL(SPKInstallHideExploreGridHooksIfEnabled);
    SPK_INSTALL(SPKInstallSquareGridHooksIfEnabled);
    SPK_INSTALL(SPKInstallHideTrendingSearchesHooksIfEnabled);
    SPK_INSTALL(SPKInstallNavigationHooksIfNeeded);
    SPK_INSTALL(SPKInstallSettingsShortcutsHooksIfNeeded);
    SPK_INSTALL(SPKInstallDisableHapticsHooksIfEnabled);
    SPK_INSTALL(SPKInstallCopyDescriptionHooksIfEnabled);
    SPK_INSTALL(SPKInstallSearchBarIconRemapHooksIfNeeded);
    SPK_INSTALL(SPKInstallEnhancedMediaResolutionHooksIfEnabled);
    SPK_INSTALL(SPKInstallAudioPageDownloadHooksIfNeeded);
    SPK_INSTALL(SPKInstallCaptureHidingHooksIfNeeded);
    SPK_INSTALL(SPKInstallFixDuplicateNotificationsHooksIfNeeded);
    SPK_INSTALL(SPKInstallOpenPostNativePushHooksIfNeeded);
    SPK_INSTALL(SPKInstallHideRecentSearchesHooksIfEnabled);
    SPK_INSTALL(SPKInstallHideReelsViewerCommentBarHooksIfEnabled);
    SPK_INSTALL(SPKInstallHideRecentHighlightsHooksIfEnabled);
    SPK_INSTALL(SPKInstallOLEDDarkModeHooksIfEnabled);
    SPK_INSTALL(SPKInstallBackgroundNotificationHooksIfNeeded);
    // Always installed: the options are read at each event.
    SPK_INSTALL(SPKInstallPresenceNotificationsHooksIfNeeded);
    SPK_INSTALL(SPKInstallInstagramBannerHooksIfEnabled);
    SPK_INSTALL(SPKInstallSwipeUpAccountsHooksIfEnabled);
    SPK_INSTALL(SPKInstallDirectMessageMenuHooksIfNeeded);
    SPK_INSTALL(SPKInstallStoryAudioToggleHooksIfEnabled);
}

void SPKInstallEnabledFeatureHooks(void) {
    if (SPKShouldSuppressFeatureHooks()) {
        SPKInstallEssentialAccessHooks();
        return;
    }
    SPKInstallGeneralUIHooksIfNeeded();
    SPKInstallFeedSurfaceHooksIfNeeded();
    SPKInstallStorySurfaceHooksIfNeeded();
    SPKInstallReelsSurfaceHooksIfNeeded();
    SPKInstallMessagesSurfaceHooksIfNeeded();
    SPKInstallProfileSurfaceHooksIfNeeded();
}
