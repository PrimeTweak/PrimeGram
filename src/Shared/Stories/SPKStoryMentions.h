// The people mentioned in a story, each one once. The button, its number and the sheet all use
// this list.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SPKStoryMention : NSObject
@property (nonatomic, copy, readonly, nullable) NSString *pk;
@property (nonatomic, strong, readonly) id userObject;
@property (nonatomic, copy, readonly, nullable) NSString *username;
@property (nonatomic, copy, readonly, nullable) NSString *fullName;
@property (nonatomic, strong, readonly, nullable) NSURL *profilePictureURL;
@end

#ifdef __cplusplus
extern "C" {
#endif

/// In the order they appear, without the author. Remembered for each story.
NSArray<SPKStoryMention *> *SPKStoryMentionsForOverlay(UIView *_Nullable overlayView);

/// Only how many.
NSUInteger SPKStoryMentionCountForOverlay(UIView *_Nullable overlayView);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
