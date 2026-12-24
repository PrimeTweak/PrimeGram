#import "../Shared/UI/SPKDialog.h"
#import "SPKActionSectionEditViewController.h"
#import "SPKActionSectionIconPickerViewController.h"
#import "SPKInstagramIconCatalog.h"
#import "SPKSettingsHelpSheetViewController.h"
#import "SPKSettingsViewController.h"
#import "SPKTopicSettingsSupport.h"

#import "../AssetUtils.h"
#import "../Shared/ActionButton/SPKActionDescriptor.h"
#import "../Utils.h"

static char kSPKSectionEditFieldAssocKey;

@interface SPKActionSectionEditViewController () <UITableViewDataSource, UITableViewDelegate, UITableViewDragDelegate, UITableViewDropDelegate, UITextFieldDelegate>

@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) SPKActionButtonConfiguration *configuration;
@property (nonatomic, copy) NSString *sectionIdentifier;
@property (nonatomic, copy) dispatch_block_t onChange;

@end

@implementation SPKActionSectionEditViewController

- (UIView *)selectionBackgroundView {
    UIView *view = [[UIView alloc] initWithFrame:CGRectZero];
    view.backgroundColor = [SPKUtils SPKColor_InstagramPressedBackground];
    return view;
}

- (void)showIconPicker {
    SPKActionMenuSection *section = [self currentSection];
    if (!section)
        return;

    __weak typeof(self) weakSelf = self;
    SPKActionSectionIconPickerViewController *controller = [[SPKActionSectionIconPickerViewController alloc] initWithSelectedIconName:section.iconName
                                                                                                                             onSelect:^(NSString *iconName) {
                                                                                                                                 __strong typeof(weakSelf) strongSelf = weakSelf;
                                                                                                                                 if (!strongSelf)
                                                                                                                                     return;
                                                                                                                                 SPKActionMenuSection *strongSection = [strongSelf currentSection];
                                                                                                                                 strongSection.iconName = iconName;
                                                                                                                                 [strongSelf.configuration save];
                                                                                                                                 if (strongSelf.onChange)
                                                                                                                                     strongSelf.onChange();
                                                                                                                                 [strongSelf.tableView reloadData];
                                                                                                                             }];
    [self.navigationController pushViewController:controller animated:YES];
}

- (instancetype)initWithConfiguration:(SPKActionButtonConfiguration *)configuration
                    sectionIdentifier:(NSString *)sectionIdentifier
                             onChange:(dispatch_block_t)onChange {
    self = [super init];
    if (self) {
        _configuration = configuration;
        _sectionIdentifier = [sectionIdentifier copy];
        _onChange = [onChange copy];
        // The title is set again each time the page appears, since the submenu can be renamed
        // here.
        self.title = [self currentSection].title ?: @"Submenu";
    }
    return self;
}

- (SPKActionMenuSection *)currentSection {
    return [self.configuration sectionWithIdentifier:self.sectionIdentifier];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationController.navigationBar.prefersLargeTitles = NO;
    self.view.backgroundColor = [SPKUtils SPKColor_InstagramGroupedBackground];
    self.tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleGrouped];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.dragInteractionEnabled = YES;
    self.tableView.dragDelegate = self;
    self.tableView.dropDelegate = self;
    self.tableView.backgroundColor = [SPKUtils SPKColor_InstagramBackground];
    // No line between rows: gray bands separate the groups.
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.separatorColor = [SPKUtils SPKColor_InstagramSeparator];
    [self.view addSubview:self.tableView];
}

- (BOOL)isBulkSection {
    return [[self currentSection].identifier isEqualToString:@"bulk"];
}

// The name and icon of the submenu, and its removal. Its actions are arranged on Configure
// Menu.
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return [self isBulkSection] ? 1 : 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? 2 : 1;   // the name and icon, then Delete Submenu
}

// Same look as the settings pages. Deleting needs no note: its dialog explains it.
- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    return section == 0 ? SPKSettingsSectionHeaderView(nil, section, self, @selector(sectionHelpTapped:)) : nil;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return SPKSettingsSectionHeaderHeight([self tableView:tableView viewForHeaderInSection:section], section, tableView);
}

- (CGFloat)tableView:(UITableView *)tableView heightForFooterInSection:(NSInteger)section {
    return SPKSettingsGroupBandHeight();
}

