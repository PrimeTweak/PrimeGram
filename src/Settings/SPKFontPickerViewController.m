#import "SPKFontPickerViewController.h"

#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

#import "../AssetUtils.h"
#import "../Shared/Fonts/SPKFontManager.h"
#import "../Shared/UI/SPKIGAlertPresenter.h"
#import "../Shared/UI/SPKMediaChrome.h"
#import "../Utils.h"
#import "SPKTopicSettingsSupport.h"

#pragma mark - Preview

static NSString *const kSPKFontSpecimenUppercase = @"ABCDEFGHIJKLMNOPQRSTUVWXYZ";
static NSString *const kSPKFontSpecimenLowercase = @"abcdefghijklmnopqrstuvwxyz";
static NSString *const kSPKFontSpecimenFigures = @"0123456789 &@#%$ ?!.,:;'\"-()";

// Lines the card up with the list below.
static CGFloat const kSPKFontSpecimenInset = 20.0;

// The sample of the chosen font, large enough to judge it, with each of its styles.
@interface SPKFontSpecimenView : UIView
@property (nonatomic, strong) UIView *card;
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, strong) UILabel *sampleLabel;
/// Letters, digits and punctuation: a missing character shows here in another font.
@property (nonatomic, strong) UIStackView *glyphsStack;
/// Two styles per row, rebuilt for each font.
@property (nonatomic, strong) UIStackView *facesStack;
@property (nonatomic, strong) UILabel *hintLabel;
/// Keeps the card at the height of the longest sample, so it does not move when the sample
/// changes.
@property (nonatomic, strong) NSLayoutConstraint *sampleHeightConstraint;
/// All the samples, to measure the longest one.
@property (nonatomic, copy) NSArray<NSString *> *sampleTexts;
- (void)updateSampleHeightForWidth:(CGFloat)width;
@end

