#import "SPKInstantsSettingsProvider.h"
#include <UIKit/UIKit.h>

#import "../../Shared/ActionButton/ActionButtonCore.h"
#import "../../Shared/ActionButton/SPKActionButtonConfiguration.h"
#import "../../Utils.h"
#import "../SPKPreferenceAvailability.h"
#import "../SPKSettingsViewController.h"
#import "../SPKTopicSettingsSupport.h"
#import "SPKInstantsPicture.h"

static NSString *const kSPKInstantsActionButtonEnabledKey = @"instants_action_btn";

static NSArray *SPKInstantsSettingsSections(void);

@interface SPKInstantsSettingsViewController : SPKSettingsViewController
@end

@implementation SPKInstantsSettingsViewController
- (instancetype)init {
    return [super initWithTitle:@"Instants" sections:SPKInstantsSettingsSections()];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self replaceSections:SPKInstantsSettingsSections()];
}
@end

static SPKSetting *SPKInstantsCreationSetting(void) {
    // Can only be hidden while the camera is off too, or the camera could no longer be reached.
    SPKSetting *plusButton = SPKVisibleSwitchSetting(@"+ button", @"plus", @"instants_hide_inbox_entry", @"hide instants button inbox plus");
    plusButton.helpText = @"Shows the + button of Instants in the inbox.";
    plusButton.hiddenProvider = ^BOOL {
        return ![SPKUtils getBoolPref:@"instants_disable_creation"];
    };
    plusButton.requirementText = @"Turn off Instants creation";

    SPKSetting *creation = SPKVisibleSwitchSetting(@"Instants creation", @"instants", @"instants_disable_creation", @"disable instants creation camera control");
    creation.helpText = @"Lets you take an Instant with the camera.";
    creation.action = ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:@"SPKQuickSnapCreationPrefChangedNotification" object:nil];
    };
    SPKSettingApplyState(creation, @"The camera works", @"The camera is blocked");
    return SPKSettingApplyPanel(creation, @[ plusButton ], NO, ^NSArray * {
        return @[ SPKTopicSection(@"", @[ plusButton ], nil) ];
    });
}

static NSArray *SPKInstantsSettingsSections(void) {
    SPKInstantsPictureRows *shown = [SPKInstantsPictureRows new];
    shown.inInbox = SPKVisibleSwitchSetting(@"Instants in inbox", @"messages", @"instants_hide_in_inbox", @"hide instants in inbox stack card");
    shown.inInbox.helpText = @"Shows the Instants you receive in the inbox, where you open them.";
    // Removes the Instants already on screen.
    shown.inInbox.action = ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:@"SPKInstantsHideInInboxDidChangeNotification" object:nil];
    };

    SPKSetting *skipCamera = SPKSwitchSetting(@"Skip camera after viewing", @"camera", @"instants_skip_camera_after_viewing");
    skipCamera.helpText = @"Skips the camera Instagram opens after the last Instant.";
    skipCamera.searchKeywords = @"skip camera after sending";
    SPKSettingApplyState(skipCamera, @"The camera does not open", @"The camera opens after the last one");

    // The icon chosen under Menu icon.
    shown.cameraButton = [SPKSetting switchCellWithTitle:@"PrimeGram button"
                                                    icon:SPKSettingsIcon(SPKActionButtonOpenMenuIconName())
                                             defaultsKey:@"instants_camera_btn"];
    shown.cameraButton.helpText = @"Adds a button to send an Instant from Photos, PrimeGram's Gallery or Files.";
    shown.cameraButton.searchKeywords = @"primegram button on camera view upload gallery";

    BOOL cameraControlAvailable = SPKPrefIsAvailable(@"instants_disable_camera_control");
    SPKSetting *cameraControl = [SPKSetting switchCellWithTitle:@"Camera Control"
                                                       subtitle:cameraControlAvailable ? @"" : @"Requires an iPhone with Camera Control"
                                                           icon:SPKSettingsSystemIcon(@"button.vertical.right.press", SPKSettingsCellIconPointSize, UIImageSymbolWeightRegular)
                                                    defaultsKey:@"instants_disable_camera_control"];
    cameraControl.invertsSwitchValue = YES;
    cameraControl.helpText = @"Takes an Instant with the camera button of the iPhone.";
    if (cameraControlAvailable)
        SPKSettingApplyState(cameraControl, @"The button takes an Instant", @"The button does nothing here");
    cameraControl.searchKeywords = @"ignore disable camera control button hardware";

    shown.actionButton = SPKActionButtonSwitchSetting(kSPKInstantsActionButtonEnabledKey);

    SPKSetting *video = SPKSwitchSetting(@"Video Instant", @"video", @"instants_confirm_capture");
    video.helpText = @"Asks before sending a video Instant. Photos are sent right away, and Camera Control stops working.";
    // The camera follows right away.
    video.action = ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:@"SPKQuickSnapCreationPrefChangedNotification" object:nil];
    };
    SPKSetting *confirmations = SPKConfirmationsSetting(@[ SPKSwitchSetting(@"Reactions", @"reactions", @"instants_confirm_reaction"), video ]);

    return @[
        SPKTopicPictureSection(@[ shown.inInbox, shown.cameraButton, shown.actionButton ], @[],
                               ^SPKSettingsPictureView * {
                                   return [[SPKInstantsPicture alloc] initWithRows:shown];
                               }),
        SPKTopicSection(@"Camera", @[ SPKInstantsCreationSetting(), skipCamera, cameraControl ], nil),
        SPKTopicSection(@"", @[ SPKActionButtonRowSetting(SPKActionButtonSourceInstants), confirmations ], nil),
    ];
}

@implementation SPKInstantsSettingsProvider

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