- (UIView *)tableView:(UITableView *)tableView viewForFooterInSection:(NSInteger)section {
    return SPKSettingsGroupBandView();
}

- (void)sectionHelpTapped:(UIButton *)sender {
    SPKSetting *note = [SPKSetting staticCellWithTitle:@"" subtitle:@"" icon:nil];
    note.helpText = [self isBulkSection]
                        ? @"Bulk shows Download all / Copy all media / Select media on carousels. Its actions come from your single-item Download and Copy actions."
                        : @"The name and icon are what the row in Instagram's menu will show.";
    [SPKSettingsHelpSheetViewController presentForSectionTitle:self.title rows:@[ note ] fromViewController:self];
}

// Same row height as the settings.
- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return 44.0;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    SPKActionMenuSection *section = [self currentSection];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    UIListContentConfiguration *config = cell.defaultContentConfiguration;
    UIImage *deferredIconAccessoryImage = nil;
    cell.backgroundColor = [SPKUtils SPKColor_InstagramBackground];
    cell.selectedBackgroundView = [self selectionBackgroundView];
    config.textProperties.color = [SPKUtils SPKColor_InstagramPrimaryText];
    config.secondaryTextProperties.color = [SPKUtils SPKColor_InstagramSecondaryText];

    if (indexPath.section == 0) {
        if (indexPath.row == 0) {
            config.text = @"Name";
            UITextField *field = [[UITextField alloc] initWithFrame:CGRectMake(0, 0, 180, 30)];
            field.textAlignment = NSTextAlignmentRight;
            field.placeholder = @"Submenu";
            field.text = section.title;
            field.returnKeyType = UIReturnKeyDone;
            field.delegate = self;
            objc_setAssociatedObject(field, &kSPKSectionEditFieldAssocKey, self, OBJC_ASSOCIATION_ASSIGN);
            [field addTarget:self action:@selector(titleFieldChanged:) forControlEvents:UIControlEventEditingChanged];
            cell.accessoryView = field;
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        } else if (indexPath.row == 1) {
            config.text = @"Icon";
            config.secondaryText = nil;
            config.image = nil;
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;

            UIImage *iconImage = SPKSettingsIcon(section.iconName);
            if (iconImage) {
                deferredIconAccessoryImage = iconImage;
            }

            cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        }
    } else {
        config.text = @"Delete submenu";
        config.textProperties.color = [SPKUtils SPKColor_InstagramDestructive];
        config.image = SPKSettingsIcon(@"trash");
        config.imageProperties.tintColor = [SPKUtils SPKColor_InstagramDestructive];
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    }

    cell.contentConfiguration = config;
    if (deferredIconAccessoryImage) {
        UIImageView *iconView = [[UIImageView alloc] initWithImage:deferredIconAccessoryImage];
        iconView.tintColor = [SPKUtils SPKColor_InstagramSecondaryText];
        iconView.contentMode = UIViewContentModeScaleAspectFit;
        iconView.translatesAutoresizingMaskIntoConstraints = NO;
        [cell.contentView addSubview:iconView];
        [NSLayoutConstraint activateConstraints:@[
            [iconView.centerYAnchor constraintEqualToAnchor:cell.contentView.centerYAnchor],
            [iconView.trailingAnchor constraintEqualToAnchor:cell.contentView.layoutMarginsGuide.trailingAnchor],
            [iconView.widthAnchor constraintEqualToConstant:24.0],
            [iconView.heightAnchor constraintEqualToConstant:24.0]
        ]];
    }
    return cell;
}

- (BOOL)tableView:(UITableView *)tableView canMoveRowAtIndexPath:(NSIndexPath *)indexPath {
    return indexPath.section == 1;
}

- (NSArray<UIDragItem *> *)tableView:(UITableView *)tableView itemsForBeginningDragSession:(id<UIDragSession>)session atIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section != 1)
        return @[];
    NSString *identifier = [self currentSection].actions[indexPath.row];
    UIDragItem *item = [[UIDragItem alloc] initWithItemProvider:[[NSItemProvider alloc] initWithObject:identifier]];
    item.localObject = identifier;
    return @[ item ];
}

- (BOOL)tableView:(UITableView *)tableView dragSessionAllowsMoveOperation:(id<UIDragSession>)session {
    return YES;
}