@implementation SPKFontSpecimenView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self)
        return nil;

    _card = [[UIView alloc] init];
    _card.backgroundColor = [SPKUtils SPKColor_InstagramSecondaryBackground];
    _card.layer.cornerRadius = 20.0;
    _card.layer.cornerCurve = kCACornerCurveContinuous;
    _card.clipsToBounds = YES;
    _card.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:_card];

    _nameLabel = [[UILabel alloc] init];
    _nameLabel.textColor = [SPKUtils SPKColor_InstagramPrimaryText];
    _nameLabel.numberOfLines = 1;
    _nameLabel.adjustsFontSizeToFitWidth = YES;
    _nameLabel.minimumScaleFactor = 0.6;
    _nameLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [_card addSubview:_nameLabel];

    _sampleLabel = [[UILabel alloc] init];
    _sampleLabel.textColor = [SPKUtils SPKColor_InstagramSecondaryText];
    // The height below decides how many lines fit.
    _sampleLabel.numberOfLines = 0;
    _sampleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [_card addSubview:_sampleLabel];

    _glyphsStack = [[UIStackView alloc] init];
    _glyphsStack.axis = UILayoutConstraintAxisVertical;
    _glyphsStack.spacing = 6.0;
    _glyphsStack.translatesAutoresizingMaskIntoConstraints = NO;
    for (NSString *line in @[ kSPKFontSpecimenUppercase, kSPKFontSpecimenLowercase, kSPKFontSpecimenFigures ]) {
        UILabel *label = [[UILabel alloc] init];
        label.text = line;
        label.textColor = [SPKUtils SPKColor_InstagramPrimaryText];
        label.numberOfLines = 1;
        // The text shrinks to stay on one line.
        label.adjustsFontSizeToFitWidth = YES;
        label.minimumScaleFactor = 0.45;
        [_glyphsStack addArrangedSubview:label];
    }
    [_card addSubview:_glyphsStack];

    _facesStack = [[UIStackView alloc] init];
    _facesStack.axis = UILayoutConstraintAxisVertical;
    _facesStack.spacing = 10.0;
    _facesStack.translatesAutoresizingMaskIntoConstraints = NO;
    [_card addSubview:_facesStack];

    _hintLabel = [[UILabel alloc] init];
    _hintLabel.text = @"Tap to change the sample";
    _hintLabel.textColor = [SPKUtils SPKColor_InstagramTertiaryText];
    _hintLabel.font = [UIFont systemFontOfSize:11.0 weight:UIFontWeightMedium];
    _hintLabel.textAlignment = NSTextAlignmentCenter;
    _hintLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [_card addSubview:_hintLabel];

    CGFloat const inset = kSPKFontSpecimenInset;
    [NSLayoutConstraint activateConstraints:@[
        [_card.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:inset],
        [_card.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-inset],
        [_card.topAnchor constraintEqualToAnchor:self.topAnchor],
        [_card.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],

        [_nameLabel.leadingAnchor constraintEqualToAnchor:_card.leadingAnchor constant:inset],
        [_nameLabel.trailingAnchor constraintEqualToAnchor:_card.trailingAnchor constant:-inset],
        [_nameLabel.topAnchor constraintEqualToAnchor:_card.topAnchor constant:inset],

        [_sampleLabel.leadingAnchor constraintEqualToAnchor:_nameLabel.leadingAnchor],
        [_sampleLabel.trailingAnchor constraintEqualToAnchor:_nameLabel.trailingAnchor],
        [_sampleLabel.topAnchor constraintEqualToAnchor:_nameLabel.bottomAnchor constant:8.0],
        (_sampleHeightConstraint = [_sampleLabel.heightAnchor constraintEqualToConstant:0.0]),

        [_glyphsStack.leadingAnchor constraintEqualToAnchor:_nameLabel.leadingAnchor],
        [_glyphsStack.trailingAnchor constraintEqualToAnchor:_nameLabel.trailingAnchor],
        [_glyphsStack.topAnchor constraintEqualToAnchor:_sampleLabel.bottomAnchor constant:16.0],

        [_facesStack.leadingAnchor constraintEqualToAnchor:_nameLabel.leadingAnchor],
        [_facesStack.trailingAnchor constraintEqualToAnchor:_nameLabel.trailingAnchor],
        [_facesStack.topAnchor constraintEqualToAnchor:_glyphsStack.bottomAnchor constant:16.0],

        [_hintLabel.leadingAnchor constraintEqualToAnchor:_nameLabel.leadingAnchor],
        [_hintLabel.trailingAnchor constraintEqualToAnchor:_nameLabel.trailingAnchor],
        [_hintLabel.topAnchor constraintEqualToAnchor:_facesStack.bottomAnchor constant:14.0],
        // Gives the card its height.
        [_hintLabel.bottomAnchor constraintEqualToAnchor:_card.bottomAnchor constant:-14.0],
    ]];
    return self;
}

- (UILabel *)faceLabel {
    UILabel *label = [[UILabel alloc] init];
    label.textColor = [SPKUtils SPKColor_InstagramPrimaryText];
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = 0.7;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    return label;
}

// Measures again when the width changes.
- (void)updateSampleHeightForWidth:(CGFloat)width {
    UIFont *font = self.sampleLabel.font;
    if (!font)
        return;
    CGFloat twoLines = ceil(font.lineHeight * 2.0);
    CGFloat available = width - (kSPKFontSpecimenInset * 4.0); // margins of the card and of the text, on both sides
    CGFloat tallest = twoLines;
    if (available > 0.0) {
        for (NSString *text in self.sampleTexts) {
            if (text.length == 0)
                continue;
            CGRect rect = [text boundingRectWithSize:CGSizeMake(available, CGFLOAT_MAX)
                                             options:NSStringDrawingUsesLineFragmentOrigin
                                          attributes:@{NSFontAttributeName : font}
                                             context:nil];
            tallest = MAX(tallest, ceil(CGRectGetHeight(rect)));
        }
    }
    if (fabs(self.sampleHeightConstraint.constant - tallest) > 0.5)
        self.sampleHeightConstraint.constant = tallest;
}

