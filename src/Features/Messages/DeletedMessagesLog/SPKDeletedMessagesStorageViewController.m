#import "SPKDeletedMessagesStorageViewController.h"

#import "../../../Settings/SPKTopicSettingsSupport.h"
#import "../../../Shared/UI/SPKDialog.h"
#import "../../../Utils.h"
#import "SPKDeletedMessagesModels.h"
#import "SPKDeletedMessagesStorage.h"

@interface SPKDeletedMessagesStorageViewController ()
@property (nonatomic, copy) NSString *ownerPK;
@end

@implementation SPKDeletedMessagesStorageViewController

static NSString *SPKDMStorageOwnerPK(void) {
    @try {
        for (UIWindow *window in UIApplication.sharedApplication.windows) {
            id session = nil;
            @try {
                session = [window valueForKey:@"userSession"];
            } @catch (__unused id e) {
            }
            id user = nil;
            @try {
                user = [session valueForKey:@"user"];
            } @catch (__unused id e) {
            }
            for (NSString *key in @[ @"pk", @"instagramUserID", @"instagramUserId", @"userID", @"userId" ]) {
                id value = nil;
                @try {
                    value = [user valueForKey:key];
                } @catch (__unused id e) {
                }
                if ([value isKindOfClass:NSString.class] && [value length])
                    return value;
                if ([value isKindOfClass:NSNumber.class])
                    return [value stringValue];
            }
        }
    } @catch (__unused id e) {
    }
    NSArray<NSString *> *owners = [SPKDeletedMessagesStorage allOwnerPKs];
    return owners.firstObject ?: @"anon";
}

- (instancetype)init {
    return [super initWithTitle:@"Storage" sections:@[]];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadRows) name:SPKDeletedMessagesDidChangeNotification object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadRows];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - Rows

- (SPKSetting *)countRowWithTitle:(NSString *)title icon:(NSString *)iconName count:(NSUInteger)count {
    return [SPKSetting valueCellWithTitle:title subtitle:[NSString stringWithFormat:@"%lu", (unsigned long)count] icon:SPKSettingsIcon(iconName)];
}

// How many messages of each kind the log has.
- (NSDictionary *)messagesSection {
    NSArray<SPKDeletedMessage *> *messages = [SPKDeletedMessagesStorage allMessagesForOwnerPK:self.ownerPK];
    NSUInteger text = 0, media = 0, voice = 0, other = 0;
    NSMutableSet<NSString *> *senders = [NSMutableSet set];
    for (SPKDeletedMessage *message in messages) {
        if (message.senderPk.length > 0)
            [senders addObject:message.senderPk];
        switch (message.kind) {
        case SPKDeletedMessageKindText:
            text++;
            break;
        case SPKDeletedMessageKindPhoto:
        case SPKDeletedMessageKindVideo:
        case SPKDeletedMessageKindGif:
        case SPKDeletedMessageKindSticker:
            media++;
            break;
        case SPKDeletedMessageKindVoice:
        case SPKDeletedMessageKindAudioShare:
            voice++;
            break;
        default:
            other++;
            break;
        }
    }
    NSMutableArray<SPKSetting *> *rows = [NSMutableArray arrayWithObjects:
                                                             [self countRowWithTitle:@"Text" icon:@"message" count:text],
                                                             [self countRowWithTitle:@"Photos and videos" icon:@"photo" count:media],
                                                             [self countRowWithTitle:@"Voice and audio" icon:@"voice" count:voice],
                                                             nil];
    if (other > 0)
        [rows addObject:[self countRowWithTitle:@"Other" icon:@"messages" count:other]];
    [rows addObject:[self countRowWithTitle:@"People" icon:@"users" count:senders.count]];
    return SPKTopicSection([NSString stringWithFormat:@"%lu message%@", (unsigned long)messages.count, messages.count == 1 ? @"" : @"s"], rows, nil);
}

