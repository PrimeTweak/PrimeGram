#import "SPKGalleryImportViewController.h"
#import <stdatomic.h>

#import "../../AssetUtils.h"
#import "../../Utils.h"
#import "../MediaPreview/SPKFullScreenMediaPlayer.h"
#import "../UI/SPKMediaChrome.h"
#import "../UI/SPKGlassButton.h"
#import "../UI/SPKNotificationPillView.h"
#import "SPKGalleryCoreDataStack.h"
#import "SPKGalleryFile.h"
#import "SPKGalleryImportMetadataFormViewController.h"
#import "SPKGallerySaveMetadata.h"
#import "SPKRegramImporter.h"
#import <CoreServices/CoreServices.h>

typedef NS_ENUM(NSInteger, SPKGalleryImportMainSection) {
    SPKGalleryImportMainSectionShared = 0,
    SPKGalleryImportMainSectionQueue,
};

static CGFloat const SPKImportThumbnailSize = 52.0;
static CGFloat const SPKImportRowHeight = 72.0;  // same height as the list of the Gallery
static CGFloat const SPKImportPillHeight = 48.0;  // the two large buttons
// The import button, with space around it.
static CGFloat const SPKImportFooterVPad = 16.0;
static CGFloat const SPKImportFooterHMargin = 16.0;
// The round button that goes down to the import button.
static CGFloat const SPKImportJumpButtonSize = 52.0;
static CGFloat const SPKImportJumpButtonMargin = 16.0;

// The orange of "Needs details".
static UIColor *SPKImportAmberColor(void) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return tc.userInterfaceStyle == UIUserInterfaceStyleDark
                    ? [UIColor colorWithRed:0.88 green:0.64 blue:0.23 alpha:1.0]
                    : [UIColor colorWithRed:0.72 green:0.47 blue:0.11 alpha:1.0];
    }];
}

#pragma mark - Queued file model

@interface SPKGalleryImportQueuedFile : NSObject
@property (nonatomic, copy) NSString *fileLabel;
@property (nonatomic, strong, nullable) NSURL *tempFileURL;
@property (nonatomic, strong) SPKGallerySaveMetadata *metadata;
@property (nonatomic) SPKGalleryMediaType mediaType;
@property (nonatomic) long long fileSize;
@property (nonatomic, strong, nullable) UIImage *thumbnail;
@property (nonatomic) BOOL thumbnailRequested;
/// How many times a preview was tried.
@property (nonatomic) NSInteger thumbnailAttempts;
/// YES once its own details were changed.
@property (nonatomic) BOOL userEdited;
/// From Regram.
@property (nonatomic) BOOL isFavorite;
@end

@implementation SPKGalleryImportQueuedFile
@end

#pragma mark - Shared defaults cell

// The row of the shared details. They apply right away to new files and to those not changed by
// hand.
@interface SPKGalleryImportSharedCell : UITableViewCell
@property (nonatomic, strong) UIView *badge;
@property (nonatomic, strong) UIImageView *badgeIcon;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UIView *highlightOverlay;
@end

@implementation SPKGalleryImportSharedCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    if ((self = [super initWithStyle:style reuseIdentifier:reuseIdentifier])) {
        self.backgroundColor = [SPKUtils SPKColor_InstagramBackground];
        self.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        self.separatorInset = UIEdgeInsetsMake(0.0, 16.0 + SPKImportThumbnailSize + 12.0, 0.0, 0.0);

        // The row darkens while pressed, arrow included.
        _highlightOverlay = [[UIView alloc] init];
        _highlightOverlay.translatesAutoresizingMaskIntoConstraints = NO;
        _highlightOverlay.backgroundColor = [SPKUtils SPKColor_ListRowPressedOverlay];
        _highlightOverlay.hidden = YES;
        _highlightOverlay.userInteractionEnabled = NO;
        [self insertSubview:_highlightOverlay atIndex:0];

        // An icon the size of the previews.
        _badge = [[UIView alloc] init];
        _badge.translatesAutoresizingMaskIntoConstraints = NO;
        _badge.backgroundColor = [SPKUtils SPKColor_InstagramSecondaryBackground];
        _badge.layer.cornerRadius = 6.0;
        [self.contentView addSubview:_badge];

        _badgeIcon = [[UIImageView alloc] initWithImage:[SPKAssetUtils instagramIconNamed:@"info"
                                                                                pointSize:24.0
                                                                            renderingMode:UIImageRenderingModeAlwaysTemplate]];
        _badgeIcon.translatesAutoresizingMaskIntoConstraints = NO;
        _badgeIcon.tintColor = [SPKUtils SPKColor_InstagramSecondaryText];
        _badgeIcon.contentMode = UIViewContentModeCenter;
        [_badge addSubview:_badgeIcon];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _titleLabel.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightSemibold];
        _titleLabel.textColor = [SPKUtils SPKColor_InstagramPrimaryText];
        _titleLabel.text = @"Shared details";
        [self.contentView addSubview:_titleLabel];

        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _subtitleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightRegular];
        _subtitleLabel.textColor = [SPKUtils SPKColor_InstagramSecondaryText];
        _subtitleLabel.numberOfLines = 1;
        _subtitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:_subtitleLabel];

        [NSLayoutConstraint activateConstraints:@[
            [_highlightOverlay.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [_highlightOverlay.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [_highlightOverlay.topAnchor constraintEqualToAnchor:self.topAnchor],
            [_highlightOverlay.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],

            [_badge.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:16.0],
            [_badge.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
            [_badge.widthAnchor constraintEqualToConstant:SPKImportThumbnailSize],
            [_badge.heightAnchor constraintEqualToConstant:SPKImportThumbnailSize],

            [_badgeIcon.centerXAnchor constraintEqualToAnchor:_badge.centerXAnchor],
            [_badgeIcon.centerYAnchor constraintEqualToAnchor:_badge.centerYAnchor],

            [_titleLabel.leadingAnchor constraintEqualToAnchor:_badge.trailingAnchor constant:12.0],
            [_titleLabel.trailingAnchor constraintEqualToAnchor:self.contentView.layoutMarginsGuide.trailingAnchor],
            [_titleLabel.bottomAnchor constraintEqualToAnchor:_badge.centerYAnchor constant:-1.0],

            [_subtitleLabel.leadingAnchor constraintEqualToAnchor:_titleLabel.leadingAnchor],
            [_subtitleLabel.trailingAnchor constraintEqualToAnchor:_titleLabel.trailingAnchor],
            [_subtitleLabel.topAnchor constraintEqualToAnchor:_badge.centerYAnchor constant:2.0],
        ]];
    }
    return self;
}

- (void)setSubtitle:(NSString *)subtitle {
    self.subtitleLabel.text = subtitle;
}

- (void)setHighlighted:(BOOL)highlighted animated:(BOOL)animated {
    [super setHighlighted:highlighted animated:animated];
    self.highlightOverlay.hidden = !highlighted;
}

@end

#pragma mark - Queue cell

@interface SPKGalleryImportQueueCell : UITableViewCell
@property (nonatomic, strong) UIImageView *thumbnailView;
@property (nonatomic, strong) UIImageView *placeholderGlyph;
@property (nonatomic, strong) UIImageView *rowTypeIcon;
@property (nonatomic, strong) UIView *highlightOverlay;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *technicalLabel;
@property (nonatomic, strong) UIView *sourcePill;
@property (nonatomic, strong) UILabel *sourcePillLabel;
@property (nonatomic, strong) UIView *needsPill;
@property (nonatomic, strong) UILabel *needsPillLabel;
@property (nonatomic, copy, nullable) void (^onThumbnailTap)(void);
@end

@implementation SPKGalleryImportQueueCell

// Same row as the list of the Gallery.
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    if ((self = [super initWithStyle:style reuseIdentifier:reuseIdentifier])) {
        self.backgroundColor = [SPKUtils SPKColor_InstagramBackground];
        self.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        self.separatorInset = UIEdgeInsetsMake(0.0, 16.0 + SPKImportThumbnailSize + 12.0, 0.0, 0.0);

        // The row darkens while pressed, arrow included.
        _highlightOverlay = [[UIView alloc] init];
        _highlightOverlay.translatesAutoresizingMaskIntoConstraints = NO;
        _highlightOverlay.backgroundColor = [SPKUtils SPKColor_ListRowPressedOverlay];
        _highlightOverlay.hidden = YES;
        _highlightOverlay.userInteractionEnabled = NO;
        [self insertSubview:_highlightOverlay atIndex:0];

        _thumbnailView = [[UIImageView alloc] init];
        _thumbnailView.translatesAutoresizingMaskIntoConstraints = NO;
        _thumbnailView.contentMode = UIViewContentModeScaleAspectFill;
        _thumbnailView.clipsToBounds = YES;
        _thumbnailView.layer.cornerRadius = 6.0;
        _thumbnailView.backgroundColor = [SPKUtils SPKColor_InstagramSecondaryBackground];
        _thumbnailView.userInteractionEnabled = YES;
        [self.contentView addSubview:_thumbnailView];

        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(thumbnailTapped)];
        [_thumbnailView addGestureRecognizer:tap];

        // An icon for a sound, or while the preview loads.
        _placeholderGlyph = [[UIImageView alloc] init];
        _placeholderGlyph.translatesAutoresizingMaskIntoConstraints = NO;
        _placeholderGlyph.contentMode = UIViewContentModeCenter;
        _placeholderGlyph.tintColor = [SPKUtils SPKColor_InstagramSecondaryText];
        [_thumbnailView addSubview:_placeholderGlyph];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _titleLabel.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightSemibold];
        _titleLabel.textColor = [SPKUtils SPKColor_InstagramPrimaryText];
        _titleLabel.numberOfLines = 1;
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:_titleLabel];

        _rowTypeIcon = [[UIImageView alloc] init];
        _rowTypeIcon.translatesAutoresizingMaskIntoConstraints = NO;
        _rowTypeIcon.contentMode = UIViewContentModeScaleAspectFit;
        _rowTypeIcon.tintColor = [SPKUtils SPKColor_InstagramSecondaryText];
        [self.contentView addSubview:_rowTypeIcon];

        _technicalLabel = [[UILabel alloc] init];
        _technicalLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _technicalLabel.font = [UIFont systemFontOfSize:12.0];
        _technicalLabel.textColor = [SPKUtils SPKColor_InstagramSecondaryText];
        _technicalLabel.numberOfLines = 1;
        _technicalLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:_technicalLabel];

        // The label of the source.
        _sourcePill = [self makePillWithBackground:[SPKUtils SPKColor_InstagramTertiaryBackground]];
        _sourcePillLabel = (UILabel *)_sourcePill.subviews.firstObject;
        _sourcePillLabel.textColor = [SPKUtils SPKColor_InstagramSecondaryText];
        [self.contentView addSubview:_sourcePill];

        UIColor *amber = SPKImportAmberColor();
        _needsPill = [self makePillWithBackground:[amber colorWithAlphaComponent:0.16]];
        _needsPillLabel = (UILabel *)_needsPill.subviews.firstObject;
        _needsPillLabel.textColor = amber;
        _needsPillLabel.text = @"Needs details";
        [self.contentView addSubview:_needsPill];

        [NSLayoutConstraint activateConstraints:@[
            [_highlightOverlay.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [_highlightOverlay.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [_highlightOverlay.topAnchor constraintEqualToAnchor:self.topAnchor],
            [_highlightOverlay.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],

            [_thumbnailView.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:16.0],
            [_thumbnailView.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
            [_thumbnailView.widthAnchor constraintEqualToConstant:SPKImportThumbnailSize],
            [_thumbnailView.heightAnchor constraintEqualToConstant:SPKImportThumbnailSize],

            [_placeholderGlyph.centerXAnchor constraintEqualToAnchor:_thumbnailView.centerXAnchor],
            [_placeholderGlyph.centerYAnchor constraintEqualToAnchor:_thumbnailView.centerYAnchor],

            [_titleLabel.leadingAnchor constraintEqualToAnchor:_thumbnailView.trailingAnchor constant:12.0],
            [_titleLabel.topAnchor constraintEqualToAnchor:_thumbnailView.topAnchor constant:-1.0],
            [_titleLabel.trailingAnchor constraintEqualToAnchor:self.contentView.layoutMarginsGuide.trailingAnchor],

            [_rowTypeIcon.leadingAnchor constraintEqualToAnchor:_titleLabel.leadingAnchor],
            [_rowTypeIcon.centerYAnchor constraintEqualToAnchor:_technicalLabel.centerYAnchor],
            [_rowTypeIcon.widthAnchor constraintEqualToConstant:14.0],
            [_rowTypeIcon.heightAnchor constraintEqualToConstant:14.0],

            [_technicalLabel.leadingAnchor constraintEqualToAnchor:_rowTypeIcon.trailingAnchor constant:4.0],
            [_technicalLabel.topAnchor constraintEqualToAnchor:_titleLabel.bottomAnchor constant:3.0],
            [_technicalLabel.trailingAnchor constraintLessThanOrEqualToAnchor:self.contentView.layoutMarginsGuide.trailingAnchor],

            [_sourcePill.leadingAnchor constraintEqualToAnchor:_titleLabel.leadingAnchor],
            [_sourcePill.topAnchor constraintEqualToAnchor:_technicalLabel.bottomAnchor constant:4.0],

            [_needsPill.leadingAnchor constraintEqualToAnchor:_sourcePill.trailingAnchor constant:6.0],
            [_needsPill.centerYAnchor constraintEqualToAnchor:_sourcePill.centerYAnchor],
            [_needsPill.trailingAnchor constraintLessThanOrEqualToAnchor:self.contentView.layoutMarginsGuide.trailingAnchor],
        ]];
    }
    return self;
}

- (UIView *)makePillWithBackground:(UIColor *)bg {
    UIView *pill = [[UIView alloc] init];
    pill.translatesAutoresizingMaskIntoConstraints = NO;
    pill.backgroundColor = bg;
    pill.layer.cornerRadius = 5.0;
    pill.clipsToBounds = YES;
    UILabel *label = [[UILabel alloc] init];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    label.font = [UIFont systemFontOfSize:11.0 weight:UIFontWeightSemibold];
    label.numberOfLines = 1;
    [pill addSubview:label];
    [NSLayoutConstraint activateConstraints:@[
        [label.leadingAnchor constraintEqualToAnchor:pill.leadingAnchor constant:8.0],
        [label.trailingAnchor constraintEqualToAnchor:pill.trailingAnchor constant:-8.0],
        [label.topAnchor constraintEqualToAnchor:pill.topAnchor constant:3.0],
        [label.bottomAnchor constraintEqualToAnchor:pill.bottomAnchor constant:-3.0],
    ]];
    return pill;
}

- (void)thumbnailTapped {
    if (self.onThumbnailTap) {
        self.onThumbnailTap();
    }
}

- (void)setHighlighted:(BOOL)highlighted animated:(BOOL)animated {
    [super setHighlighted:highlighted animated:animated];
    self.highlightOverlay.hidden = !highlighted;
}

- (void)prepareForReuse {
    [super prepareForReuse];
    self.onThumbnailTap = nil;
    self.thumbnailView.image = nil;
    self.placeholderGlyph.image = nil;
}

- (void)configureWithItem:(SPKGalleryImportQueuedFile *)item
              technicalText:(NSString *)technicalText
                sourceLabel:(nullable NSString *)sourceLabel
               needsDetails:(BOOL)needsDetails {
    SPKGallerySaveMetadata *m = item.metadata;
    NSString *identity = m.customName.length ? m.customName
                                             : (m.sourceUsername.length ? m.sourceUsername : nil);
    if (!identity.length) {
        switch (item.mediaType) {
        case SPKGalleryMediaTypeVideo:
            identity = @"Video";
            break;
        case SPKGalleryMediaTypeAudio:
            identity = @"Audio";
            break;
        default:
            identity = @"Photo";
            break;
        }
    }
    self.titleLabel.text = identity;
    self.technicalLabel.text = technicalText;

    BOOL isVideo = (item.mediaType == SPKGalleryMediaTypeVideo);
    BOOL isAudio = (item.mediaType == SPKGalleryMediaTypeAudio);
    self.rowTypeIcon.image = [SPKAssetUtils instagramIconNamed:(isAudio ? @"audio_filled" : (isVideo ? @"video_filled" : @"photo_filled"))
                                                     pointSize:12.0];

    self.sourcePill.hidden = (sourceLabel.length == 0);
    self.sourcePillLabel.text = sourceLabel;
    self.needsPill.hidden = !needsDetails;

    if (isAudio) {
        // The same image as in the Gallery.
        self.thumbnailView.image = [SPKGalleryFile audioPlaceholderThumbnail];
        self.placeholderGlyph.hidden = YES;
    } else if (item.thumbnail) {
        self.thumbnailView.image = item.thumbnail;
        self.placeholderGlyph.hidden = YES;
    } else {
        // Still loading.
        self.thumbnailView.image = nil;
        self.placeholderGlyph.hidden = NO;
        self.placeholderGlyph.image = [SPKAssetUtils instagramIconNamed:(isVideo ? @"video" : @"photo")
                                                              pointSize:24.0
                                                          renderingMode:UIImageRenderingModeAlwaysTemplate];
    }
}

@end

#pragma mark - View controller

@interface SPKGalleryImportViewController () <UIDocumentPickerDelegate>
@property (nonatomic, copy, nullable) NSString *destinationFolderPath;
@property (nonatomic, strong) NSMutableArray<SPKGalleryImportQueuedFile *> *queuedFiles;
@property (nonatomic, strong) SPKGallerySaveMetadata *sharedDefaults;
@property (nonatomic, strong) UIBarButtonItem *overflowBarButtonItem;
@property (nonatomic, strong) UIView *emptyStateView;
/// "Import", at the end of the list.
@property (nonatomic, strong) SPKGlassButton *importButton;
@property (nonatomic, strong) UIView *footerContainer;
/// Shown while that button is off screen.
@property (nonatomic, strong) UIButton *jumpToBottomButton;
@property (nonatomic, strong) NSLayoutConstraint *jumpButtonBottomConstraint;
@property (nonatomic) BOOL jumpButtonVisible;
@property (nonatomic) BOOL isImporting;
@property (nonatomic) BOOL importCancelled;
// The message that shows the progress.
@property (nonatomic, strong, nullable) SPKNotificationPillView *importPill;
// The details being edited, read on return.
@property (nonatomic, strong, nullable) SPKGalleryImportMetadataFormViewController *activeForm;
@property (nonatomic, weak, nullable) SPKGalleryImportQueuedFile *activeFormItem;
@property (nonatomic) BOOL activeFormIsShared;
@end

@implementation SPKGalleryImportViewController

- (instancetype)initWithDestinationFolderPath:(NSString *)folderPath {
    // With groups, so their titles scroll away.
    if ((self = [super initWithStyle:UITableViewStyleGrouped])) {
        _destinationFolderPath = [folderPath copy];
        _queuedFiles = [NSMutableArray array];
        _sharedDefaults = [[SPKGallerySaveMetadata alloc] init];
        _sharedDefaults.source = (int16_t)SPKGallerySourceOther;
    }
    return self;
}

// Nothing is deleted here: the files wait until they are imported or removed.

#pragma mark - Persistent staging

// The folder of the waiting files, kept after the app closes.
+ (NSString *)stagingDirectoryPath {
    static NSString *path;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *appSupport = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject;
        path = [[appSupport stringByAppendingPathComponent:@"Sparkle"] stringByAppendingPathComponent:@"GalleryImportStaging"];
    });
    [[NSFileManager defaultManager] createDirectoryAtPath:path withIntermediateDirectories:YES attributes:nil error:nil];
    return path;
}

