// Saves messages as they arrive, so their content is known if they are unsent later. Called by
// KeepDeletedMessages.x, only when the log is on.

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

#ifdef __cplusplus
extern "C" {
#endif

void spkDMCaptureNoteInsert(id _Nullable message,
                            NSString *_Nullable ownerPk,
                            NSString *_Nullable threadId,
                            BOOL persistCandidate);

// These messages were unsent: moves them to the log. The ones that cannot be found yet are
// looked for again later.
void spkDMCaptureNoteRemoveKeys(NSArray *_Nullable keys,
                                id _Nullable applicator,
                                NSString *_Nullable ownerPk,
                                NSString *_Nullable threadId);

void spkDMCaptureRetryPendingRemovals(id _Nullable applicator,
                                      NSString *_Nullable ownerPk);

// Finds the name of a group and writes it on its messages. Once per chat.
void spkDMCaptureResolveThreadMeta(id _Nullable applicator,
                                   NSString *_Nullable threadId,
                                   NSString *_Nullable ownerPk);

NSArray<NSDictionary *> *spkDMCapturePreviewMetadataForKeys(NSArray *_Nullable keys,
                                                            id _Nullable applicator,
                                                            NSString *_Nullable ownerPk,
                                                            NSString *_Nullable threadId);

// Someone removed a reaction: saves it, and returns who it was for the banner. nil when nothing
// was saved.
NSDictionary *_Nullable spkDMCaptureNoteReactionUnsend(id _Nullable reaction,
                                                       NSString *_Nullable reactorPk,
                                                       id _Nullable targetMessage,
                                                       NSString *_Nullable targetMessageId,
                                                       id _Nullable applicator,
                                                       NSString *_Nullable ownerPk,
                                                       NSString *_Nullable threadId);

// A line of the message that had the reaction, when the log is off.
NSString *_Nullable spkDMCaptureReactionTargetPreview(NSString *_Nullable messageId,
                                                      id _Nullable applicator,
                                                      NSString *_Nullable threadId);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
