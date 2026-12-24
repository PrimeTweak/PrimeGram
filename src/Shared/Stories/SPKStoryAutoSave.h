#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@class SPKStoryContext, SPKAutoSaveFilterConfig;

NS_ASSUME_NONNULL_BEGIN

#ifdef __cplusplus
extern "C" {
#endif

/// Whose stories are saved.
SPKAutoSaveFilterConfig *SPKStoryAutoSaveFilterConfig(void);

/// YES when everyone is saved except the list, NO when only the list is.
BOOL SPKStoryAutoSaveAllUsersMode(void);
/// "Excluded Users" or "Selected Users".
NSString *SPKStoryAutoSaveListTitle(void);

/// The list of this mode. Each mode has its own.
NSArray<NSDictionary *> *SPKStoryAutoSaveUserList(void);
BOOL SPKStoryAutoSaveListContainsUser(NSString *_Nullable pk);
/// The final answer for one person.
BOOL SPKStoryAutoSaveAppliesToUser(NSString *_Nullable pk);
void SPKStoryToggleAutoSaveForPK(NSString *pk, NSString *_Nullable username, NSString *_Nullable fullName, NSString *_Nullable profilePicUrl);
UIViewController *SPKStoryAutoSaveListViewController(void);
/// "Off", "All Users" or "3 Selected".
NSString *SPKStoryAutoSaveSettingsSummary(void);

/// The text of the action for the person on screen, or nil.
BOOL SPKStoryAutoSaveAppliesToCurrentUser(SPKStoryContext *_Nullable context);
NSString *_Nullable SPKStoryAutoSaveCurrentUserActionTitle(SPKStoryContext *_Nullable context);
NSString *_Nullable SPKStoryAutoSaveCurrentUserConfirmationTitle(SPKStoryContext *_Nullable context);
NSString *_Nullable SPKStoryAutoSaveCurrentUserConfirmationMessage(SPKStoryContext *_Nullable context);
BOOL SPKStoryToggleAutoSaveCurrentUser(SPKStoryContext *_Nullable context, NSString *_Nullable *_Nullable notificationTitle, NSString *_Nullable *_Nullable notificationSubtitle);

/// Saves the story on screen when it should be, once.
void SPKStoryAutoSaveConsiderOverlay(UIView *_Nullable overlayView);
/// Forgets what was seen when the viewer closes.
void SPKStoryAutoSaveViewerSessionDidEnd(void);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
