#import "SPKDeletedMessagesModels.h"
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

extern NSNotificationName const SPKDeletedMessagesDidChangeNotification;

// Saves the deleted messages of each account, with their photos and videos, in the app's
// documents.
@interface SPKDeletedMessagesStorage : NSObject

#pragma mark - Read

+ (NSArray<SPKDeletedMessage *> *)allMessagesForOwnerPK:(NSString *)ownerPK;
+ (NSArray<NSString *> *)allOwnerPKs;

// One entry per group, and one per person for the other chats. A chat is a group when it says
// so, or when two other people wrote in it.
+ (NSArray<SPKDeletedMessageGroup *> *)groupedForOwnerPK:(NSString *)ownerPK;
+ (NSArray<SPKDeletedMessage *> *)messagesForSenderPK:(NSString *)senderPK
                                              ownerPK:(NSString *)ownerPK;

// Every message of a chat, sent ones included, the oldest first.
+ (NSArray<SPKDeletedMessage *> *)messagesForThreadId:(NSString *)threadId
                                              ownerPK:(NSString *)ownerPK;

// The messages of one person, or nil.
+ (nullable SPKDeletedMessageGroup *)groupForSenderPK:(NSString *)senderPK
                                              ownerPK:(NSString *)ownerPK;

// The messages of one chat, or nil.
+ (nullable SPKDeletedMessageGroup *)groupForThreadId:(NSString *)threadId
                                              ownerPK:(NSString *)ownerPK;

#pragma mark - Write

// Adds a message, or replaces it. The latest comes first.
+ (BOOL)saveMessage:(SPKDeletedMessage *)message forOwnerPK:(NSString *)ownerPK;

// Saves several at once.
+ (BOOL)saveMessages:(NSArray<SPKDeletedMessage *> *)messages forOwnerPK:(NSString *)ownerPK;

// Removes a message and its files.
+ (void)deleteMessageId:(NSString *)messageId forOwnerPK:(NSString *)ownerPK;

// Writes the name of a group on its messages. YES when something changed.
+ (BOOL)backfillThreadTitle:(nullable NSString *)title
                    isGroup:(BOOL)isGroup
                   photoURL:(nullable NSString *)photoURL
                forThreadId:(NSString *)threadId
                    ownerPK:(NSString *)ownerPK;

+ (BOOL)isSenderBlocked:(NSString *)senderPK ownerPK:(NSString *)ownerPK;
+ (void)setSenderPinned:(BOOL)pinned senderPK:(NSString *)senderPK ownerPK:(NSString *)ownerPK;
+ (void)setSenderBlocked:(BOOL)blocked senderPK:(NSString *)senderPK ownerPK:(NSString *)ownerPK;

// Removes the messages of one person.
+ (void)deleteMessagesForSenderPK:(NSString *)senderPK ownerPK:(NSString *)ownerPK;

// Removes the messages of one chat.
+ (void)deleteMessagesForThreadId:(NSString *)threadId ownerPK:(NSString *)ownerPK;

// Removes everything for one account.
+ (void)resetForOwnerPK:(NSString *)ownerPK;
+ (void)resetAll;

#pragma mark - Media paths

// The full path of a saved file.
+ (nullable NSString *)absolutePathForRelativePath:(nullable NSString *)relativePath
                                           ownerPK:(NSString *)ownerPK;

// A place for a new file.
+ (NSString *)reserveRelativeMediaPathForMessageId:(NSString *)messageId
                                         extension:(nullable NSString *)ext
                                           ownerPK:(NSString *)ownerPK;

// The space used by the files of an account.
+ (unsigned long long)mediaSizeBytesForOwnerPK:(NSString *)ownerPK;

#pragma mark - Pending reconciliation and media recovery cache

+ (BOOL)savePendingCandidateSnapshot:(NSDictionary *)snapshot forOwnerPK:(NSString *)ownerPK;
+ (nullable NSDictionary *)pendingCandidateSnapshotForMessageId:(NSString *)messageId ownerPK:(NSString *)ownerPK;
+ (BOOL)patchPendingCandidateForMessageId:(NSString *)messageId values:(NSDictionary *)values ownerPK:(NSString *)ownerPK;
+ (void)removePendingCandidateForMessageId:(NSString *)messageId ownerPK:(NSString *)ownerPK;
+ (BOOL)savePendingRemovalForMessageId:(NSString *)messageId
                              threadId:(nullable NSString *)threadId
                            mutationId:(nullable NSString *)mutationId
                               ownerPK:(NSString *)ownerPK;
+ (NSArray<NSDictionary *> *)pendingRemovalsForOwnerPK:(NSString *)ownerPK;
+ (void)removePendingRemovalForMessageId:(NSString *)messageId ownerPK:(NSString *)ownerPK;
+ (NSString *)reserveRelativeStagedMediaPathForMessageId:(NSString *)messageId
                                               extension:(nullable NSString *)ext
                                                 ownerPK:(NSString *)ownerPK
                                               thumbnail:(BOOL)thumbnail;
+ (nullable NSString *)absoluteStagedPathForRelativePath:(nullable NSString *)relativePath ownerPK:(NSString *)ownerPK;
+ (nullable NSString *)promoteStagedRelativePath:(nullable NSString *)relativePath
                                       messageId:(NSString *)messageId
                                         ownerPK:(NSString *)ownerPK
                                       thumbnail:(BOOL)thumbnail;
+ (unsigned long long)stagedMediaSizeBytesForOwnerPK:(NSString *)ownerPK;
+ (void)clearStagedMediaForOwnerPK:(NSString *)ownerPK;

+ (NSString *)storageRootPath;

/// Adds the content of a backup. Nothing is deleted. `ownerFilterPK` limits it to one account.
/// Returns how many were added, -1 on failure.
+ (NSInteger)mergeFromStorageDirectory:(NSString *)sourcePath
                         ownerFilterPK:(nullable NSString *)ownerFilterPK
                                 error:(NSError **)error;

@end

NS_ASSUME_NONNULL_END