+ (NSString *)manifestPath {
    return [[self stagingDirectoryPath] stringByAppendingPathComponent:@"queue.plist"];
}

- (NSURL *)stagedFileURLWithExtension:(NSString *)ext {
    NSString *name = [NSString stringWithFormat:@"sparkle-gallery-import-%@.%@", [NSUUID UUID].UUIDString, ext.length ? ext : @"dat"];
    return [NSURL fileURLWithPath:[[[self class] stagingDirectoryPath] stringByAppendingPathComponent:name]];
}

// Saves the list after each change.
- (void)persistQueue {
    NSMutableArray<NSDictionary *> *items = [NSMutableArray array];
    for (SPKGalleryImportQueuedFile *item in self.queuedFiles) {
        if (!item.tempFileURL) {
            continue;
        }
        [items addObject:@{
            @"file": item.tempFileURL.lastPathComponent ?: @"",
            @"label": item.fileLabel ?: @"",
            @"mediaType": @(item.mediaType),
            @"fileSize": @(item.fileSize),
            @"isFavorite": @(item.isFavorite),
            @"userEdited": @(item.userEdited),
            @"metadata": [item.metadata spk_dictionaryRepresentation] ?: @{},
        }];
    }
    NSDictionary *manifest = @{
        @"version": @1,
        @"shared": [self.sharedDefaults spk_dictionaryRepresentation] ?: @{},
        @"items": items,
    };
    NSString *manifestPath = [[self class] manifestPath];
    if (items.count == 0) {
        [[NSFileManager defaultManager] removeItemAtPath:manifestPath error:nil];
        return;
    }
    [manifest writeToFile:manifestPath atomically:YES];
}

// Reads the saved list, without the missing files.
- (void)restoreQueue {
    NSDictionary *manifest = [NSDictionary dictionaryWithContentsOfFile:[[self class] manifestPath]];
    if (![manifest isKindOfClass:[NSDictionary class]]) {
        return;
    }
    if ([manifest[@"shared"] isKindOfClass:[NSDictionary class]]) {
        self.sharedDefaults = [SPKGallerySaveMetadata spk_metadataFromDictionary:manifest[@"shared"]];
    }
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *dir = [[self class] stagingDirectoryPath];
    for (NSDictionary *entry in manifest[@"items"]) {
        if (![entry isKindOfClass:[NSDictionary class]]) {
            continue;
        }
        NSString *file = entry[@"file"];
        NSString *fullPath = file.length ? [dir stringByAppendingPathComponent:file] : nil;
        if (!fullPath || ![fm fileExistsAtPath:fullPath]) {
            continue;  // the file is missing
        }
        SPKGalleryImportQueuedFile *item = [SPKGalleryImportQueuedFile new];
        item.tempFileURL = [NSURL fileURLWithPath:fullPath];
        item.fileLabel = [entry[@"label"] isKindOfClass:[NSString class]] ? entry[@"label"] : file;
        item.mediaType = (SPKGalleryMediaType)[entry[@"mediaType"] integerValue];
        item.fileSize = [entry[@"fileSize"] longLongValue];
        item.isFavorite = [entry[@"isFavorite"] boolValue];
        item.userEdited = [entry[@"userEdited"] boolValue];
        item.metadata = [SPKGallerySaveMetadata spk_metadataFromDictionary:entry[@"metadata"]];
        [self.queuedFiles addObject:item];
    }

    // Deletes the files that are no longer in the list.
    NSMutableSet<NSString *> *keep = [NSMutableSet setWithObject:[[[self class] manifestPath] lastPathComponent]];
    for (SPKGalleryImportQueuedFile *item in self.queuedFiles) {
        if (item.tempFileURL.lastPathComponent) {
            [keep addObject:item.tempFileURL.lastPathComponent];
        }
    }
    for (NSString *name in [fm contentsOfDirectoryAtPath:dir error:nil]) {
        if (![keep containsObject:name]) {
            [fm removeItemAtPath:[dir stringByAppendingPathComponent:name] error:nil];
        }
    }
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Import media";
    self.view.backgroundColor = [SPKUtils SPKColor_InstagramBackground];
    self.tableView.backgroundColor = [SPKUtils SPKColor_InstagramBackground];
    self.tableView.separatorColor = [SPKUtils SPKColor_InstagramSeparator];
    // Every row has the same height, so the end of the list is exact.
    self.tableView.estimatedRowHeight = 0.0;
    self.tableView.estimatedSectionHeaderHeight = 0.0;
    self.tableView.estimatedSectionFooterHeight = 0.0;
    // The lines are placed row by row.
    [self.tableView registerClass:[SPKGalleryImportQueueCell class] forCellReuseIdentifier:@"queueCell"];
    [self.tableView registerClass:[SPKGalleryImportSharedCell class] forCellReuseIdentifier:@"sharedCell"];

    self.overflowBarButtonItem = SPKMediaChromeTopBarMenuButtonItemWithTint(@"more", [self buildOverflowMenu],
                                                                            [SPKUtils SPKColor_InstagramPrimaryText],
                                                                            @"More");
    [self restoreQueue];
    [self installEmptyState];
    [self installFooterCTA];
    [self installJumpToBottomButton];
    [self updateImportButton];
}

