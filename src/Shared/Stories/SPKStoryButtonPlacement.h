#import <UIKit/UIKit.h>

#ifdef __cplusplus
extern "C" {
#endif

/// The tags of the buttons PrimeGram adds to a story.
extern NSInteger const SPKStoryActionButtonTag;
extern NSInteger const SPKStorySeenButtonTag;
extern NSInteger const SPKStoryMentionsButtonTag;

CGRect SPKStoryFloatingButtonFrame(UIView *overlayView, CGFloat size);
/// YES while the story has this button.
BOOL SPKStoryShowsButton(UIView *overlayView, NSInteger tag);

#ifdef __cplusplus
}
#endif
