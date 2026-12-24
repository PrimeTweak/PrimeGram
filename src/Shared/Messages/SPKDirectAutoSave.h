#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@class SPKAutoSaveFilterConfig, SPKDirectThreadContext;

NS_ASSUME_NONNULL_BEGIN

#ifdef __cplusplus
extern "C" {
#endif

/// The chats whose photos are saved. These lists have nothing to do with the "seen" ones.
SPKAutoSaveFilterConfig *SPKDirectAutoSaveFilterConfig(void);

BOOL SPKDirectAutoSaveAllChatsMode(void);
NSString *SPKDirectAutoSaveListTitle(void);
BOOL SPKDirectAutoSaveAppliesToThread(NSString *_Nullable threadId);
UIViewController *SPKDirectAutoSaveListViewController(void);
/// The state shown in the settings.
NSString *SPKDirectAutoSaveSettingsSummary(void);

/// Saves the photo on screen when it should be, once.
void SPKDirectAutoSaveConsiderController(UIViewController *_Nullable controller);
/// Forgets what was seen when the viewer closes.
void SPKDirectAutoSaveViewerSessionDidEnd(void);

/// For the menu of the viewer.
BOOL SPKDirectAutoSaveAppliesToCurrentThread(SPKDirectThreadContext *_Nullable context);
NSString *_Nullable SPKDirectAutoSaveCurrentThreadActionTitle(SPKDirectThreadContext *_Nullable context);
NSString *_Nullable SPKDirectAutoSaveCurrentThreadConfirmationTitle(SPKDirectThreadContext *_Nullable context);
NSString *_Nullable SPKDirectAutoSaveCurrentThreadConfirmationMessage(SPKDirectThreadContext *_Nullable context);
BOOL SPKDirectToggleAutoSaveCurrentThread(SPKDirectThreadContext *_Nullable context,
                                          NSString *_Nullable *_Nullable notificationTitle,
                                          NSString *_Nullable *_Nullable notificationSubtitle);

/// Asks, changes the choice for this chat, and says so. Used by both menus.
void SPKDirectPresentAutoSaveThreadRuleToggle(SPKDirectThreadContext *_Nullable context);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
