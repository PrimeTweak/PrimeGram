#import "SPKInstantsSettingsProvider.h"
#include <UIKit/UIKit.h>

#import "../../Shared/ActionButton/ActionButtonCore.h"
#import "../../Shared/ActionButton/SPKActionButtonConfiguration.h"
#import "../../Utils.h"
#import "../SPKPreferenceAvailability.h"
#import "../SPKSettingsViewController.h"
#import "../SPKToggleMenu.h"
#import "../SPKTopicSettingsSupport.h"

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
    SPKSetting *disableCreation = [SPKSetting switchCellWithTitle:@"Disable Instants creation"
                                                             icon:SPKSettingsIcon(@"instants")
                                                      defaultsKey:@"instants_disable_creation"];
    disableCreation.helpText = @"Blocks capture in the Instants camera. Turning this on reveals Hide + button.";
    disableCreation.searchKeywords = @"disable camera control";
    disableCreation.reloadsTableOnSwitchChange = YES;
    disableCreation.switchChangeHandler = ^(BOOL isOn) {
        SPKPreferenceSetObject(@(isOn), @"instants_disable_creation");
        [[NSNotificationCenter defaultCenter] postNotificationName:@"SPKQuickSnapCreationPrefChangedNotification" object:nil];
    };

    // Hiding the entry while capture still works would leave a camera with no way in.
    SPKSetting *hideEntry = [SPKSetting switchCellWithTitle:@"Hide + button"
                                                       icon:SPKSettingsIcon(@"instants")
                                                defaultsKey:@"instants_hide_inbox_entry"];
    hideEntry.helpText = @"Removes the + from the inbox.";
    hideEntry.searchKeywords = @"hide instants button inbox plus";
    hideEntry.hiddenProvider = ^BOOL {
        return ![SPKUtils getBoolPref:@"instants_disable_creation"];
    };
    hideEntry.requirementText = @"Turn on Disable Instants creation";

    SPKSetting *hideInInbox = [SPKSetting switchCellWithTitle:@"Hide Instants in inbox"
                                                         icon:SPKSettingsIcon(@"circle_off")
                                                  defaultsKey:@"instants_hide_in_inbox"];
    hideInInbox.helpText = @"Keeps the Instants stack out of your inbox, like Instagram's own setting. While on, Instants can't be opened.";
    hideInInbox.searchKeywords = @"inbox stack card hide instants";
    // Detaches a stack already mounted in the inbox now.
    hideInInbox.switchChangeHandler = ^(BOOL isOn) {
        SPKPreferenceSetObject(@(isOn), @"instants_hide_in_inbox");
        [[NSNotificationCenter defaultCenter] postNotificationName:@"SPKInstantsHideInInboxDidChangeNotification" object:nil];
    };

    SPKSetting *skipCamera = [SPKSetting switchCellWithTitle:@"Skip camera after viewing"
                                                        icon:SPKSettingsIcon(@"photo")
                                                 defaultsKey:@"instants_skip_camera_after_viewing"];
    skipCamera.helpText = @"Instagram opens its camera after you watch the last Instant you received. This skips it.";
    skipCamera.searchKeywords = @"skip camera after sending";

    // Same glyph the button itself wears: the global Menu icon choice.
    SPKSetting *cameraButton = [SPKSetting switchCellWithTitle:@"PrimeGram button on camera"
                                                          icon:SPKSettingsIcon(SPKActionButtonOpenMenuIconName())
                                                   defaultsKey:@"instants_camera_btn"];
    cameraButton.helpText = @"Adds a PrimeGram button to the Instants camera: send a photo from Photos, the Gallery or Files, browse what you saved, or open these settings.";
    cameraButton.searchKeywords = @"camera view button upload gallery";

    BOOL cameraControlAvailable = SPKPrefIsAvailable(@"instants_disable_camera_control");
    SPKSetting *ignoreCameraControl = [SPKSetting switchCellWithTitle:@"Ignore Camera Control"
                                                             subtitle:cameraControlAvailable ? @"" : @"Requires an iPhone with Camera Control"
                                                                 icon:SPKSettingsSystemIcon(@"button.vertical.right.press", SPKSettingsCellIconPointSize, UIImageSymbolWeightRegular)
                                                          defaultsKey:@"instants_disable_camera_control"];
    ignoreCameraControl.helpText = @"Stops the iPhone's Camera Control from opening the Instants camera.";
    ignoreCameraControl.searchKeywords = @"ignore camera button hardware";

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
        SPKTopicSection(@"Inbox", @[ disableCreation, hideEntry, hideInInbox ], nil),
        SPKTopicSection(@"Camera", @[ skipCamera, cameraButton, ignoreCameraControl ], nil),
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
