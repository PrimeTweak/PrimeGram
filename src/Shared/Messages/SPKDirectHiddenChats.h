#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#import "SPKDirectSeenContext.h"

NS_ASSUME_NONNULL_BEGIN

/// Sent when a chat is hidden or shown, so the inbox follows.
FOUNDATION_EXPORT NSNotificationName const SPKDirectHiddenChatsDidChangeNotification;

/// When the chats hide again.
typedef NS_ENUM(NSInteger, SPKDirectHiddenChatsRevealReset) {
    SPKDirectHiddenChatsRevealResetLeavingInbox = 0,
    SPKDirectHiddenChatsRevealResetBackgrounded,
    SPKDirectHiddenChatsRevealResetNever,
};

#ifdef __cplusplus
extern "C" {
#endif

BOOL SPKDirectHiddenChatsEnabled(void);

/// The hidden chats, the latest first.
NSArray<NSDictionary *> *SPKDirectHiddenChatList(void);
NSUInteger SPKDirectHiddenChatCount(void);

/// YES when this chat is hidden. Its number can change, so the people are compared too.
BOOL SPKDirectHiddenChatListContainsThreadId(NSString *_Nullable threadId);
BOOL SPKDirectHiddenChatListContainsContext(SPKDirectThreadContext *_Nullable context);

/// YES when a hidden chat has exactly these people.
BOOL SPKDirectHiddenChatListContainsParticipants(NSArray<NSString *> *_Nullable userPKs, BOOL isGroup);

void SPKDirectHideThreadWithContext(SPKDirectThreadContext *context);
void SPKDirectUnhideThreadId(NSString *threadId);

/// YES when a notification about this chat or person must not show. One person only counts for
/// a chat between two.
BOOL SPKDirectHiddenChatsSuppressesNotification(NSString *_Nullable threadId, NSString *_Nullable userPK);

/// Mutes the hidden chats on Instagram, or gives the sound back to those muted here.
void SPKDirectHiddenChatsSyncNativeMute(BOOL mute);

/// YES while they are shown. Never saved.
BOOL SPKDirectHiddenChatsRevealed(void);
void SPKDirectSetHiddenChatsRevealed(BOOL revealed);
SPKDirectHiddenChatsRevealReset SPKDirectHiddenChatsRevealResetMode(void);

/// Called when the inbox closes, which can hide them again.
void SPKDirectHiddenChatsNoteLeftInbox(void);
void SPKDirectHiddenChatsNoteBackgrounded(void);

/// YES when the inbox must leave them out.
BOOL SPKDirectHiddenChatsShouldFilterInbox(void);

/// The text of the row, or nil.
NSString *_Nullable SPKDirectHiddenChatsMenuActionTitle(SPKDirectThreadContext *_Nullable context);
void SPKDirectHiddenChatsToggleThread(SPKDirectThreadContext *_Nullable context);

/// Asks for the lock, if there is one. NO when cancelled.
void SPKDirectHiddenChatsAuthenticate(UIViewController *_Nullable presenter, void (^completion)(BOOL granted));

UIViewController *SPKDirectHiddenChatsListViewController(void);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
