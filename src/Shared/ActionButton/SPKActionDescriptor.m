#import "SPKActionDescriptor.h"
#import "ActionButtonCore.h"

@implementation SPKActionDescriptor

+ (instancetype)descriptorWithIdentifier:(NSString *)identifier
                                   title:(NSString *)title
                                iconName:(NSString *)iconName {
    SPKActionDescriptor *descriptor = [[self alloc] init];
    descriptor.identifier = identifier;
    descriptor.title = title;
    descriptor.iconName = iconName;
    return descriptor;
}

+ (NSArray<SPKActionDescriptor *> *)descriptors {
    static NSArray<SPKActionDescriptor *> *descriptors = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        descriptors = @[
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionDownloadLibrary
                                                    title:@"Save to Photos"
                                                 iconName:@"download"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionDownloadShare
                                                    title:@"Share"
                                                 iconName:@"share"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionCopyDownloadLink
                                                    title:@"Copy download link"
                                                 iconName:@"link"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionCopyMedia
                                                    title:@"Copy media"
                                                 iconName:@"copy"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionDownloadGallery
                                                    title:@"Save to Gallery"
                                                 iconName:@"sparkle_gallery"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionTrimSave
                                                    title:@"Trim & save"
                                                 iconName:@"trim"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionEditSave
                                                    title:@"Edit & save"
                                                 iconName:@"crop"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionDownloadAudio
                                                    title:@"Save audio to Files"
                                                 iconName:@"audio_download"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionDownloadAudioShare
                                                    title:@"Share audio"
                                                 iconName:@"share"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionDownloadAudioGallery
                                                    title:@"Save audio to Gallery"
                                                 iconName:@"sparkle_gallery"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionPlayAudio
                                                    title:@"Play audio"
                                                 iconName:@"play"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionCopyAudioURL
                                                    title:@"Copy audio link"
                                                 iconName:@"link"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionDownloadAllLibrary
                                                    title:@"Save all to Photos"
                                                 iconName:@"download"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionDownloadAllShare
                                                    title:@"Share all"
                                                 iconName:@"share"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionDownloadAllGallery
                                                    title:@"Save all to Gallery"
                                                 iconName:@"sparkle_gallery"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionDownloadAllClipboard
                                                    title:@"Copy all media"
                                                 iconName:@"copy"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionDownloadAllLinks
                                                    title:@"Copy download links"
                                                 iconName:@"link"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionDownloadAll
                                                    title:@"Download all"
                                                 iconName:@"more"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionExpand
                                                    title:@"Expand"
                                                 iconName:@"expand"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionViewThumbnail
                                                    title:@"View thumbnail"
                                                 iconName:@"photo_gallery"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionCopyCaption
                                                    title:@"Copy caption"
                                                 iconName:@"caption"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionCopyLink
                                                    title:@"Copy story link"
                                                 iconName:@"link"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionOpenTopicSettings
                                                    title:@"Settings"
                                                 iconName:@"settings"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionDeletedMessagesLog
                                                    title:@"Deleted messages"
                                                 iconName:@"channels"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionRepost
                                                    title:@"Repost"
                                                 iconName:@"repost"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionToggleStorySeenUserRule
                                                    title:@"Mark stories as seen"
                                                 iconName:@"eye"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionToggleStoryAutoSaveUserRule
                                                    title:@"Auto-save stories"
                                                 iconName:@"download"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionToggleDirectAutoSaveThreadRule
                                                    title:@"Auto-save this chat"
                                                 iconName:@"download"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionToggleInstantsAutoSaveUserRule
                                                    title:@"Auto-save Instants"
                                                 iconName:@"download"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionToggleProfileStorySeenUserRule
                                                    title:@"Mark stories as seen"
                                                 iconName:@"eye"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionToggleProfileMessagesSeenUserRule
                                                    title:@"Mark messages as seen"
                                                 iconName:@"eye"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionStoryMentionsSheet
                                                    title:@"Story mentions"
                                                 iconName:@"mention"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionProfileCopyInfo
                                                    title:@"Copy info"
                                                 iconName:@"info"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionProfileCopyID
                                                    title:@"Copy ID"
                                                 iconName:@"key"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionProfileCopyUsername
                                                    title:@"Copy username"
                                                 iconName:@"username"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionProfileCopyName
                                                    title:@"Copy name"
                                                 iconName:@"text"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionProfileCopyBio
                                                    title:@"Copy bio"
                                                 iconName:@"caption"],
            [SPKActionDescriptor descriptorWithIdentifier:kSPKActionProfileCopyLink
                                                    title:@"Copy profile link"
                                                 iconName:@"link"],
            [SPKActionDescriptor descriptorWithIdentifier:@"more"
                                                    title:@"More"
                                                 iconName:@"more"],
            [SPKActionDescriptor descriptorWithIdentifier:@"action"
                                                    title:@"Actions"
                                                 iconName:@"action"]
        ];
    });
    return descriptors;
}

+ (nullable instancetype)descriptorForIdentifier:(NSString *)identifier {
    for (SPKActionDescriptor *descriptor in [self descriptors]) {
        if ([descriptor.identifier isEqualToString:identifier]) {
            return descriptor;
        }
    }
    return nil;
}

@end

NSString *SPKActionDescriptorDisplayTitle(NSString *identifier, NSString *topicTitle) {
    if ([identifier isEqualToString:kSPKActionOpenTopicSettings] && topicTitle.length > 0) {
        return [NSString stringWithFormat:@"%@ settings", topicTitle];
    }
    SPKActionDescriptor *descriptor = [SPKActionDescriptor descriptorForIdentifier:identifier];
    return descriptor.title ?: @"Action";
}

NSString *SPKActionDescriptorIconName(NSString *identifier) {
    SPKActionDescriptor *descriptor = [SPKActionDescriptor descriptorForIdentifier:identifier];
    return descriptor.iconName ?: @"action";
}
