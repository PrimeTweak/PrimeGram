#import <UIKit/UIKit.h>

/// Tells which Instants page is on screen: the viewer or the camera. The views are noted when
/// they appear, which is faster than searching the screen. Every feature asks here, so they all
/// agree.

/// YES when a view is really visible.
FOUNDATION_EXPORT BOOL SPKInstantsModeViewIsVisible(UIView *view);

/// YES when an Instant is on screen.
FOUNDATION_EXPORT BOOL SPKInstantsWindowShowsSnapView(UIWindow *window);

/// YES when the Instants camera is on screen.
FOUNDATION_EXPORT BOOL SPKInstantsWindowShowsCreationView(UIWindow *window);

/// The buttons at the top of the Instants, or nil.
FOUNDATION_EXPORT UIView *SPKInstantsVisibleHeaderInWindow(UIWindow *window);

/// Starts noting the views. Can be called several times.
FOUNDATION_EXPORT void SPKInstallInstantsModeViewHooks(void);
