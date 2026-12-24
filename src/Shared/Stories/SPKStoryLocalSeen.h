#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

#ifdef __cplusplus
extern "C" {
#endif

/// YES when both options are on.
BOOL SPKStoryLocalSeenEnabled(void);

/// Marks a story as seen on this phone only.
void SPKStoryLocalSeenMarkItem(id _Nullable sectionController, id _Nullable item);

/// Its author now knows it was seen, so it stays seen.
void SPKStoryLocalSeenNoteItemSent(id _Nullable sectionController, id _Nullable item);

/// How many people are in the list.
NSUInteger SPKStoryLocalSeenUserCount(void);

/// The list of these people. Removing one makes the stories unseen again.
UIViewController *SPKStoryLocalSeenListViewController(void);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
