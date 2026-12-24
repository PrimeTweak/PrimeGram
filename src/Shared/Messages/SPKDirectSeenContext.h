#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SPKDirectThreadContext : NSObject
@property (nonatomic, copy, nullable) NSString *threadId;
@property (nonatomic, copy, nullable) NSString *threadName;
@property (nonatomic, assign) BOOL isGroup;
@property (nonatomic, copy) NSArray<NSDictionary *> *users;
@property (nonatomic, copy, nullable) NSString *groupPhotoUrl;
@end

#ifdef __cplusplus
extern "C" {
#endif

SPKDirectThreadContext *_Nullable SPKDirectThreadContextFromSource(id _Nullable source);
SPKDirectThreadContext *_Nullable SPKDirectThreadContextFromInboxViewModel(id _Nullable viewModel);
NSDictionary *_Nullable SPKDirectThreadEntryFromContext(SPKDirectThreadContext *_Nullable context);

/// The name of a chat: its title, else its people, else nil.
NSString *_Nullable SPKDirectDisplayNameForThreadEntry(NSDictionary *_Nullable entry);

/// "@username", or the title of a group.
NSString *_Nullable SPKDirectHandleNameForThreadEntry(NSDictionary *_Nullable entry);
NSString *_Nullable SPKDirectHandleNameForThreadContext(SPKDirectThreadContext *_Nullable context);
NSString *_Nullable SPKDirectDisplayNameForThreadContext(SPKDirectThreadContext *_Nullable context);

/// Opens the profile of the person. Nothing for a group.
void SPKDirectOpenProfileForThreadEntry(NSDictionary *_Nullable entry);

/// "4 participants", the account included. nil for a chat between two.
NSString *_Nullable SPKDirectParticipantSubtitleForThreadEntry(NSDictionary *_Nullable entry);

void SPKDirectSetActiveThreadContext(SPKDirectThreadContext *_Nullable context);
SPKDirectThreadContext *_Nullable SPKDirectActiveThreadContext(void);

NSArray<NSDictionary *> *SPKDirectManualSeenThreadList(BOOL manualSeenEnabled);
void SPKDirectSetManualSeenThreadList(NSArray<NSDictionary *> *threads, BOOL manualSeenEnabled);
BOOL SPKDirectManualSeenListContainsThreadId(NSString *_Nullable threadId, BOOL manualSeenEnabled);
void SPKDirectAddOrUpdateManualSeenThreadEntry(NSDictionary *entry, BOOL manualSeenEnabled);
void SPKDirectRemoveManualSeenThreadId(NSString *threadId, BOOL manualSeenEnabled);
NSString *SPKDirectManualSeenListTitle(BOOL manualSeenEnabled);
NSUInteger SPKDirectManualSeenThreadCount(BOOL manualSeenEnabled);
UIViewController *SPKDirectManualSeenListViewController(void);
NSDictionary *_Nullable SPKDirectManualSeenThreadEntryForUserPK(NSString *_Nullable pk, BOOL manualSeenEnabled);

BOOL SPKDirectManualSeenAppliesToSource(id _Nullable source);
BOOL SPKDirectShouldShowSeenButtonForSource(id _Nullable source);
NSString *_Nullable SPKDirectCurrentThreadRuleActionTitle(SPKDirectThreadContext *_Nullable context);
BOOL SPKDirectToggleCurrentThreadRule(SPKDirectThreadContext *_Nullable context, NSString *_Nullable *_Nullable notificationTitle, NSString *_Nullable *_Nullable notificationSubtitle);


#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