- (void)configureWithName:(NSString *)name
              displayFont:(UIFont *)displayFont
               sampleFont:(UIFont *)sampleFont
               sampleText:(NSString *)sampleText
              sampleTexts:(NSArray<NSString *> *)sampleTexts
                glyphFont:(UIFont *)glyphFont
              faceTitles:(NSArray<NSString *> *)faceTitles
               faceFonts:(NSArray<UIFont *> *)faceFonts
             overflowText:(NSString *)overflowText {
    self.nameLabel.text = name;
    self.nameLabel.font = displayFont;
    self.sampleLabel.text = sampleText;
    self.sampleLabel.font = sampleFont;
    self.sampleTexts = sampleTexts.count > 0 ? sampleTexts : (sampleText.length > 0 ? @[ sampleText ] : @[]);
    [self updateSampleHeightForWidth:CGRectGetWidth(self.bounds)];

    for (UIView *line in self.glyphsStack.arrangedSubviews) {
        if ([line isKindOfClass:[UILabel class]])
            ((UILabel *)line).font = glyphFont;
    }

    for (UIView *row in self.facesStack.arrangedSubviews) {
        [self.facesStack removeArrangedSubview:row];
        [row removeFromSuperview];
    }

    // Two per row, since style names can be long.
    UIStackView *row = nil;
    for (NSUInteger index = 0; index < faceTitles.count; index++) {
        if (index % 2 == 0) {
            row = [[UIStackView alloc] init];
            row.axis = UILayoutConstraintAxisHorizontal;
            row.distribution = UIStackViewDistributionFillEqually;
            row.alignment = UIStackViewAlignmentFirstBaseline;
            row.spacing = 12.0;
            [self.facesStack addArrangedSubview:row];
        }
        UILabel *label = [self faceLabel];
        label.text = faceTitles[index];
        label.font = index < faceFonts.count ? faceFonts[index] : nil;
        [row addArrangedSubview:label];
    }
    // An empty place keeps the last row aligned.
    if (faceTitles.count % 2 == 1 && row)
        [row addArrangedSubview:[[UIView alloc] init]];

    if (overflowText.length > 0) {
        UILabel *label = [self faceLabel];
        label.text = overflowText;
        label.textColor = [SPKUtils SPKColor_InstagramSecondaryText];
        label.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightMedium];
        [self.facesStack addArrangedSubview:label];
    }
}

@end

#pragma mark - Picker

// A tap shows the next one: sentences with every letter, and words used by Instagram.
static NSArray<NSString *> *SPKFontSpecimenSamples(void) {
    static NSArray<NSString *> *samples = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        samples = @[
            @"1,234 likes · 12h · 4.2K views · Reply",
            @"The quick brown fox jumped over the lazy dog.",
            @"West quickly gave Bert handsome prizes for six juicy plums.",
            @"Five or six big jet planes zoomed quickly by the tower.",
        ];
    });
    return samples;
}

@interface SPKFontPickerViewController () <UIDocumentPickerDelegate>
@property (nonatomic, strong) SPKFontSpecimenView *specimenView;
@property (nonatomic, copy) NSArray<NSString *> *families;
@property (nonatomic, copy) NSArray<SPKFontFile *> *files;
/// The font files of each family: { key, title, files }.
@property (nonatomic, copy) NSArray<NSDictionary *> *fileGroups;
@property (nonatomic, strong) NSMutableSet<NSString *> *expandedGroups;
@property (nonatomic, assign) BOOL seededExpansion;
@property (nonatomic, assign) BOOL expandsGroupsForSearch;
@property (nonatomic, assign) NSUInteger sampleIndex;
// Kept while the file picker is open, or nothing would receive the files.
@property (nonatomic, strong, nullable) UIDocumentPickerViewController *activePicker;
@end

@implementation SPKFontPickerViewController

- (instancetype)init {
    return [super initWithTitle:@"App font" sections:@[]];
}

- (void)viewDidLoad {
    [super viewDidLoad];

    self.specimenView = [[SPKFontSpecimenView alloc] initWithFrame:CGRectZero];
    [self.specimenView addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self
                                                                                    action:@selector(cycleSampleText)]];
    self.tableView.tableHeaderView = self.specimenView;
    [self reloadFonts];
}

