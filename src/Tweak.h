#import <Foundation/Foundation.h>

extern NSString *SPKVersionString;

// Shared by several features.
extern __weak id SPKPendingDirectVisualMessageToMarkSeen;
extern NSString *SPKForcedStorySeenMediaPK;
extern BOOL SPKForceMarkStoryAsSeen;
extern BOOL SPKForceStoryAutoAdvance;

NSString *SPKStoryMediaIdentifier(id media);
