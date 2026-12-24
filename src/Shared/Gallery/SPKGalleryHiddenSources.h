#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString *const kSPKGalleryHiddenSourcesKey;
FOUNDATION_EXPORT NSNotificationName const SPKGalleryHiddenSourcesDidChangeNotification;

NSArray<NSNumber *> *SPKGalleryHiddenSources(void);
/// What the Gallery shows: without the hidden sources, and for this account only if that option
/// is on.
NSPredicate *_Nullable SPKGalleryVisibleSourcesPredicate(void);
/// Limits to this account when the option is on, else nil.
NSPredicate *_Nullable SPKGalleryAccountScopePredicate(void);
BOOL SPKGallerySourceIsHidden(NSInteger source);
void SPKGallerySetSourceHidden(NSInteger source, BOOL hidden);

NS_ASSUME_NONNULL_END
