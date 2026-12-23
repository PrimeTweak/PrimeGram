#import "DMGifSave.h"

#import <UIKit/UIKit.h>
#import <objc/message.h>

#import "../../AssetUtils.h"
#import "../../Shared/Downloads/SPKDownloadHelpers.h"
#import "../../Shared/Gallery/SPKGallerySaveMetadata.h"
#import "../../Shared/Messages/SPKDirectMenuElement.h"
#import "../../Shared/Messages/SPKDirectReflection.h"
#import "../../Shared/UI/SPKNotificationCenter.h"
#import "../../Utils.h"

static id sSPKDMGifSaveMedia = nil;

BOOL SPKDMGifSaveEnabled(void) {
    return [SPKUtils getBoolPref:@"msgs_save_gifs"];
}

void SPKDMGifSaveNoteMenuViewModel(id viewModel) {
    id media = SPKDMGifSaveEnabled() ? SPKDirectValueForSelectorNamed(viewModel, @"mediaModel") : nil;
    Class mediaClass = NSClassFromString(@"IGDirectAnimatedMediaViewModel");
    sSPKDMGifSaveMedia = mediaClass && [media isKindOfClass:mediaClass] ? media : nil;
    // The menu is built within this turn of the run loop: nothing later may reuse the message.
    dispatch_async(dispatch_get_main_queue(), ^{
        sSPKDMGifSaveMedia = nil;
    });
}

// The GIF file itself where there is one: Photos animates it, and not a WebP.
static NSURL *SPKDMGifSaveURL(id media) {
    id gif = SPKDirectValueForSelectorNamed(SPKDirectValueForSelectorNamed(media, @"imageModel"), @"gifConfig");
    NSString *gifURL = SPKDirectStringValue(SPKDirectValueForSelectorNamed(gif, @"url"));
    if (gifURL)
        return [NSURL URLWithString:gifURL];

    NSURL *shown = SPKDirectValueForSelectorNamed(media, @"url");
    if (![shown isKindOfClass:[NSURL class]] || ![shown.scheme hasPrefix:@"http"])
        return nil;
    NSString *identifier = SPKDirectStringValue(SPKDirectValueForSelectorNamed(media, @"pk"));
    if (identifier && [shown.host hasSuffix:@"giphy.com"])
        return [NSURL URLWithString:[NSString stringWithFormat:@"https://media.giphy.com/media/%@/giphy.gif", identifier]];
    return shown;
}

NSArray *SPKDMGifSaveElementsForMenu(NSArray *elements) {
    id media = sSPKDMGifSaveMedia;
    NSURL *url = media && !SPKDirectMenuContainsSparkleRow(elements) ? SPKDMGifSaveURL(media) : nil;
    if (!url || !elements.firstObject)
        return @[];

    BOOL sticker = [media respondsToSelector:@selector(isSticker)] && ((BOOL (*)(id, SEL))objc_msgSend)(media, @selector(isSticker));
    NSString *username = SPKDirectStringValue(SPKDirectValueForSelectorNamed(media, @"creatorUsername"));
    id row = SPKDirectPrismMenuElement(elements.firstObject, sticker ? @"Save sticker" : @"Save GIF",
                                       [SPKAssetUtils instagramIconNamed:@"download" pointSize:24.0], ^{
        SPKGallerySaveMetadata *metadata = [SPKGallerySaveMetadata new];
        metadata.source = (int16_t)SPKGallerySourceDMs;
        metadata.sourceUsername = username;
        metadata.sourceMediaURLString = url.absoluteString;
        [SPKDownloadHelpers downloadURL:url
                              extension:url.pathExtension.length > 0 ? url.pathExtension.lowercaseString : @"gif"
                            destination:SPKDownloadDestinationPhotos
                               metadata:metadata
                         notificationID:kSPKNotificationDownloadLibrary
                              presenter:nil
                          sourceSurface:SPKDownloadSourceSurfaceDirect];
    });
    return row ? @[ row ] : @[];
}