// When the list is empty: an icon, a text and a button to choose files.
- (void)installEmptyState {
    UIView *container = [[UIView alloc] init];

    UIImageView *icon = [[UIImageView alloc] initWithImage:[SPKAssetUtils instagramIconNamed:@"media_empty"
                                                                                   pointSize:96.0]];
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    icon.tintColor = [SPKUtils SPKColor_InstagramTertiaryText];
    icon.contentMode = UIViewContentModeScaleAspectFit;
    [container addSubview:icon];

    UILabel *title = [[UILabel alloc] init];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    title.text = @"No files to import";
    title.font = [UIFont systemFontOfSize:17.0 weight:UIFontWeightSemibold];
    title.textColor = [SPKUtils SPKColor_InstagramPrimaryText];
    title.textAlignment = NSTextAlignmentCenter;
    [container addSubview:title];

    UILabel *subtitle = [[UILabel alloc] init];
    subtitle.translatesAutoresizingMaskIntoConstraints = NO;
    subtitle.text = @"Pick images, videos, or audio from the Files app to add them to your gallery.\n\nComing from Regram? Pick your exported folder or MediaVault.zip to bring your whole Media Vault across, with details filled in.";
    subtitle.font = [UIFont systemFontOfSize:14.0];
    subtitle.textColor = [SPKUtils SPKColor_InstagramSecondaryText];
    subtitle.numberOfLines = 0;
    subtitle.textAlignment = NSTextAlignmentCenter;
    [container addSubview:subtitle];

    SPKGlassButton *cta = [[SPKGlassButton alloc] initWithFrame:CGRectZero];
    cta.translatesAutoresizingMaskIntoConstraints = NO;
    [cta setText:@"Choose from Files"];
    [cta addTarget:self action:@selector(addFiles) forControlEvents:UIControlEventTouchUpInside];
    [container addSubview:cta];

    [NSLayoutConstraint activateConstraints:@[
        [icon.topAnchor constraintEqualToAnchor:container.topAnchor],
        [icon.centerXAnchor constraintEqualToAnchor:container.centerXAnchor],
        [icon.widthAnchor constraintEqualToConstant:96.0],
        [icon.heightAnchor constraintEqualToConstant:96.0],

        [title.topAnchor constraintEqualToAnchor:icon.bottomAnchor constant:20.0],
        [title.leadingAnchor constraintEqualToAnchor:container.leadingAnchor],
        [title.trailingAnchor constraintEqualToAnchor:container.trailingAnchor],

        [subtitle.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:8.0],
        [subtitle.leadingAnchor constraintEqualToAnchor:container.leadingAnchor],
        [subtitle.trailingAnchor constraintEqualToAnchor:container.trailingAnchor],

        [cta.topAnchor constraintEqualToAnchor:subtitle.bottomAnchor constant:26.0],
        [cta.heightAnchor constraintEqualToConstant:SPKImportPillHeight],
        [cta.leadingAnchor constraintEqualToAnchor:container.leadingAnchor],
        [cta.trailingAnchor constraintEqualToAnchor:container.trailingAnchor],
        [cta.bottomAnchor constraintEqualToAnchor:container.bottomAnchor],
    ]];

    UIView *host = [[UIView alloc] init];
    container.translatesAutoresizingMaskIntoConstraints = NO;
    [host addSubview:container];
    [NSLayoutConstraint activateConstraints:@[
        [container.centerXAnchor constraintEqualToAnchor:host.centerXAnchor],
        [container.centerYAnchor constraintEqualToAnchor:host.safeAreaLayoutGuide.centerYAnchor constant:-40.0],
        [container.leadingAnchor constraintGreaterThanOrEqualToAnchor:host.layoutMarginsGuide.leadingAnchor constant:8.0],
        [container.trailingAnchor constraintLessThanOrEqualToAnchor:host.layoutMarginsGuide.trailingAnchor constant:-8.0],
        [container.widthAnchor constraintLessThanOrEqualToConstant:340.0],
    ]];

    self.emptyStateView = host;
    self.tableView.backgroundView = host;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    // Back from the details.
    [self reconcileActiveFormOnReturn];
    [self.tableView reloadData];
    [self updateImportButton];
}

#pragma mark - Overflow menu

- (UIMenu *)buildOverflowMenu {
    __weak typeof(self) weakSelf = self;
    UIAction *add = [UIAction actionWithTitle:@"Add more files"
                                        image:[SPKAssetUtils menuIconNamed:@"plus"]
                                   identifier:nil
                                      handler:^(__unused UIAction *a) { [weakSelf addFiles]; }];
    UIAction *clear = [UIAction actionWithTitle:@"Clear queue"
                                          image:[SPKAssetUtils menuIconNamed:@"trash"]
                                     identifier:nil
                                        handler:^(__unused UIAction *a) { [weakSelf clearAllFiles]; }];
    clear.attributes = UIMenuElementAttributesDestructive;
    if (self.queuedFiles.count == 0 || self.isImporting) {
        clear.attributes = UIMenuElementAttributesDestructive | UIMenuElementAttributesDisabled;
    }
    return [UIMenu menuWithTitle:@"" children:@[ add, clear ]];
}

- (void)refreshOverflowMenu {
    UIButton *button = (UIButton *)self.overflowBarButtonItem.customView;
    if ([button isKindOfClass:[UIButton class]]) {
        button.menu = [self buildOverflowMenu];
    }
}

#pragma mark - Import action

// The import button is at the end of the list: in a bar, iOS would add its own background.
- (void)installFooterCTA {
    self.importButton = [[SPKGlassButton alloc] initWithFrame:CGRectZero];
    self.importButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.importButton addTarget:self action:@selector(importAll) forControlEvents:UIControlEventTouchUpInside];

    // It needs a height from the start.
    UIView *container = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 0, SPKImportPillHeight + SPKImportFooterVPad * 2.0)];
    [container addSubview:self.importButton];
    [NSLayoutConstraint activateConstraints:@[
        [self.importButton.leadingAnchor constraintEqualToAnchor:container.safeAreaLayoutGuide.leadingAnchor
                                                        constant:SPKImportFooterHMargin],
        [self.importButton.trailingAnchor constraintEqualToAnchor:container.safeAreaLayoutGuide.trailingAnchor
                                                         constant:-SPKImportFooterHMargin],
        [self.importButton.topAnchor constraintEqualToAnchor:container.topAnchor constant:SPKImportFooterVPad],
        [self.importButton.heightAnchor constraintEqualToConstant:SPKImportPillHeight],
    ]];
    self.footerContainer = container;
}