// The base page clears its buttons each time it appears, so Import is added again.
- (void)setupNavigationItems {
    [super setupNavigationItems];
    SPKMediaChromeSetTrailingTopBarItems(self.navigationItem, @[
        SPKMediaChromeTopBarButtonItemWithTint(@"plus", self, @selector(presentImportPicker),
                                               [SPKUtils SPKColor_InstagramPrimaryText], @"Import font"),
    ]);
}

// The fonts can have changed since the last visit.
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadFonts];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self layoutSpecimenHeader];
}

#pragma mark - Fonts for the rows

// The real iOS font, which the font option replaces everywhere else.
- (UIFont *)systemFontOfSize:(CGFloat)size weight:(UIFontWeight)weight {
    UIFontDescriptor *descriptor = [UIFontDescriptor preferredFontDescriptorWithTextStyle:UIFontTextStyleBody];
    descriptor = [descriptor fontDescriptorByAddingAttributes:@{
        UIFontDescriptorTraitsAttribute : @{UIFontWeightTrait : @(weight)}
    }];
    return [UIFont fontWithDescriptor:descriptor size:size];
}

- (UIFont *)systemFontOfSize:(CGFloat)size weight:(UIFontWeight)weight italic:(BOOL)italic {
    UIFont *font = [self systemFontOfSize:size weight:weight];
    if (!italic || !font)
        return font;
    UIFontDescriptor *descriptor =
        [font.fontDescriptor fontDescriptorWithSymbolicTraits:font.fontDescriptor.symbolicTraits | UIFontDescriptorTraitItalic];
    return descriptor ? [UIFont fontWithDescriptor:descriptor size:size] : font;
}

- (UIFont *)fontForFamily:(NSString *)family size:(CGFloat)size weight:(UIFontWeight)weight {
    if (family.length == 0)
        return [self systemFontOfSize:size weight:weight];
    UIFont *font = [SPKFontManager fontInFamily:family size:size weight:weight italic:NO];
    return font ?: [self systemFontOfSize:size weight:weight];
}

#pragma mark - Specimen

- (void)layoutSpecimenHeader {
    if (!self.specimenView)
        return;
    CGFloat width = CGRectGetWidth(self.tableView.bounds);
    if (width <= 0.0)
        return;

    [self.specimenView updateSampleHeightForWidth:width];

    // A table header needs a fixed height, so it is measured here.
    CGFloat height = [self.specimenView systemLayoutSizeFittingSize:CGSizeMake(width, UILayoutFittingCompressedSize.height)
                                      withHorizontalFittingPriority:UILayoutPriorityRequired
                                            verticalFittingPriority:UILayoutPriorityFittingSizeLevel]
                         .height;
    if (height <= 0.0)
        return;
    height += 12.0; // breathing room before the first section

    CGRect frame = CGRectMake(0, 0, width, height);
    if (!CGRectEqualToRect(self.specimenView.frame, frame)) {
        self.specimenView.frame = frame;
        self.tableView.tableHeaderView = self.specimenView; // re-measure
    }
}

// Enough styles to judge a font.
static NSUInteger const kSPKFontSpecimenFaceLimit = 6;

- (void)cycleSampleText {
    self.sampleIndex = (self.sampleIndex + 1) % SPKFontSpecimenSamples().count;
    // A short fade, since only the card changes.
    [UIView transitionWithView:self.specimenView
                      duration:0.18
                       options:UIViewAnimationOptionTransitionCrossDissolve
                    animations:^{
                        [self refreshSpecimen];
                    }
                    completion:nil];
    [[UISelectionFeedbackGenerator new] selectionChanged];
}

