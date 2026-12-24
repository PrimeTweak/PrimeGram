#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@class SPKAutoSaveFilterConfig;

NS_ASSUME_NONNULL_BEGIN

#ifdef __cplusplus
extern "C" {
#endif

/// Whose Instants are saved. The list uses usernames, since an Instant only has that.
SPKAutoSaveFilterConfig *SPKInstantsAutoSaveFilterConfig(void);

BOOL SPKInstantsAutoSaveAllUsersMode(void);
NSString *SPKInstantsAutoSaveListTitle(void);
BOOL SPKInstantsAutoSaveAppliesToUsername(NSString *_Nullable username);
UIViewController *SPKInstantsAutoSaveListViewController(void);
/// The state shown in the settings.
NSString *SPKInstantsAutoSaveSettingsSummary(void);

#pragma mark - Current-user rule (action menu)

/// "Auto-Save @user", or nil when the username is unknown.
NSString *_Nullable SPKInstantsAutoSaveActionTitleForUsername(NSString *_Nullable username);
NSString *_Nullable SPKInstantsAutoSaveConfirmationTitleForUsername(NSString *_Nullable username);
NSString *_Nullable SPKInstantsAutoSaveConfirmationMessageForUsername(NSString *_Nullable username);

/// Adds or removes a username. NO when it cannot be used. Also gives the text of the message.
BOOL SPKInstantsToggleAutoSaveForUsername(NSString *_Nullable username,
                                          NSString *_Nullable *_Nullable notificationTitle,
                                          NSString *_Nullable *_Nullable notificationSubtitle);

/// Saves an Instant when it should be. `snapKey` tells it apart from the others.
void SPKInstantsAutoSaveConsiderSnap(id _Nullable snap, NSString *_Nullable username, NSString *_Nullable snapKey);
/// Forgets what was seen when the viewer closes.
void SPKInstantsAutoSaveViewerSessionDidEnd(void);

/// Checks the Instant on screen again.
void SPKInstantsAutoSaveConsiderCurrentSnapInView(UIView *_Nullable viewInHierarchy);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