// Stays in place while the list scrolls.
- (void)installJumpToBottomButton {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;

    // The glass comes from the button itself, or it would be flat.
    Class configClass = NSClassFromString(@"UIButtonConfiguration");
    SEL glassSel = NSSelectorFromString(@"glassButtonConfiguration");
    UIButtonConfiguration *config = nil;
    if (configClass && [configClass respondsToSelector:glassSel]) {
        config = ((id (*)(id, SEL))[configClass methodForSelector:glassSel])(configClass, glassSel);
    } else {
        config = [UIButtonConfiguration filledButtonConfiguration];
        config.baseBackgroundColor = [SPKUtils SPKColor_InstagramSecondaryBackground];
    }
    config.image = [SPKAssetUtils instagramIconNamed:@"arrow_down"
                                           pointSize:24.0
                                       renderingMode:UIImageRenderingModeAlwaysTemplate];
    config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    config.baseForegroundColor = [SPKUtils SPKColor_InstagramPrimaryText];
    button.configuration = config;

    button.accessibilityLabel = @"Scroll to import button";
    button.alpha = 0.0;
    button.hidden = YES;
    [button addTarget:self action:@selector(jumpToBottom) forControlEvents:UIControlEventTouchUpInside];
    [self.tableView addSubview:button];

    self.jumpButtonBottomConstraint = [button.bottomAnchor constraintEqualToAnchor:self.tableView.frameLayoutGuide.bottomAnchor
                                                                         constant:-SPKImportJumpButtonMargin];
    [NSLayoutConstraint activateConstraints:@[
        [button.trailingAnchor constraintEqualToAnchor:self.tableView.frameLayoutGuide.trailingAnchor
                                              constant:-SPKImportJumpButtonMargin],
        self.jumpButtonBottomConstraint,
        [button.widthAnchor constraintEqualToConstant:SPKImportJumpButtonSize],
        [button.heightAnchor constraintEqualToConstant:SPKImportJumpButtonSize],
    ]];

    self.jumpToBottomButton = button;
}

- (void)jumpToBottom {
    CGFloat maxOffset = self.tableView.contentSize.height - CGRectGetHeight(self.tableView.bounds)
                        + self.tableView.adjustedContentInset.bottom;
    CGFloat top = -self.tableView.adjustedContentInset.top;
    [self.tableView setContentOffset:CGPointMake(0.0, MAX(maxOffset, top)) animated:YES];
}

// Hidden once the import button shows.
- (void)updateJumpButtonVisibility {
    UIView *footer = self.tableView.tableFooterView;
    BOOL shouldShow = NO;
    if (footer && !self.isImporting) {
        CGRect visible = CGRectMake(self.tableView.contentOffset.x,
                                    self.tableView.contentOffset.y,
                                    CGRectGetWidth(self.tableView.bounds),
                                    CGRectGetHeight(self.tableView.bounds) - self.tableView.adjustedContentInset.bottom);
        shouldShow = !CGRectIntersectsRect(visible, footer.frame);
    }
    if (shouldShow == self.jumpButtonVisible) {
        return;
    }
    self.jumpButtonVisible = shouldShow;
    if (shouldShow) {
        self.jumpToBottomButton.hidden = NO;
    }
    [UIView animateWithDuration:0.2
        animations:^{
            self.jumpToBottomButton.alpha = shouldShow ? 1.0 : 0.0;
        }
        completion:^(BOOL finished) {
            if (finished && !self.jumpButtonVisible) {
                self.jumpToBottomButton.hidden = YES;
            }
        }];
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    [self updateJumpButtonVisibility];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.jumpButtonBottomConstraint.constant = -(SPKImportJumpButtonMargin + self.tableView.safeAreaInsets.bottom);
    // Always above the rows.
    [self.tableView bringSubviewToFront:self.jumpToBottomButton];
    UIView *footer = self.tableView.tableFooterView;
    if (footer) {
        CGFloat width = self.tableView.bounds.size.width;
        if (fabs(CGRectGetWidth(footer.frame) - width) > 0.5) {
            CGRect frame = footer.frame;
            frame.size.width = width;
            footer.frame = frame;
            self.tableView.tableFooterView = footer; // set again, for its new height
        }
    }
    [self updateJumpButtonVisibility];
}

#pragma mark - Table structure

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.queuedFiles.count == 0 ? 0 : 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == SPKGalleryImportMainSectionShared) {
        return 1;
    }
    return (NSInteger)self.queuedFiles.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    // The row says it already.
    if (section == SPKGalleryImportMainSectionShared) {
        return nil;
    }
    NSUInteger n = self.queuedFiles.count;
    return n ? [NSString stringWithFormat:@"Queue · %lu file%@", (unsigned long)n, n == 1 ? @"" : @"s"] : nil;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == SPKGalleryImportMainSectionShared) {
        return @"Set once. Flows into every file you haven't edited on its own.";
    }
    if (section == SPKGalleryImportMainSectionQueue && self.queuedFiles.count > 0) {
        return @"Tap a thumbnail to preview. Tap a row to add its own attribution.";
    }
    return nil;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return SPKImportRowHeight;
}

#pragma mark - Shared summary

- (NSString *)sharedSummary {
    SPKGallerySaveMetadata *m = self.sharedDefaults;
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    if ((SPKGallerySource)m.source != SPKGallerySourceOther) {
        [parts addObject:[SPKGalleryFile labelForSource:(SPKGallerySource)m.source]];
    }
    if (m.sourceUsername.length > 0) {
        [parts addObject:[NSString stringWithFormat:@"@%@", m.sourceUsername]];
    }
    return parts.count ? [parts componentsJoinedByString:@" · "] : @"Not set";
}

#pragma mark - Queue row facts

- (NSString *)technicalTextForItem:(SPKGalleryImportQueuedFile *)item {
    SPKGallerySaveMetadata *m = item.metadata;
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    if (m.durationSeconds > 0.05) {
        NSInteger total = (NSInteger)llround(m.durationSeconds);
        [parts addObject:[NSString stringWithFormat:@"%ld:%02ld", (long)(total / 60), (long)(total % 60)]];
    }
    if (item.fileSize > 0) {
        [parts addObject:[NSByteCountFormatter stringFromByteCount:item.fileSize countStyle:NSByteCountFormatterCountStyleFile]];
    }
    if (item.mediaType != SPKGalleryMediaTypeAudio && m.pixelWidth > 0 && m.pixelHeight > 0) {
        [parts addObject:[NSString stringWithFormat:@"%d×%d", m.pixelWidth, m.pixelHeight]];
    }
    return [parts componentsJoinedByString:@" · "];
}

// Shown only when the source is known.
- (nullable NSString *)sourceLabelForItem:(SPKGalleryImportQueuedFile *)item {
    if ((SPKGallerySource)item.metadata.source == SPKGallerySourceOther) {
        return nil;
    }
    return [SPKGalleryFile shortLabelForSource:(SPKGallerySource)item.metadata.source];
}

// Only for a post without a link, never for an ordinary photo.
- (BOOL)needsDetailsForItem:(SPKGalleryImportQueuedFile *)item {
    SPKGallerySaveMetadata *m = item.metadata;
    SPKGallerySource src = (SPKGallerySource)m.source;
    BOOL postBearing = (src == SPKGallerySourceFeed || src == SPKGallerySourceReels || src == SPKGallerySourceStories);
    if (!postBearing) {
        return NO;
    }
    if (src == SPKGallerySourceStories) {
        return !(m.sourceUsername.length > 0 && m.sourceMediaPK.length > 0);
    }
    BOOL canLink = m.sourceMediaURLString.length > 0 || m.sourceMediaCode.length > 0 || m.sourceMediaPK.length > 0;
    return !canLink;
}