// A size, with what deletes it.
- (SPKSetting *)spaceRowWithTitle:(NSString *)title icon:(NSString *)iconName bytes:(unsigned long long)bytes help:(NSString *)help action:(void (^)(void))action {
    SPKSetting *row = [SPKSetting buttonCellWithTitle:title subtitle:nil icon:SPKSettingsIcon(iconName) action:action];
    row.trailingIcon = SPKSettingsIcon(@"trash");
    row.helpText = help;
    row.accessoryTextProvider = ^NSString * {
        return [NSByteCountFormatter stringFromByteCount:(long long)bytes countStyle:NSByteCountFormatterCountStyleFile];
    };
    return row;
}

- (void)reloadRows {
    self.ownerPK = SPKDMStorageOwnerPK();
    __weak typeof(self) weakSelf = self;
    SPKSetting *media = [self spaceRowWithTitle:@"Saved media"
                                           icon:@"media"
                                          bytes:[SPKDeletedMessagesStorage mediaSizeBytesForOwnerPK:self.ownerPK]
                                           help:@"The photos, videos and sounds of the deleted messages. Without them, the messages stay in the log."
                                         action:^{
                                             [weakSelf confirmDeleteMedia];
                                         }];
    SPKSetting *recovery = [self spaceRowWithTitle:@"Recovery cache"
                                              icon:@"clock"
                                             bytes:[SPKDeletedMessagesStorage stagedMediaSizeBytesForOwnerPK:self.ownerPK]
                                              help:@"View-once and view-twice media, GIFs and stickers, kept before anyone deletes them so they can still be recovered. An export leaves them out until the message is deleted. Without them, a message deleted later may only keep its details."
                                            action:^{
                                                [weakSelf confirmDeleteRecoveryCache];
                                            }];

    SPKSetting *clear = [SPKSetting buttonCellWithTitle:@"Clear the log" subtitle:nil icon:SPKSettingsIcon(@"trash") action:^{
        [weakSelf confirmClearLog];
    }];
    clear.helpText = @"Deletes the messages of this account and their media. The recovery cache stays.";
    clear.tintColor = [SPKUtils SPKColor_InstagramDestructive];
    clear.iconTintColor = clear.tintColor;
    clear.userInfo = @{ @"hidesDisclosure" : @YES };

    [self replaceSections:@[
        [self messagesSection],
        SPKTopicSection(@"Space", @[ media, recovery, clear ], nil)
    ]];
}

#pragma mark - Actions

- (void)askTo:(NSString *)title message:(NSString *)message verb:(NSString *)verb then:(void (^)(void))action {
    [SPKDialog presentFromController:self
                               title:title
                             message:message
                             actions:@[
                                 [SPKDialogAction actionWithTitle:@"Cancel" style:SPKDialogActionStyleCancel handler:nil],
                                 [SPKDialogAction actionWithTitle:verb style:SPKDialogActionStyleDestructive handler:^{
                                     action();
                                     [self reloadRows];
                                 }]
                             ]];
}

- (void)confirmDeleteMedia {
    [self askTo:@"Delete saved media"
        message:@"The photos, videos and sounds are deleted. The messages stay in the log."
           verb:@"Delete"
           then:^{
               for (SPKDeletedMessage *message in [SPKDeletedMessagesStorage allMessagesForOwnerPK:self.ownerPK]) {
                   for (NSString *path in @[ message.mediaPath ?: @"", message.thumbnailPath ?: @"" ]) {
                       NSString *file = [SPKDeletedMessagesStorage absolutePathForRelativePath:path ownerPK:self.ownerPK];
                       if (path.length > 0 && file.length > 0)
                           [NSFileManager.defaultManager removeItemAtPath:file error:nil];
                   }
                   message.mediaPath = nil;
                   message.thumbnailPath = nil;
                   [SPKDeletedMessagesStorage saveMessage:message forOwnerPK:self.ownerPK];
               }
           }];
}

- (void)confirmClearLog {
    [self askTo:@"Clear the log"
        message:@"The messages of this account and their media are deleted."
           verb:@"Clear"
           then:^{
               [SPKDeletedMessagesStorage resetForOwnerPK:self.ownerPK];
           }];
}

- (void)confirmDeleteRecoveryCache {
    [self askTo:@"Delete the recovery cache"
        message:@"The media kept in case a message is deleted is removed. The log stays as it is."
           verb:@"Delete"
           then:^{
               [SPKDeletedMessagesStorage clearStagedMediaForOwnerPK:self.ownerPK];
           }];
}

@end