- (BOOL)tableView:(UITableView *)tableView dragSessionIsRestrictedToDraggingApplication:(id<UIDragSession>)session {
    return YES;
}

- (UITableViewDropProposal *)tableView:(UITableView *)tableView dropSessionDidUpdate:(id<UIDropSession>)session withDestinationIndexPath:(NSIndexPath *)destinationIndexPath {
    if (session.localDragSession == nil || destinationIndexPath.section != 1) {
        return [[UITableViewDropProposal alloc] initWithDropOperation:UIDropOperationCancel];
    }
    return [[UITableViewDropProposal alloc] initWithDropOperation:UIDropOperationMove intent:UITableViewDropIntentInsertAtDestinationIndexPath];
}

- (void)tableView:(UITableView *)tableView performDropWithCoordinator:(id<UITableViewDropCoordinator>)coordinator {
    NSIndexPath *destinationIndexPath = coordinator.destinationIndexPath;
    id<UITableViewDropItem> dropItem = coordinator.items.firstObject;
    NSIndexPath *sourceIndexPath = dropItem.sourceIndexPath;
    if (!destinationIndexPath || !sourceIndexPath || sourceIndexPath.section != 1 || destinationIndexPath.section != 1)
        return;

    NSInteger rowCount = [self currentSection].actions.count;
    NSInteger destinationRow = MIN(MAX(0, destinationIndexPath.row), MAX(0, rowCount - 1));
    NSIndexPath *target = [NSIndexPath indexPathForRow:destinationRow inSection:1];

    [tableView
        performBatchUpdates:^{
            [self.configuration moveActionInSectionIdentifier:self.sectionIdentifier fromIndex:sourceIndexPath.row toIndex:target.row];
            [self.configuration save];
            if (self.onChange)
                self.onChange();
            [tableView moveRowAtIndexPath:sourceIndexPath toIndexPath:target];
        }
                 completion:nil];
    [coordinator dropItem:dropItem.dragItem toRowAtIndexPath:target];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];

    if (indexPath.section == 0 && indexPath.row == 1) {
        [self showIconPicker];
        return;
    }
    if (indexPath.section == 1)
        [self confirmDeleteSubmenu];
}

// The actions of a deleted submenu go to "Not in the Menu".
- (void)confirmDeleteSubmenu {
    SPKActionMenuSection *section = [self currentSection];
    NSString *message = section.actions.count > 0
        ? [NSString stringWithFormat:@"Its %lu action%@ move back to \"Not in the menu\".",
           (unsigned long)section.actions.count, section.actions.count == 1 ? @"" : @"s"]
        : @"This group has nothing in it.";

    __weak typeof(self) weakSelf = self;
    [SPKDialog presentFromController:self
                               title:[NSString stringWithFormat:@"Delete \"%@\"", section.title]
                             message:message
                             actions:@[
                                 [SPKDialogAction actionWithTitle:@"Cancel"
                                                            style:SPKDialogActionStyleCancel
                                                          handler:nil],
                                 [SPKDialogAction actionWithTitle:@"Delete"
                                                            style:SPKDialogActionStyleDestructive
                                                          handler:^{
                                     typeof(self) strongSelf = weakSelf;
                                     if (!strongSelf)
                                         return;
                                     SPKActionMenuSection *doomed = [strongSelf currentSection];
                                     for (NSString *identifier in [doomed.actions copy])
                                         [strongSelf.configuration setAction:identifier assignedToSectionIdentifier:nil];
                                     [strongSelf.configuration.sections removeObject:doomed];
                                     [strongSelf.configuration normalize];
                                     [strongSelf.configuration save];
                                     if (strongSelf.onChange)
                                         strongSelf.onChange();
                                     [strongSelf.navigationController popViewControllerAnimated:YES];
                                 }],
                             ]];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

- (void)titleFieldChanged:(UITextField *)sender {
    SPKActionMenuSection *section = [self currentSection];
    section.title = sender.text.length > 0 ? sender.text : @"Submenu";
    self.title = section.title;
    [self.configuration save];
    if (self.onChange)
        self.onChange();
}

- (void)setEditing:(BOOL)editing animated:(BOOL)animated {
    [super setEditing:editing animated:animated];
    [self.tableView setEditing:editing animated:animated];
}

@end