#pragma mark - Cells

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == SPKGalleryImportMainSectionShared) {
        SPKGalleryImportSharedCell *cell = [tableView dequeueReusableCellWithIdentifier:@"sharedCell" forIndexPath:indexPath];
        [cell setSubtitle:[self sharedSummary]];
        return cell;
    }

    SPKGalleryImportQueueCell *cell = [tableView dequeueReusableCellWithIdentifier:@"queueCell" forIndexPath:indexPath];
    SPKGalleryImportQueuedFile *item = self.queuedFiles[(NSUInteger)indexPath.row];
    [cell configureWithItem:item
              technicalText:[self technicalTextForItem:item]
                sourceLabel:[self sourceLabelForItem:item]
               needsDetails:[self needsDetailsForItem:item]];
    __weak typeof(self) weakSelf = self;
    __weak SPKGalleryImportQueuedFile *weakItem = item;
    cell.onThumbnailTap = ^{ [weakSelf previewItem:weakItem]; };
    [self ensureThumbnailForItem:item];
    return cell;
}

#pragma mark - Preview

- (void)previewItem:(SPKGalleryImportQueuedFile *)item {
    if (!item.tempFileURL) {
        return;
    }
    // A simple preview. With its type, or a sound would open as a video.
    SPKMediaItemType type = (item.mediaType == SPKGalleryMediaTypeAudio)   ? SPKMediaItemTypeAudio
                            : (item.mediaType == SPKGalleryMediaTypeVideo) ? SPKMediaItemTypeVideo
                                                                           : SPKMediaItemTypeImage;
    [SPKFullScreenMediaPlayer showLocalFilePreview:item.tempFileURL mediaType:type];
}

#pragma mark - Editing

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section != SPKGalleryImportMainSectionQueue || self.queuedFiles.count == 0 || self.isImporting) {
        return NO;
    }
    return YES;
}

- (void)removeQueuedFileAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section != SPKGalleryImportMainSectionQueue || indexPath.row >= (NSInteger)self.queuedFiles.count)
        return;

    SPKGalleryImportQueuedFile *item = self.queuedFiles[(NSUInteger)indexPath.row];
    if (item.tempFileURL) {
        [[NSFileManager defaultManager] removeItemAtURL:item.tempFileURL error:nil];
    }
    [self.queuedFiles removeObjectAtIndex:(NSUInteger)indexPath.row];
    [self persistQueue];
    // Updates the number of files too.
    [self.tableView reloadData];
    [self updateImportButton];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (![self tableView:tableView canEditRowAtIndexPath:indexPath])
        return nil;

    __weak typeof(self) weakSelf = self;
    UIContextualAction *deleteAction = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive
                                                                               title:nil
                                                                             handler:^(__unused UIContextualAction *action, __unused UIView *sourceView, void (^completionHandler)(BOOL)) {
                                                                                 [weakSelf removeQueuedFileAtIndexPath:indexPath];
                                                                                 completionHandler(YES);
                                                                             }];
    deleteAction.image = [SPKAssetUtils instagramIconNamed:@"trash" pointSize:22.0 renderingMode:UIImageRenderingModeAlwaysTemplate];
    deleteAction.backgroundColor = [SPKUtils SPKColor_InstagramDestructive];
    deleteAction.accessibilityLabel = @"Remove";
    return [UISwipeActionsConfiguration configurationWithActions:@[ deleteAction ]];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (self.isImporting) {
        return;
    }

    if (indexPath.section == SPKGalleryImportMainSectionShared) {
        [self pushSharedEditor];
        return;
    }

    SPKGalleryImportQueuedFile *item = self.queuedFiles[(NSUInteger)indexPath.row];
    [self pushEditorForItem:item];
}

- (void)pushSharedEditor {
    SPKGalleryImportMetadataFormViewController *form = [[SPKGalleryImportMetadataFormViewController alloc] init];
    form.metadata = self.sharedDefaults;
    form.title = @"Shared details";
    self.activeForm = form;
    self.activeFormItem = nil;
    self.activeFormIsShared = YES;
    [self.navigationController pushViewController:form animated:YES];
}

- (void)pushEditorForItem:(SPKGalleryImportQueuedFile *)item {
    SPKGalleryImportMetadataFormViewController *form = [[SPKGalleryImportMetadataFormViewController alloc] init];
    form.metadata = item.metadata;
    form.title = item.metadata.customName.length ? item.metadata.customName
                                                 : (item.metadata.sourceUsername.length ? item.metadata.sourceUsername : @"File details");
    // A sound has no image to show.
    form.previewThumbnail = (item.mediaType == SPKGalleryMediaTypeAudio) ? nil : item.thumbnail;
    form.previewFileURL = item.tempFileURL;
    form.previewMediaType = item.mediaType;
    form.previewFilename = item.fileLabel;
    NSString *typeName = item.mediaType == SPKGalleryMediaTypeVideo ? @"Video"
                                                                    : (item.mediaType == SPKGalleryMediaTypeAudio ? @"Audio" : @"Photo");
    NSString *sizeText = item.fileSize > 0 ? [NSByteCountFormatter stringFromByteCount:item.fileSize countStyle:NSByteCountFormatterCountStyleFile] : nil;
    form.previewSubtitle = sizeText ? [NSString stringWithFormat:@"%@ · %@", typeName, sizeText] : typeName;
    self.activeForm = form;
    self.activeFormItem = item;
    self.activeFormIsShared = NO;
    [self.navigationController pushViewController:form animated:YES];
}

// Back from the details: the file keeps its own, or the shared ones apply to the others.
- (void)reconcileActiveFormOnReturn {
    SPKGalleryImportMetadataFormViewController *form = self.activeForm;
    if (!form) {
        return;
    }
    if (self.navigationController.viewControllers.count > 0 &&
        [self.navigationController.viewControllers containsObject:form]) {
        return; // still open
    }

    BOOL modified = form.didModifyMetadata;
    if (self.activeFormIsShared) {
        if (modified) {
            [self applySharedToUneditedFiles];
        }
    } else if (modified && self.activeFormItem) {
        self.activeFormItem.userEdited = YES;
    }
    if (modified) {
        [self persistQueue];  // saves the changes
    }
    self.activeForm = nil;
    self.activeFormItem = nil;
    self.activeFormIsShared = NO;
}

- (void)applySharedToUneditedFiles {
    for (SPKGalleryImportQueuedFile *item in self.queuedFiles) {
        if (item.userEdited) {
            continue;
        }
        item.metadata = [self.sharedDefaults copy];
        // What the name of the file says comes first.
        SPKGalleryApplyImportHeuristicsFromFilename(item.fileLabel, item.metadata);
    }
}

#pragma mark - Thumbnails

// A preview is tried twice at most.
static const NSInteger kSPKImportThumbnailMaxAttempts = 2;

- (void)ensureThumbnailForItem:(SPKGalleryImportQueuedFile *)item {
    if (item.thumbnail || item.thumbnailRequested || !item.tempFileURL ||
        item.thumbnailAttempts >= kSPKImportThumbnailMaxAttempts ||
        item.mediaType == SPKGalleryMediaTypeAudio) {
        return; // a sound has its own image
    }
    item.thumbnailRequested = YES;
    item.thumbnailAttempts++;
    CGFloat scale = MAX(UIScreen.mainScreen.scale, 1.0);
    CGSize size = CGSizeMake(SPKImportThumbnailSize * scale, SPKImportThumbnailSize * scale);
    __weak typeof(self) weakSelf = self;
    [SPKGalleryFile generateThumbnailForURL:item.tempFileURL
                                  mediaType:item.mediaType
                                       size:size
                                 completion:^(UIImage *_Nullable image) {
                                     if (!image) {
                                         // Can be tried once more.
                                         item.thumbnailRequested = NO;
                                         SPKLog(@"Gallery", @"Could not draw the thumbnail of %@", item.fileLabel);
                                         return;
                                     }
                                     item.thumbnail = image;
                                     [weakSelf refreshRowForItem:item];
                                 }];
}

