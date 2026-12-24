#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// The texts used to add a chat by its username.
@interface SPKDirectAddThreadPromptCopy : NSObject
@property (nonatomic, copy) NSString *promptTitle;
@property (nonatomic, copy) NSString *promptMessage;       // what can be added
@property (nonatomic, copy) NSString *confirmTitle;
@property (nonatomic, copy) NSString *errorTitle;
@property (nonatomic, copy) NSString *userNotFoundFormat;  // with the username
@property (nonatomic, copy) NSString *noThreadFormat;      // with the username
@property (nonatomic, copy) NSString *unresolvedUserText;  // the person has no number
@end

#ifdef __cplusplus
extern "C" {
#endif

/// Asks for a username, then for a confirmation. `completion` gets the chat.
void SPKDirectPresentAddThreadPrompt(UIViewController *host,
                                     SPKDirectAddThreadPromptCopy *copy,
                                     void (^completion)(NSDictionary *entry, NSString *username));

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
