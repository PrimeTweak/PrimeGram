#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// The round picture of a person or a group, or an icon until it is loaded. A tap on the icon
// tries again.
@interface SPKAvatarView : UIView

- (void)configureWithPK:(nullable NSString *)pk
              urlString:(nullable NSString *)urlString;

- (void)configureWithPK:(nullable NSString *)pk
              urlString:(nullable NSString *)urlString
                isGroup:(BOOL)isGroup;

- (void)prepareForReuse;

@end

NS_ASSUME_NONNULL_END