// The row is updated directly, since the list could miss it.
- (void)refreshRowForItem:(SPKGalleryImportQueuedFile *)item {
    NSUInteger row = [self.queuedFiles indexOfObjectIdenticalTo:item];
    if (row == NSNotFound) {
        return;
    }
    NSIndexPath *ip = [NSIndexPath indexPathForRow:(NSInteger)row inSection:SPKGalleryImportMainSectionQueue];
    SPKGalleryImportQueueCell *cell = (SPKGalleryImportQueueCell *)[self.tableView cellForRowAtIndexPath:ip];
    if (![cell isKindOfClass:[SPKGalleryImportQueueCell class]]) {
        return;
    }

    [cell configureWithItem:item
              technicalText:[self technicalTextForItem:item]
                sourceLabel:[self sourceLabelForItem:item]
               needsDetails:[self needsDetailsForItem:item]];
}

#pragma mark - Document picker

- (void)addFiles {
    if (self.isImporting) {
        return;
    }
    NSArray<NSString *> *utiStrings = @[
        (__bridge NSString *)kUTTypeImage,
        (__bridge NSString *)kUTTypeMovie,
        (__bridge NSString *)kUTTypeVideo,
        (__bridge NSString *)kUTTypeMPEG4,
        (__bridge NSString *)kUTTypeQuickTimeMovie,
        (__bridge NSString *)kUTTypeGIF,
        (__bridge NSString *)kUTTypeAudio,
        (__bridge NSString *)kUTTypeMP3,
        (__bridge NSString *)kUTTypeMPEG4Audio,
        (__bridge NSString *)kUTTypeAudioInterchangeFileFormat,
        (__bridge NSString *)kUTTypeWaveformAudio,
        @"org.webmproject.webp",
        @"org.xiph.ogg",
        @"public.ogg",
        // A Regram backup, as a folder or a zip.
        @"public.zip-archive",
        @"public.folder",
    ];
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initWithDocumentTypes:utiStrings inMode:UIDocumentPickerModeImport];
    picker.delegate = self;
    picker.allowsMultipleSelection = YES;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)clearAllFiles {
    if (self.isImporting || self.queuedFiles.count == 0) {
        return;
    }
    NSUInteger count = self.queuedFiles.count;
    NSString *title = [NSString stringWithFormat:@"Remove all %lu file%@", (unsigned long)count, count == 1 ? @"" : @"s"];
    __weak typeof(self) weakSelf = self;
    [SPKUtils showConfirmation:^{
        __strong typeof(weakSelf) self = weakSelf;
        NSFileManager *fm = [NSFileManager defaultManager];
        for (SPKGalleryImportQueuedFile *item in self.queuedFiles) {
            if (item.tempFileURL) {
                [fm removeItemAtURL:item.tempFileURL error:nil];
            }
        }
        [self.queuedFiles removeAllObjects];
        [self persistQueue];
        [self.tableView reloadData];
        [self updateImportButton];
    }
                         title:title
                       message:@"They stay in the Files app; only the import queue is cleared."];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSMutableArray<NSURL *> *containers = [NSMutableArray array];  // maybe Regram backups
    for (NSURL *url in urls) {
        NSNumber *isDir = nil;
        [url getResourceValue:&isDir forKey:NSURLIsDirectoryKey error:nil];
        if (isDir.boolValue || [url.pathExtension.lowercaseString isEqualToString:@"zip"]) {
            [containers addObject:url];
        } else {
            [self enqueueCopiedFileFromURL:url];
        }
    }
    [self persistQueue];
    [self.tableView reloadData];
    [self updateImportButton];

    if (containers.count > 0) {
        [self ingestContainerURLs:containers];
    }
}

// Read away from the screen. Anything else than a Regram backup is ignored.
- (void)ingestContainerURLs:(NSArray<NSURL *> *)urls {
    // Cancelling adds nothing and deletes what was copied.
    __block atomic_bool cancelled = false;
    __block SPKNotificationPillView *pill = SPKNotifyProgress(kSPKNotificationGalleryImport, @"Reading Regram export...", ^{
        atomic_store(&cancelled, true);
        [pill dismiss];
    });
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSMutableArray<SPKGalleryImportQueuedFile *> *newItems = [NSMutableArray array];
        NSUInteger vaults = 0;
        for (NSURL *url in urls) {
            if (atomic_load(&cancelled))
                break;
            NSArray<NSDictionary *> *rows = [SPKRegramImporter vaultRowsFromPickedURL:url];
            if (rows.count == 0) {
                continue;  // not a Regram backup
            }
            vaults++;
            NSUInteger total = rows.count, done = 0;
            for (NSDictionary *row in rows) {
                if (atomic_load(&cancelled))
                    break;
                SPKGalleryImportQueuedFile *item = [weakSelf queuedItemFromRegramRow:row];
                if (item) {
                    [newItems addObject:item];
                }
                done++;
                dispatch_async(dispatch_get_main_queue(), ^{
                    [pill setProgress:(float)done / (float)total animated:YES];
                    [pill updateProgressTitle:@"Reading Regram export..."
                                     subtitle:[NSString stringWithFormat:@"%lu of %lu", (unsigned long)done, (unsigned long)total]];
                });
            }
        }

        void (^discardItems)(void) = ^{
            for (SPKGalleryImportQueuedFile *item in newItems) {
                if (item.tempFileURL)
                    [[NSFileManager defaultManager] removeItemAtURL:item.tempFileURL error:nil];
            }
        };
        if (atomic_load(&cancelled)) {
            discardItems();
            return;
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (atomic_load(&cancelled)) {
                discardItems();
                return;
            }
            if (!self) {
                return;
            }
            if (newItems.count > 0) {
                [self.queuedFiles addObjectsFromArray:newItems];
                [self persistQueue];
                [self.tableView reloadData];
                [self updateImportButton];
                [pill showSuccessWithTitle:@"Media Vault ready"
                                  subtitle:[NSString stringWithFormat:@"%lu item%@ added to the queue", (unsigned long)newItems.count, newItems.count == 1 ? @"" : @"s"]
                                      icon:SPKNotificationIconNamed(@"arrow_down")];
            } else if (vaults > 0) {
                [pill showInfoWithTitle:@"Nothing to import" subtitle:@"The Regram vault had no media." icon:nil];
            } else {
                [pill showErrorWithTitle:@"Not a Regram vault" subtitle:@"Pick a Regram export folder or MediaVault.zip."];
            }
        });
    });
}

// A file of Regram, with its own details.
- (SPKGalleryImportQueuedFile *)queuedItemFromRegramRow:(NSDictionary *)row {
    NSString *srcPath = [SPKRegramImporter filePathForRow:row];
    if (srcPath.length == 0) {
        return nil;
    }
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *ext = srcPath.pathExtension.length ? srcPath.pathExtension : @"dat";
    NSURL *stagedURL = [self stagedFileURLWithExtension:ext];
    NSString *tempPath = stagedURL.path;
    [fm removeItemAtPath:tempPath error:nil];
    if (![fm copyItemAtPath:srcPath toPath:tempPath error:nil]) {
        return nil;
    }

    SPKGalleryImportQueuedFile *item = [SPKGalleryImportQueuedFile new];
    item.tempFileURL = stagedURL;
    item.fileLabel = srcPath.lastPathComponent ?: @"file";
    item.mediaType = [SPKRegramImporter mediaTypeForRow:row];
    item.fileSize = (long long)[[fm attributesOfItemAtPath:tempPath error:nil] fileSize];
    item.metadata = [SPKRegramImporter metadataForRow:row];
    item.isFavorite = [SPKRegramImporter isFavoriteRow:row];
    item.userEdited = YES;  // keeps its own details
    return item;
}

