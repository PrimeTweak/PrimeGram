#import "SPKDeletedMessagesModels.h"
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

extern NSString *const SPKDeletedMessageBubbleCellReuseID;

@class SPKDeletedMessageBubbleCell;

@protocol SPKDeletedMessageBubbleCellDelegate <NSObject>
// A tap opens the photo, video or voice message.
- (void)bubbleCell:(SPKDeletedMessageBubbleCell *)cell didTapMediaForMessage:(SPKDeletedMessage *)message;
@end

// A deleted message: its text, picture, sound or link, with the time it was deleted.
@interface SPKDeletedMessageBubbleCell : UITableViewCell

@property (nonatomic, weak) id<SPKDeletedMessageBubbleCellDelegate> delegate;

- (void)configureWithMessage:(SPKDeletedMessage *)message
                   thumbnail:(nullable UIImage *)thumbnail
            mediaUnavailable:(BOOL)mediaUnavailable
                    outgoing:(BOOL)outgoing;

// The name and picture above the message, in a group. nil hides them.
- (void)applySenderName:(nullable NSString *)name
               senderPk:(nullable NSString *)senderPk
              avatarURL:(nullable NSString *)avatarURL;

// Shows a picture that arrived later, if the row still shows the same message.
- (void)applyLoadedThumbnail:(UIImage *)thumbnail forMessageId:(NSString *)messageId;

- (UITargetedPreview *)contextMenuTargetedPreview;

@property (nonatomic, copy, readonly, nullable) NSString *messageId;

@end

NS_ASSUME_NONNULL_END