- (void)refreshSpecimen {
    NSString *family = [SPKFontManager selectedFamilyName];
    NSMutableArray<NSString *> *titles = [NSMutableArray array];
    NSMutableArray<UIFont *> *fonts = [NSMutableArray array];
    NSString *overflow = nil;

    if (family.length > 0) {
        // The styles the font really has. One without a bold would otherwise show the same line
        // twice.
        NSArray<SPKFontFace *> *faces = [SPKFontManager facesInFamily:family];
        for (SPKFontFace *face in faces) {
            if (titles.count >= kSPKFontSpecimenFaceLimit)
                break;
            UIFont *font = [UIFont fontWithName:face.postScriptName size:17.0];
            if (!font)
                continue;
            [titles addObject:face.styleName.length > 0 ? face.styleName : @"Regular"];
            [fonts addObject:font];
        }
        NSUInteger remaining = faces.count - titles.count;
        if (remaining > 0)
            overflow = [NSString stringWithFormat:@"and %lu more %@", (unsigned long)remaining,
                                                  remaining == 1 ? @"face" : @"faces"];
    } else {
        // The weights that Instagram and the tweak use.
        NSArray<NSString *> *systemTitles = @[
            @"Regular", @"Medium",
            @"Bold", @"Italic"
        ];
        NSArray<NSNumber *> *systemWeights = @[ @(UIFontWeightRegular), @(UIFontWeightMedium),
                                                @(UIFontWeightBold), @(UIFontWeightRegular) ];
        for (NSUInteger index = 0; index < systemTitles.count; index++) {
            UIFont *font = [self systemFontOfSize:17.0
                                           weight:systemWeights[index].doubleValue
                                           italic:(index == 3)];
            if (!font)
                continue;
            [titles addObject:systemTitles[index]];
            [fonts addObject:font];
        }
    }

    NSArray<NSString *> *samples = SPKFontSpecimenSamples();
    [self.specimenView configureWithName:family.length > 0 ? family : @"Default"
                             displayFont:[self fontForFamily:family size:30.0 weight:UIFontWeightSemibold]
                              sampleFont:[self fontForFamily:family size:16.0 weight:UIFontWeightRegular]
                              sampleText:samples[self.sampleIndex % samples.count]
                             sampleTexts:samples
                               glyphFont:[self fontForFamily:family size:15.0 weight:UIFontWeightRegular]
                              faceTitles:titles
                               faceFonts:fonts
                            overflowText:overflow];
    [self.view setNeedsLayout];
}

#pragma mark - Sections

- (void)reloadFonts {
    self.files = [SPKFontManager importedFonts];
    self.families = [SPKFontManager importedFamilyNames];
    [self rebuildFileGroups];
    [self rebuildSections];
    [self refreshSpecimen];
}

// One group per family, since a font often has one file per style. Unreadable files have their
// own group.
- (void)rebuildFileGroups {
    NSMutableArray<NSString *> *order = [NSMutableArray array];
    NSMutableDictionary<NSString *, NSMutableArray<SPKFontFile *> *> *buckets = [NSMutableDictionary dictionary];

    for (SPKFontFile *file in self.files) {
        NSString *key = file.familyName.length > 0 ? file.familyName : @"";
        NSMutableArray<SPKFontFile *> *bucket = buckets[key];
        if (!bucket) {
            bucket = [NSMutableArray array];
            buckets[key] = bucket;
            [order addObject:key];
        }
        [bucket addObject:file];
    }

    NSMutableArray<NSDictionary *> *groups = [NSMutableArray array];
    for (NSString *key in order) {
        [groups addObject:@{
            @"key" : key,
            @"title" : key.length > 0 ? key : @"Unrecognized",
            @"files" : [buckets[key] copy],
        }];
    }
    self.fileGroups = groups;

    if (!self.expandedGroups)
        self.expandedGroups = [NSMutableSet set];
    // A single group starts open. It stays closed once closed.
    if (!self.seededExpansion && groups.count > 0) {
        self.seededExpansion = YES;
        if (groups.count == 1)
            [self.expandedGroups addObject:groups.firstObject[@"key"]];
    }
    // Forgets the open state of a deleted family.
    NSMutableSet<NSString *> *liveKeys = [NSMutableSet setWithArray:order];
    [self.expandedGroups intersectSet:liveKeys];
}

- (NSString *)sizeTextForFiles:(NSArray<SPKFontFile *> *)files {
    unsigned long long total = 0;
    for (SPKFontFile *file in files)
        total += file.byteSize;
    return [NSByteCountFormatter stringFromByteCount:(long long)total countStyle:NSByteCountFormatterCountStyleFile];
}

