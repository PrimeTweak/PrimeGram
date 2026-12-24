#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@class SPKInstantsResolvedSnap, SPKInstantsResolverResult;

/// Finds the Instant on screen and the ones of this visit. `header` is any view at the top of
/// the viewer.
SPKInstantsResolverResult *SPKInstantsResolveForHeader(UIView *header);

/// Called once at launch.
void SPKInstallInstantsResolverHooks(void);

/// The Instant on screen, read from the screen itself. nil when none is ready yet, so callers
/// can try again.
SPKInstantsResolvedSnap *SPKInstantsResolveActiveSnapInView(UIView *viewInHierarchy);

/// The author of the Instant on screen, read from its label. Fast enough for a menu.
NSString *SPKInstantsResolveCurrentAuthorUsername(UIView *viewInHierarchy);

@interface SPKInstantsResolvedSnap : NSObject
@property (nonatomic, strong) NSURL *sparkleMediaURL;
@property (nonatomic, strong) NSURL *sparklePhotoURL;
@property (nonatomic, strong) NSURL *sparkleVideoURL;
@property (nonatomic, assign) BOOL sparkleIsVideo;
@property (nonatomic, copy) NSString *sourceUsername;
@property (nonatomic, copy) NSString *sourceMediaPK;
@property (nonatomic, copy) NSString *sourceMediaURLString;
@property (nonatomic, strong) NSDate *importPostedDate;
@property (nonatomic, strong) id backingMedia;
@end

@interface SPKInstantsResolverResult : NSObject
@property (nonatomic, copy) NSArray<SPKInstantsResolvedSnap *> *snaps;
@property (nonatomic, assign) NSInteger activeIndex;
/// The Instant on screen, even when it is missing from `snaps`.
@property (nonatomic, strong) SPKInstantsResolvedSnap *activeSnap;
@end
