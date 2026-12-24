#import "DMGifTitle.h"

#import <UIKit/UIKit.h>
#import <objc/message.h>

#import "../../AssetUtils.h"
#import "../../Shared/Giphy/SPKGiphyMetadata.h"
#import "../../Shared/Messages/SPKDirectMenuElement.h"
#import "../../Shared/Messages/SPKDirectReflection.h"
#import "../../Shared/UI/SPKNotificationCenter.h"
#import "../../Utils.h"

/// The message only has the GIF's number, so this option also allows asking giphy.com.
static NSString *const kSPKDMGifTitlePref = @"msgs_gif_title";

static NSString *SPKDMGifTitlePlaceholder(void) {
    return @"Looking up GIF title...";
}
/// Keeps room for the second line, filled when the channel is known.
static NSString *SPKDMGifTitleSubtitlePlaceholder(void) {
    return @"Tap to copy";
}

static id sSPKDMGifTitleMenuViewModel = nil;
/// The menus opened by this long press.
static NSHashTable *sSPKDMGifTitleMenuViews = nil;
static BOOL sSPKDMGifTitlePatchPending = NO;

BOOL SPKDMGifTitleEnabled(void) {
    return [SPKUtils getBoolPref:kSPKDMGifTitlePref];
}

void SPKDMGifTitleNoteMenuViewModel(id viewModel) {
    BOOL enabled = SPKDMGifTitleEnabled();
    sSPKDMGifTitleMenuViewModel = enabled ? viewModel : nil;

    // A new long press: forgets the previous menu.
    sSPKDMGifTitlePatchPending = NO;
    if (!sSPKDMGifTitleMenuViews)
        sSPKDMGifTitleMenuViews = [NSHashTable weakObjectsHashTable];
    [sSPKDMGifTitleMenuViews removeAllObjects];

    // Kept until the menu is built, then forgotten, so another menu never gets it.
    dispatch_async(dispatch_get_main_queue(), ^{
        sSPKDMGifTitleMenuViewModel = nil;
    });
}

#pragma mark - Model access