- (void)rebuildSections {
    NSString *selected = [SPKFontManager selectedFamilyName];
    __weak typeof(self) weakSelf = self;

    NSMutableArray<SPKSetting *> *fontRows = [NSMutableArray array];
    SPKSetting *defaultRow = [SPKSetting buttonCellWithTitle:@"Default"
                                                    subtitle:@""
                                                        icon:nil
                                                      action:^{
                                                          [weakSelf selectFamily:nil];
                                                      }];
    // A checkmark, no arrow: these rows are choices. The Default row always uses the iOS font.
    defaultRow.userInfo = @{
        @"checkmarked" : @(selected.length == 0),
        @"hidesDisclosure" : @(YES),
        @"family" : @"",
    };
    [fontRows addObject:defaultRow];

    for (NSString *family in self.families) {
        SPKSetting *row = [SPKSetting buttonCellWithTitle:family
                                                 subtitle:@""
                                                     icon:nil
                                                   action:^{
                                                       [weakSelf selectFamily:family];
                                                   }];
        // Each name is written in its own font.
        row.userInfo = @{
            @"checkmarked" : @([family isEqualToString:selected]),
            @"hidesDisclosure" : @(YES),
            @"family" : family,
        };
        [fontRows addObject:row];
    }

    NSMutableArray *sections = [NSMutableArray array];
    [sections addObject:SPKTopicSection(@"Font", fontRows,
                                        @"Replaces the font across Instagram and PrimeGram. Instagram's logo, the story text tool, and numbers that stay column-aligned keep their own fonts.")];

    if (self.fileGroups.count > 0) {
        NSMutableArray<SPKSetting *> *fileRows = [NSMutableArray array];
        for (NSDictionary *group in self.fileGroups) {
            NSString *key = group[@"key"];
            NSArray<SPKFontFile *> *files = group[@"files"];
            BOOL expanded = self.expandsGroupsForSearch || [self.expandedGroups containsObject:key];

            NSString *count = files.count == 1 ? @"1 file" : [NSString stringWithFormat:@"%lu files", (unsigned long)files.count];
            SPKSetting *groupRow = [SPKSetting buttonCellWithTitle:group[@"title"]
                                                          subtitle:[NSString stringWithFormat:@"%@ · %@", count, [self sizeTextForFiles:files]]
                                                              icon:nil
                                                            action:^{
                                                                [weakSelf toggleGroupWithKey:key];
                                                            }];
            // The arrow is drawn by hand, so it can point down when the group is open.
            groupRow.userInfo = @{@"group" : key, @"expanded" : @(expanded), @"hidesDisclosure" : @(YES)};
            [fileRows addObject:groupRow];

            if (!expanded)
                continue;
            for (SPKFontFile *file in files) {
                NSString *size = [NSByteCountFormatter stringFromByteCount:(long long)file.byteSize
                                                                countStyle:NSByteCountFormatterCountStyleFile];
                NSString *subtitle = file.familyName.length > 0
                                         ? size
                                         : [NSString stringWithFormat:@"Not a usable font · %@", size];
                SPKSetting *row = [SPKSetting staticCellWithTitle:file.fileName subtitle:subtitle icon:nil];
                row.userInfo = @{@"file" : file, @"indented" : @(YES)};
                [fileRows addObject:row];
            }
        }
        [sections addObject:SPKTopicSection(@"Imported files", fileRows,
                                            @"Tap a family to see its files, and swipe a file to delete it. A family split across several files needs all of them for its weights to work. Files are stored inside PrimeGram, so uninstalling removes them.")];
    }

    [self replaceSections:sections];
}

// A search opens every group, or the files of a closed one would not be found.
- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    BOOL searching = searchController.searchBar.text.length > 0;
    if (searching != self.expandsGroupsForSearch) {
        self.expandsGroupsForSearch = searching;
        [self rebuildSections];
    }
    [super updateSearchResultsForSearchController:searchController];
}

- (void)toggleGroupWithKey:(NSString *)key {
    if (!key)
        return;
    if ([self.expandedGroups containsObject:key])
        [self.expandedGroups removeObject:key];
    else
        [self.expandedGroups addObject:key];
    [self rebuildSections];
}

