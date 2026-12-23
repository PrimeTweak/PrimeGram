#import "SPKInstantsSettingsProvider.h"
#include <UIKit/UIKit.h>

#import "../../Shared/ActionButton/ActionButtonCore.h"
#import "../../Shared/ActionButton/SPKActionButtonConfiguration.h"
#import "../../Utils.h"
#import "../SPKPreferenceAvailability.h"
#import "../SPKSettingsViewController.h"
#import "../SPKToggleMenu.h"
#import "../SPKTopicSettingsSupport.h"
#import "SPKInstantsPicture.h"

static NSString *const kSPKInstantsActionButtonEnabledKey = @"instants_action_btn";

static NSArray *SPKInstantsSettingsSections(void);

@interface SPKInstantsSettingsViewController : SPKSettingsViewController
@end

@implementation SPKInstantsSettingsViewController
- (instancetype)init {
    return [super initWithTitle:@"Instants" sections:SPKInstantsSettingsSections() reduceMargin:NO];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self replaceSections:SPKInstantsSettingsSections()];
}
@end

static NSArray *SPKInstantsSettingsSections(void) {
    SPKSetting *creation = SPKVisibleSwitchSetting(@"Instants creation", @"instants", @"instants_disable_creation", @"disable instants creation camera control");
    creation.helpText = @"Off blocks capture in the Instants camera, and reveals + button.";
    creation.reloadsTableOnSwitchChange = YES;
    creation.action = ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:@"SPKQuickSnapCreationPrefChangedNotification" object:nil];
    };

    // Hiding the entry while capture still works would leave a camera with no way in.
    SPKSetting *plusButton = SPKVisibleSwitchSetting(@"+ button", @"plus", @"instants_hide_inbox_entry", @"hide instants button inbox plus");
    plusButton.helpText = @"Off removes the + from the inbox.";
    plusButton.hiddenProvider = ^BOOL {
        return ![SPKUtils getBoolPref:@"instants_disable_creation"];
    };
    plusButton.requirementText = @"Turn off Instants creation";

    SPKInstantsPictureRows *shown = [SPKInstantsPictureRows new];
    shown.inInbox = SPKVisibleSwitchSetting(@"Instants in inbox", @"messages", @"instants_hide_in_inbox", @"hide instants in inbox stack card");
    shown.inInbox.helpText = @"Off keeps the Instants stack out of your inbox, like Instagram's own setting. Instants can't be opened then.";
    // Detaches a stack already mounted in the inbox now.
    shown.inInbox.action = ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:@"SPKInstantsHideInInboxDidChangeNotification" object:nil];
    };

    SPKSetting *skipCamera = [SPKSetting switchCellWithTitle:@"Skip camera after viewing"
                                                        icon:SPKSettingsIcon(@"photo")
                                                 defaultsKey:@"instants_skip_camera_after_viewing"];
    skipCamera.helpText = @"Instagram opens its camera after you watch the last Instant you received. This skips it.";
    skipCamera.searchKeywords = @"skip camera after sending";

    // Same glyph the button itself wears: the global Menu icon choice.
    shown.cameraButton = [SPKSetting switchCellWithTitle:@"PrimeGram button"
                                                    icon:SPKSettingsIcon(SPKActionButtonOpenMenuIconName())
                                             defaultsKey:@"instants_camera_btn"];
    shown.cameraButton.helpText = @"Adds a PrimeGram button to the Instants camera: send a photo from Photos, the Gallery or Files, browse what you saved, or open these settings.";
    shown.cameraButton.searchKeywords = @"primegram button on camera view upload gallery";

    BOOL cameraControlAvailable = SPKPrefIsAvailable(@"instants_disable_camera_control");
    SPKSetting *cameraControl = [SPKSetting switchCellWithTitle:@"Camera Control"
                                                       subtitle:cameraControlAvailable ? @"" : @"Requires an iPhone with Camera Control"
                                                           icon:SPKSettingsSystemIcon(@"button.vertical.right.press", SPKSettingsCellIconPointSize, UIImageSymbolWeightRegular)
                                                    defaultsKey:@"instants_disable_camera_control"];
    cameraControl.invertsSwitchValue = YES;
    cameraControl.helpText = @"Off stops the iPhone's Camera Control from opening the Instants camera.";
    cameraControl.searchKeywords = @"ignore disable camera control button hardware";

    shown.actionButton = SPKActionButtonPictureSetting(kSPKInstantsActionButtonEnabledKey);
    SPKSetting *actionButton = SPKActionButtonRowSetting(kSPKInstantsActionButtonEnabledKey, @[
        [SPKSetting switchCellWithTitle:@"Show action button"
                                   icon:SPKSettingsIcon(@"action")
                            defaultsKey:kSPKInstantsActionButtonEnabledKey],
        SPKActionButtonDefaultActionNavigationSetting(SPKActionButtonSourceInstants),
        SPKActionButtonConfigurationNavigationSetting(SPKActionButtonSourceInstants, @"Instants", SPKActionButtonSupportedActionsForSource(SPKActionButtonSourceInstants), SPKActionButtonDefaultSectionsForSource(SPKActionButtonSourceInstants)),
    ]);

    SPKToggleMenuItem *video = [SPKToggleMenuItem itemWithTitle:@"Video Instant"
                                                       iconName:@"instants_burst"
                                                    defaultsKey:@"instants_confirm_capture"];
    // The camera re-reads its hardware button state live.
    video.changeHandler = ^(BOOL isOn) {
        [[NSNotificationCenter defaultCenter] postNotificationName:@"SPKQuickSnapCreationPrefChangedNotification" object:nil];
    };
    SPKSetting *confirmations = SPKToggleMenuRowSetting(@"Confirmations", @"circle_check", @[
        [SPKToggleMenuItem itemWithTitle:@"Reaction"
                                iconName:@"reactions"
                             defaultsKey:@"instants_confirm_reaction"],
        video,
    ]);
    confirmations.helpText = @"Video Instant asks before a recorded video Instant is sent; photo Instants are not covered.";

    return @[
        SPKTopicPictureSection(@[ shown.inInbox, shown.cameraButton ], @[],
                               ^SPKSettingsPictureView * {
                                   return [[SPKInstantsPicture alloc] initWithRows:shown];
                               }),
        SPKTopicSection(@"Camera", @[ creation, plusButton, skipCamera, cameraControl ], nil),
        SPKTopicSection(@"", @[ actionButton, confirmations ], nil),
    ];
}

@implementation SPKInstantsSettingsProvider

+ (UIViewController *)makeSettingsViewController {
    return [[SPKInstantsSettingsViewController alloc] init];
}

+ (SPKSetting *)rootSetting {
    SPKSetting *setting = [SPKSetting navigationCellWithTitle:@"Instants"
                                                     subtitle:nil
                                                         icon:SPKSettingsIcon(@"instants")
                                               viewController:[[SPKInstantsSettingsViewController alloc] init]];
    setting.searchKeywords = @"instants quick snap camera";
    setting.searchSectionsProvider = ^NSArray * {
        return SPKInstantsSettingsSections();
    };
    return SPKSettingApplyIconTint(setting, [SPKUtils SPKColor_InstagramPrimaryText]);
}

@end
