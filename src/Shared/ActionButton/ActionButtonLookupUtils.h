#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#ifdef __cplusplus
extern "C" {
#endif

id SPKObjectForSelector(id target, NSString *selectorName);
id SPKKVCObject(id target, NSString *key);
/// YES when `key` can be read on `target`. Asking first is much faster than failing.
BOOL SPKKVCKeyIsResolvable(id target, NSString *key);
NSArray *SPKArrayFromCollection(id collection);
NSURL *SPKURLFromValue(id value);
NSString *SPKStringFromValue(id value);
/// The post shown by a cell of the reels, or nil.
id SPKSundialCellMedia(id cell);
/// Instagram's object that runs a cell of the reels, or nil.
id SPKSundialSectionController(UIView *cell);

NSString *SPKUsernameFromMediaObject(id media);
NSString *SPKCaptionFromMediaObject(id media);
NSString *SPKSessionUsernameFromController(UIViewController *controller);

id SPKDirectCurrentMessageFromController(UIViewController *controller);
id SPKDirectResolvedMediaFromController(UIViewController *controller);
NSInteger SPKDirectCurrentIndexFromController(UIViewController *controller);
NSString *SPKDirectUsernameFromController(UIViewController *controller);

#ifdef __cplusplus
}
#endif