- (void)selectFamily:(NSString *)family {
    NSString *current = [SPKFontManager selectedFamilyName];
    BOOL unchanged = (family.length == 0 && current.length == 0) || (family.length > 0 && [family isEqualToString:current]);
    if (unchanged)
        return;

    [SPKFontManager setSelectedFamilyName:family];
    // Saved right away, since the restart may follow.
    [NSUserDefaults.standardUserDefaults synchronize];

    [self rebuildSections];
    [self refreshSpecimen];
    [SPKUtils showRestartConfirmation];
}

#pragma mark - Rows

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [super tableView:tableView cellForRowAtIndexPath:indexPath];
    SPKSetting *row = self.sections[indexPath.section][@"rows"][indexPath.row];

    // The base page styles its rows this way, so the font is set there too.
    NSString *family = row.userInfo[@"family"];
    if (family && [cell.contentConfiguration isKindOfClass:[UIListContentConfiguration class]]) {
        UIListContentConfiguration *content = [(UIListContentConfiguration *)cell.contentConfiguration copy];
        CGFloat pointSize = content.textProperties.font.pointSize ?: [UIFont preferredFontForTextStyle:UIFontTextStyleBody].pointSize;
        UIFont *rowFont = [self fontForFamily:family size:pointSize weight:UIFontWeightRegular];
        if (rowFont) {
            content.textProperties.font = rowFont;
            cell.contentConfiguration = content;
        }
    }

    // Files are set back under their family.
    if ([row.userInfo[@"indented"] boolValue] && [cell.contentConfiguration isKindOfClass:[UIListContentConfiguration class]]) {
        UIListContentConfiguration *content = [(UIListContentConfiguration *)cell.contentConfiguration copy];
        NSDirectionalEdgeInsets margins = content.directionalLayoutMargins;
        margins.leading += 16.0;
        content.directionalLayoutMargins = margins;
        cell.contentConfiguration = content;
    }

    if (row.userInfo[@"group"]) {
        UIImageView *chevronView = [[UIImageView alloc] initWithImage:[self groupChevronImage]];
        chevronView.tintColor = [SPKUtils SPKColor_InstagramTertiaryText];
        // Right when closed, down when open.
        if ([row.userInfo[@"expanded"] boolValue])
            chevronView.transform = CGAffineTransformMakeRotation(M_PI_2);
        cell.accessoryView = chevronView;
    } else if (row.userInfo[@"checkmarked"]) {
        if ([row.userInfo[@"checkmarked"] boolValue]) {
            UIImageView *checkmarkView = [[UIImageView alloc] initWithImage:[SPKAssetUtils instagramIconNamed:@"circle_check_filled"]];
            checkmarkView.tintColor = [SPKUtils SPKColor_InstagramBlue];
            cell.accessoryView = checkmarkView;
        } else {
            cell.accessoryView = nil;
            cell.accessoryType = UITableViewCellAccessoryNone;
        }
    } else {
        // A reused row could keep the previous arrow.
        cell.accessoryView = nil;
    }
    return cell;
}

- (UIImage *)groupChevronImage {
    UIImage *image = [SPKAssetUtils instagramIconNamed:@"chevron_right"
                                             pointSize:14.0
                                         renderingMode:UIImageRenderingModeAlwaysTemplate];
    if (image)
        return image;
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:12.0
                                                                                         weight:UIImageSymbolWeightSemibold];
    return [[UIImage systemImageNamed:@"chevron.right" withConfiguration:config] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

#pragma mark - Delete

- (SPKFontFile *)fileAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section >= (NSInteger)self.sections.count)
        return nil;
    NSArray *rows = self.sections[indexPath.section][@"rows"];
    if (indexPath.row >= (NSInteger)rows.count)
        return nil;
    SPKSetting *row = rows[indexPath.row];
    return [row.userInfo[@"file"] isKindOfClass:[SPKFontFile class]] ? row.userInfo[@"file"] : nil;
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return [self fileAtIndexPath:indexPath] != nil;
}