- (void)enqueueCopiedFileFromURL:(NSURL *)srcURL {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *ext = srcURL.pathExtension.length ? srcURL.pathExtension : @"dat";
    NSURL *tempURL = [self stagedFileURLWithExtension:ext];
    NSString *tempPath = tempURL.path;
    [fm removeItemAtPath:tempPath error:nil];

    // A file of iCloud must be downloaded first.
    __block NSError *copyError = nil;
    BOOL scoped = [srcURL startAccessingSecurityScopedResource];
    NSFileCoordinator *coordinator = [[NSFileCoordinator alloc] initWithFilePresenter:nil];
    NSError *coordError = nil;
    [coordinator coordinateReadingItemAtURL:srcURL
                                    options:NSFileCoordinatorReadingWithoutChanges
                                      error:&coordError
                                 byAccessor:^(NSURL *readingURL) {
                                     [fm removeItemAtURL:tempURL error:nil];
                                     [fm copyItemAtURL:readingURL toURL:tempURL error:&copyError];
                                 }];
    if (scoped) {
        [srcURL stopAccessingSecurityScopedResource];
    }

    if (![fm fileExistsAtPath:tempPath]) {
        NSString *reason = (coordError ?: copyError).localizedDescription ?: @"Could not read the file";
        SPKNotify(kSPKNotificationGalleryImport, @"Could not add the file", reason, @"error", SPKNotificationToneError);
        return;
    }

    SPKGalleryImportQueuedFile *item = [SPKGalleryImportQueuedFile new];
    item.tempFileURL = tempURL;
    item.fileLabel = srcURL.lastPathComponent ?: @"file";
    item.mediaType = [SPKGalleryFile inferMediaTypeFromFileURL:tempURL];
    item.fileSize = (long long)[[fm attributesOfItemAtPath:tempPath error:nil] fileSize];
    item.metadata = [self.sharedDefaults copy];
    SPKGalleryApplyImportHeuristicsFromFilename(item.fileLabel, item.metadata);
    [self.queuedFiles addObject:item];
}

#pragma mark - Import

- (void)updateImportButton {
    NSUInteger count = self.queuedFiles.count;
    BOOL empty = (count == 0) && !self.isImporting;
    self.tableView.backgroundView.hidden = !empty;
    self.tableView.scrollEnabled = !empty;
    // Only with files in the list.
    UIView *footer = empty ? nil : self.footerContainer;
    if (self.tableView.tableFooterView != footer) {
        self.tableView.tableFooterView = footer;
    }
    if (self.isImporting) {
        return; // shown by the progress
    }
    // "Add" and "Clear" need files in the list.
    SPKMediaChromeSetTrailingTopBarItems(self.navigationItem, empty ? @[] : @[ self.overflowBarButtonItem ]);
    [self refreshOverflowMenu];
    [self.importButton setText:[NSString stringWithFormat:@"Import %lu file%@", (unsigned long)count, count == 1 ? @"" : @"s"]];
    self.importButton.enabled = YES;
    [self updateJumpButtonVisibility];
}

- (void)setImportingChrome:(BOOL)importing {
    if (importing) {
        UIBarButtonItem *cancel = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel
                                                                                target:self
                                                                                action:@selector(cancelImport)];
        SPKMediaChromeSetTrailingTopBarItems(self.navigationItem, @[ cancel ]);
    } else {
        SPKMediaChromeSetTrailingTopBarItems(self.navigationItem, @[ self.overflowBarButtonItem ]);
        [self refreshOverflowMenu];
    }
}

- (void)cancelImport {
    self.importCancelled = YES;
}

- (void)importAll {
    if (self.isImporting || self.queuedFiles.count == 0) {
        return;
    }
    self.isImporting = YES;
    self.importCancelled = NO;
    [self setImportingChrome:YES];

    NSArray<SPKGalleryImportQueuedFile *> *batch = [self.queuedFiles copy];
    self.importButton.enabled = NO;
    [self.importButton setText:@"Importing..."];
    // The progress, with a Cancel button.
    __weak typeof(self) weakSelf = self;
    self.importPill = SPKNotifyProgress(kSPKNotificationGalleryImport, @"Importing...", ^{ [weakSelf cancelImport]; });
    [self.importPill updateProgressTitle:@"Importing..."
                                subtitle:[NSString stringWithFormat:@"0 of %lu", (unsigned long)batch.count]];

    [self importNextInBatch:batch
                      index:0
                  succeeded:[NSMutableArray array]
                   failures:0
                  lastError:nil];
}

- (void)importNextInBatch:(NSArray<SPKGalleryImportQueuedFile *> *)batch
                    index:(NSUInteger)index
                succeeded:(NSMutableArray<SPKGalleryImportQueuedFile *> *)succeeded
                 failures:(NSUInteger)failures
                lastError:(nullable NSString *)lastError {
    NSUInteger total = batch.count;
    if (self.importCancelled || index >= total) {
        [self finishImportWithSucceeded:succeeded failures:failures lastError:lastError];
        return;
    }

    [self.importPill setProgress:(total ? (float)index / (float)total : 0.0f) animated:YES];
    [self.importPill updateProgressTitle:@"Importing..."
                                subtitle:[NSString stringWithFormat:@"%lu of %lu", (unsigned long)(index + 1), (unsigned long)total]];

    // A pause between files, so Cancel still works.
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) {
            return;
        }
        SPKGalleryImportQueuedFile *item = batch[index];
        NSUInteger nextFailures = failures;
        NSString *nextError = lastError;

        // The known type, since the extension can be wrong for a sound.
        SPKGalleryMediaType mediaType = item.mediaType;
        NSError *err = nil;
        SPKGalleryFile *saved = [SPKGalleryFile saveFileToGallery:item.tempFileURL
                                                           source:(SPKGallerySource)item.metadata.source
                                                        mediaType:mediaType
                                                       folderPath:self.destinationFolderPath
                                                         metadata:item.metadata
                                                            error:&err];
        if (saved) {
            if (item.isFavorite) {
                saved.isFavorite = YES;
                [[SPKGalleryCoreDataStack shared].viewContext save:NULL];
            }
            [[NSFileManager defaultManager] removeItemAtURL:item.tempFileURL error:nil];
            item.tempFileURL = nil;
            [succeeded addObject:item];
        } else {
            nextFailures++;
            nextError = err.localizedDescription ?: @"Could not save";
        }

        [self importNextInBatch:batch
                          index:index + 1
                      succeeded:succeeded
                       failures:nextFailures
                      lastError:nextError];
    });
}

- (void)finishImportWithSucceeded:(NSMutableArray<SPKGalleryImportQueuedFile *> *)succeeded
                         failures:(NSUInteger)failures
                        lastError:(nullable NSString *)lastError {
    BOOL cancelled = self.importCancelled;
    NSUInteger imported = succeeded.count;

    self.isImporting = NO;
    [self.queuedFiles removeObjectsInArray:succeeded];
    [self persistQueue];  // already deleted
    [self.tableView reloadData];
    [self setImportingChrome:NO];
    [self updateImportButton];
    [[NSNotificationCenter defaultCenter] postNotificationName:@"SPKGalleryFavoritesSortPreferenceChanged" object:nil];

    // The result shows in the same message.
    SPKNotificationPillView *pill = self.importPill;
    self.importPill = nil;

    if (cancelled) {
        NSString *subtitle = imported
                                 ? [NSString stringWithFormat:@"%lu imported before cancel", (unsigned long)imported]
                                 : @"No files imported";
        [pill showInfoWithTitle:@"Import cancelled" subtitle:subtitle icon:nil];
        return;
    }

    if (failures > 0) {
        NSString *subtitle = lastError.length
                                 ? [NSString stringWithFormat:@"%lu couldn’t be saved · %@", (unsigned long)failures, lastError]
                                 : [NSString stringWithFormat:@"%lu couldn’t be saved", (unsigned long)failures];
        [pill showErrorWithTitle:@"Import incomplete" subtitle:subtitle];
        return;
    }

    NSString *subtitle = imported == 1 ? @"1 file saved to your gallery"
                                       : [NSString stringWithFormat:@"%lu files saved to your gallery", (unsigned long)imported];
    [pill showSuccessWithTitle:@"Imported" subtitle:subtitle icon:SPKNotificationIconNamed(@"sparkle_gallery")];
    if (self.queuedFiles.count == 0) {
        [self.navigationController popViewControllerAnimated:YES];
    }
}

@end
