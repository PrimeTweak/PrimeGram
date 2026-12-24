#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@class SPKDirectThreadContext;

NS_ASSUME_NONNULL_BEGIN

/// "Activity notifications": a message when chosen people come online, leave, type or read a
/// message. The list belongs to the current account.

#ifdef __cplusplus
extern "C" {
#endif

BOOL SPKPresenceNotificationsEnabled(void);
/// YES when this person is in the list.
BOOL SPKPresenceAppliesToUser(NSString *_Nullable pk);
NSUInteger SPKPresencePeopleCount(void);
/// "Off" or "3 people".
NSString *SPKPresenceSettingsSummary(void);
UIViewController *SPKPresenceListViewController(void);

/// Instagram repeats what it already knows after a launch or a return to the app. Marks that
/// moment, so nothing old is announced.
void SPKPresenceNoteStreamStarted(void);

/// Someone comes online or leaves. `shownBefore` is what Instagram showed until then, or nil.
void SPKPresenceHandleUpdate(NSString *_Nullable pk, BOOL isActive, NSNumber *_Nullable shownBefore);
/// Everyone typing right now: "pk", "threadId" and "sentDate", by chat and person.
void SPKPresenceHandleTyping(NSDictionary<NSString *, NSDictionary *> *typing);
/// The changes Instagram applies to the chats of one account.
void SPKPresenceHandleThreadUpdates(NSArray *updates, NSString *ownerPK);

/// The row of a chat's menu. nil for a group, or when the option is off.
NSString *_Nullable SPKPresenceChatActionTitle(SPKDirectThreadContext *_Nullable context);
BOOL SPKPresenceAppliesToChat(SPKDirectThreadContext *_Nullable context);
void SPKPresenceToggleChat(SPKDirectThreadContext *_Nullable context);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
