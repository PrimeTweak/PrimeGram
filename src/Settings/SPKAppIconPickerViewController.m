#import "../Shared/UI/SPKDialog.h"
#import "SPKAppIconPickerViewController.h"

#import <errno.h>

#import "../AssetUtils.h"
#import "../Shared/UI/SPKIGAlertPresenter.h"
#import "../Shared/UI/SPKNotificationCenter.h"
#import "../Utils.h"
#import "SPKAppIconCatalog.h"

@interface SPKAppIconPickerViewController ()
@property (nonatomic, copy) void (^onSelect)(NSString *identifier);

- (void)spk_setAlternateIconName:(NSString *)name
                         attempt:(NSInteger)attempt
                     maxAttempts:(NSInteger)maxAttempts
                      completion:(void (^)(NSError *error))completion;
@end

@implementation SPKAppIconPickerViewController

- (instancetype)initWithSelectedIdentifier:(NSString *)selectedIdentifier
                                  onSelect:(void (^)(NSString *identifier))onSelect {
    self = [super init];
    if (self) {
        self.selectedIdentifier = [selectedIdentifier copy] ?: @"";
        _onSelect = [onSelect copy];
        self.title = @"App icon";
    }
    return self;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    // The icon can have changed outside this page.
    self.selectedIdentifier = [SPKAppIconCatalog currentAppIconIdentifier];
    [self refreshSelectionHighlight];
}

#pragma mark - SPKIconPickerViewController

- (SPKIconPickerCellStyle)cellStyle {
    return SPKIconPickerCellStyleAppIcon;
}
- (NSInteger)columnCountForWidth:(CGFloat)width {
    return width >= 500.0 ? 4 : 3;
}

- (NSArray<SPKIconPickerSection *> *)buildSections {
    NSMutableArray<SPKIconPickerItem *> *items = [NSMutableArray array];
    for (SPKAppIconItem *icon in [SPKAppIconCatalog availableAppIcons]) {
        NSString *search = [NSString stringWithFormat:@"%@ %@ %@",
                                                      icon.identifier ?: @"", icon.displayName ?: @"", [icon.iconFiles componentsJoinedByString:@" "]];
        SPKIconPickerItem *item = [SPKIconPickerItem itemWithIdentifier:icon.identifier ?: @""
                                                                  title:icon.displayName
                                                             searchText:search];
        item.userInfo = icon;
        [items addObject:item];
    }
    return @[ [SPKIconPickerSection sectionWithTitle:nil items:items] ];
}

- (UIImage *)imageForItem:(SPKIconPickerItem *)item {
    SPKAppIconItem *icon = item.userInfo;
    return icon ? [SPKAppIconCatalog imageForAppIcon:icon] : nil;
}

- (void)didSelectItem:(SPKIconPickerItem *)item {
    SPKAppIconItem *appIcon = item.userInfo;
    NSString *identifier = item.identifier ?: @"";
    if (!appIcon)
        return;

    // Instagram may have reset the icon: picking the saved one again applies it.
    NSString *liveAlternate = UIApplication.sharedApplication.alternateIconName;
    BOOL liveMatches = appIcon.isPrimary ? liveAlternate.length == 0 : [identifier isEqualToString:liveAlternate];
    if ([identifier isEqualToString:self.selectedIdentifier] && liveMatches) {
        [self.navigationController popViewControllerAnimated:YES];
        return;
    }

    BOOL supportsAlternate = UIApplication.sharedApplication.supportsAlternateIcons;

    if (!supportsAlternate) {
        [SPKDialog presentFromController:self
                                                      title:@"App icons unavailable"
                                                    message:@"This device or app build does not allow alternate app icons."
                                                    actions:@[ [SPKDialogAction actionWithTitle:@"OK" style:SPKDialogActionStyleDefault handler:nil] ]];
        return;
    }

    NSString *alternateIconName = appIcon.isPrimary ? nil : identifier;
    __weak typeof(self) weakSelf = self;
    [self spk_setAlternateIconName:alternateIconName
                           attempt:1
                       maxAttempts:4
                        completion:^(NSError *error) {
                            __strong typeof(weakSelf) self = weakSelf;
                            if (!self)
                                return;

                            if (error) {
                                [SPKDialog presentFromController:self
                                                                              title:@"Changing app icon failed"
                                                                            message:error.localizedDescription ?: @"Unable to change the app icon."
                                                                            actions:@[ [SPKDialogAction actionWithTitle:@"OK" style:SPKDialogActionStyleDefault handler:nil] ]];
                                return;
                            }

                            self.selectedIdentifier = identifier;
                            [SPKAppIconCatalog setStoredSelectedIdentifier:identifier];
                            if (self.onSelect)
                                self.onSelect(identifier);
                            [self refreshSelectionHighlight];
                            SPKNotify(@"settings_app_icon", @"App icon changed", appIcon.displayName, @"circle_check_filled", SPKNotificationToneForIconResource(@"circle_check_filled"));
                            [self.navigationController popViewControllerAnimated:YES];
                        }];
}

// iOS often refuses the first change on a sideloaded app, so it is tried again after a short
// wait. `completion` runs once, with the final result.
- (void)spk_setAlternateIconName:(NSString *)name
                         attempt:(NSInteger)attempt
                     maxAttempts:(NSInteger)maxAttempts
                      completion:(void (^)(NSError *error))completion {
    __weak typeof(self) weakSelf = self;
    [SPKAppIconCatalog setSystemAlternateIconName:name
                                       completion:^(NSError *error) {
                                            BOOL isEAGAIN = error && [error.domain isEqualToString:NSPOSIXErrorDomain] && error.code == EAGAIN;

                                            if (isEAGAIN && attempt < maxAttempts) {
                                                NSTimeInterval delay = 0.4 * (NSTimeInterval)attempt; // 0.4s, 0.8s, 1.2s
                                                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)),
                                                               dispatch_get_main_queue(), ^{
                                                                   __strong typeof(weakSelf) self = weakSelf;
                                                                   if (!self)
                                                                       return;
                                                                   [self spk_setAlternateIconName:name attempt:attempt + 1 maxAttempts:maxAttempts completion:completion];
                                                               });
                                                return;
                                            }

                                            dispatch_async(dispatch_get_main_queue(), ^{
                                                if (completion)
                                                    completion(error);
                                            });
                                        }];
}

@end