static NSString *SPKDMGifTitleTrimmedString(id object, NSString *selectorName) {
    NSString *value = SPKDirectStringValue(SPKDirectValueForSelectorNamed(object, selectorName));
    return [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

/// The message can come in two forms: one has the name, the other only the number and the
/// channel.
static void SPKDMGifTitleReadModel(id viewModel,
                                   NSString **outTitle,
                                   NSString **outAuthor,
                                   NSString **outIdentifier) {
    id giphyModel = SPKDirectValueForSelectorNamed(viewModel, @"giphyModel");
    if (!giphyModel) {
        for (NSString *name in @[ @"content", @"animatedMedia", @"media", @"message", @"messageContent" ]) {
            id container = SPKDirectValueForSelectorNamed(viewModel, name);
            giphyModel = SPKDirectValueForSelectorNamed(container, @"giphyModel");
            if (giphyModel)
                break;
        }
    }

    NSString *title = SPKDMGifTitleTrimmedString(giphyModel, @"title");
    NSString *author = SPKDMGifTitleTrimmedString(giphyModel, @"verifiedUsername");
    NSString *identifier = SPKDMGifTitleTrimmedString(giphyModel, @"identifier");

    id mediaModel = SPKDirectValueForSelectorNamed(viewModel, @"mediaModel");
    if (mediaModel) {
        if (identifier.length == 0)
            identifier = SPKDMGifTitleTrimmedString(mediaModel, @"pk");
        if (author.length == 0)
            author = SPKDMGifTitleTrimmedString(mediaModel, @"creatorUsername");
    }

    *outTitle = title;
    *outAuthor = author;
    *outIdentifier = identifier;
}

#pragma mark - Rows

static UIImage *SPKDMGifTitleIcon(void) {
    return [SPKAssetUtils instagramIconNamed:@"info" pointSize:24.0];
}

static void SPKDMGifTitleCopy(NSString *title) {
    UIPasteboard.generalPasteboard.string = title;
    SPKNotify(kSPKNotificationCopyGIFTitle, @"GIF title copied", nil, @"copy_filled", SPKNotificationToneSuccess);
}

/// A row with the name. A tap copies it.
static id SPKDMGifTitleRow(id templateElement, SPKGiphyMetadata *metadata) {
    NSString *subtitle = metadata.author.length > 0
                             ? [NSString stringWithFormat:@"by %@", metadata.author]
                             : nil;
    NSString *title = metadata.title;
    return SPKDirectPrismMenuElementWithSubtitle(templateElement, title, subtitle, SPKDMGifTitleIcon(), ^{
        SPKDMGifTitleCopy(title);
    });
}

#pragma mark - Filling in the placeholder row

/// Writes the name in the menu already on screen.
static void SPKDMGifTitlePatchLabels(UIView *view, NSString *from, NSString *to) {
    if (![view isKindOfClass:UIView.class])
        return;
    if ([view isKindOfClass:UILabel.class]) {
        UILabel *label = (UILabel *)view;
        if ([label.text isEqualToString:from]) {
            // Keeps the font and the color.
            NSAttributedString *attributed = label.attributedText;
            if (attributed.length > 0) {
                NSDictionary *attributes = [attributed attributesAtIndex:0 effectiveRange:NULL];
                label.attributedText = [[NSAttributedString alloc] initWithString:to attributes:attributes];
            } else {
                label.text = to;
            }
            [label invalidateIntrinsicContentSize];
            [label.superview setNeedsLayout];
        }
        return;
    }
    for (UIView *subview in view.subviews) {
        SPKDMGifTitlePatchLabels(subview, from, to);
    }
}

static void SPKDMGifTitleFillPlaceholder(NSString *title, NSString *subtitle) {
    for (UIView *view in sSPKDMGifTitleMenuViews) {
        SPKDMGifTitlePatchLabels(view, SPKDMGifTitlePlaceholder(), title);
        if (subtitle.length > 0)
            SPKDMGifTitlePatchLabels(view, SPKDMGifTitleSubtitlePlaceholder(), subtitle);
    }
}

void SPKDMGifTitleRegisterMenuView(id menuView) {
    if (!sSPKDMGifTitlePatchPending || ![menuView isKindOfClass:UIView.class])
        return;
    [sSPKDMGifTitleMenuViews addObject:menuView];
}

/// The row shown while the name is being looked for. A tap copies what is known by then.
static id SPKDMGifTitleLookupRow(id templateElement, NSString *identifier) {
    return SPKDirectPrismMenuElementWithSubtitle(templateElement, SPKDMGifTitlePlaceholder(), SPKDMGifTitleSubtitlePlaceholder(), SPKDMGifTitleIcon(), ^{
        [SPKGiphyMetadataResolver resolveMetadataForGifMediaId:identifier
                                                    completion:^(SPKGiphyMetadata *metadata) {
                                                        if (!metadata) {
                                                            SPKNotify(kSPKNotificationCopyGIFTitle, @"GIF title unavailable", nil, @"info", SPKNotificationToneError);
                                                            return;
                                                        }
                                                        SPKDMGifTitleCopy(metadata.title);
                                                    }];
    });
}

NSArray *SPKDMGifTitleElementsForMenu(NSArray *elements) {
    id viewModel = sSPKDMGifTitleMenuViewModel;
    id templateElement = elements.firstObject;

    if (!viewModel || !templateElement || !SPKDMGifTitleEnabled())
        return @[];

    // Already added.
    if (SPKDirectMenuContainsSparkleRow(elements))
        return @[];

    NSString *title = nil;
    NSString *author = nil;
    NSString *identifier = nil;
    SPKDMGifTitleReadModel(viewModel, &title, &author, &identifier);

    SPKGiphyMetadata *local = [SPKGiphyMetadata metadataWithTitle:title author:author];
    if (local) {
        id row = SPKDMGifTitleRow(templateElement, local);
        return row ? @[ row ] : @[];
    }

    if (identifier.length == 0)
        return @[];

    // Already known from an earlier press.
    SPKGiphyMetadata *cached = [SPKGiphyMetadataResolver cachedMetadataForGifMediaId:identifier];
    if (cached) {
        id row = SPKDMGifTitleRow(templateElement, cached);
        return row ? @[ row ] : @[];
    }

    id row = SPKDMGifTitleLookupRow(templateElement, identifier);
    if (!row)
        return @[];

    // Writes the name in the menu when it arrives.
    sSPKDMGifTitlePatchPending = YES;
    [SPKGiphyMetadataResolver resolveMetadataForGifMediaId:identifier completion:^(SPKGiphyMetadata *metadata) {
        NSString *filledTitle = metadata.title ?: @"Title unavailable";
        NSString *filledSubtitle = metadata.author.length > 0
                                       ? [NSString stringWithFormat:@"by %@", metadata.author]
                                       : nil;
        SPKDMGifTitleFillPlaceholder(filledTitle, filledSubtitle);
    }];

    return @[ row ];
}