// The base page allows no swipe; this one does.
- (UITableViewCellEditingStyle)tableView:(UITableView *)tableView editingStyleForRowAtIndexPath:(NSIndexPath *)indexPath {
    return [self fileAtIndexPath:indexPath] ? UITableViewCellEditingStyleDelete : UITableViewCellEditingStyleNone;
}

// The tweak's own delete button, a trash icon.
- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView
    trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    SPKFontFile *file = [self fileAtIndexPath:indexPath];
    if (!file)
        return nil;

    __weak typeof(self) weakSelf = self;
    UIContextualAction *deleteAction =
        [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive
                                                title:nil
                                              handler:^(__unused UIContextualAction *action, __unused UIView *sourceView,
                                                        void (^completionHandler)(BOOL)) {
                                                  [weakSelf deleteFontFile:file];
                                                  completionHandler(YES);
                                              }];
    deleteAction.image = [SPKAssetUtils menuIconNamed:@"trash"];
    deleteAction.backgroundColor = [SPKUtils SPKColor_InstagramDestructive];
    deleteAction.accessibilityLabel = @"Delete Font File";
    UISwipeActionsConfiguration *configuration = [UISwipeActionsConfiguration configurationWithActions:@[ deleteAction ]];
    configuration.performsFirstActionWithFullSwipe = YES;
    return configuration;
}

- (void)tableView:(UITableView *)tableView
    commitEditingStyle:(UITableViewCellEditingStyle)editingStyle
     forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle != UITableViewCellEditingStyleDelete)
        return;
    [self deleteFontFile:[self fileAtIndexPath:indexPath]];
}

- (void)deleteFontFile:(SPKFontFile *)file {
    if (!file)
        return;

    NSString *wasSelected = [SPKFontManager selectedFamilyName];
    NSError *error = nil;
    if (![SPKFontManager removeFontFile:file error:&error]) {
        [self presentErrorWithTitle:@"Unable to delete font" message:error.localizedDescription];
        return;
    }

    [self reloadFonts];
    // Deleting the font in use brings back the default one, fully applied after a restart.
    if (wasSelected.length > 0 && [SPKFontManager selectedFamilyName].length == 0) {
        [NSUserDefaults.standardUserDefaults synchronize];
        [SPKUtils showRestartConfirmation];
    }
}

#pragma mark - Import

- (void)presentImportPicker {
    NSMutableArray<UTType *> *types = [NSMutableArray array];
    for (NSString *identifier in @[ @"public.opentype-font", @"public.truetype-font",
                                    @"public.truetype-ttf-font", @"public.truetype-collection-font" ]) {
        UTType *type = [UTType typeWithIdentifier:identifier];
        if (type)
            [types addObject:type];
    }
    // Fonts can arrive with an unknown type, so any file can be picked. The import checks it.
    if (types.count == 0)
        [types addObject:UTTypeData];

    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:types asCopy:YES];
    picker.delegate = self;
    picker.allowsMultipleSelection = YES;
    self.activePicker = picker;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
    self.activePicker = nil;
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    self.activePicker = nil;

    NSUInteger imported = 0;
    NSMutableArray<NSString *> *failures = [NSMutableArray array];
    for (NSURL *url in urls) {
        NSError *error = nil;
        if ([SPKFontManager importFontAtURL:url error:&error]) {
            imported++;
        } else {
            [failures addObject:error.localizedDescription ?: url.lastPathComponent];
        }
    }

    [self reloadFonts];

    if (failures.count > 0) {
        [self presentErrorWithTitle:imported > 0 ? @"Some fonts were not imported" : @"Unable to import font"
                            message:[failures componentsJoinedByString:@"\n"]];
    }
}

- (void)presentErrorWithTitle:(NSString *)title message:(NSString *)message {
    [SPKIGAlertPresenter presentAlertFromViewController:self
                                                  title:title
                                                message:message.length > 0 ? message : @"Something went wrong."
                                                actions:@[ [SPKIGAlertAction actionWithTitle:@"OK"
                                                                                       style:SPKIGAlertActionStyleCancel
                                                                                     handler:nil] ]];
}

@end
