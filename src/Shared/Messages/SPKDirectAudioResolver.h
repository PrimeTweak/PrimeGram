#import <UIKit/UIKit.h>

#import "../Audio/SPKAudioItem.h"

NS_ASSUME_NONNULL_BEGIN

/// Finds the sound of a voice message and who sent it, starting from any object of the chat.

/// Who sent it, when it can be found.
FOUNDATION_EXPORT NSString *_Nullable SPKDirectAudioResolvedUsername(id _Nullable object);

NS_ASSUME_NONNULL_END
