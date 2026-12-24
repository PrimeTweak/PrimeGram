#import <Foundation/Foundation.h>

/// "Manually mark seen": watched Instants stay in the inbox until they are marked by hand. They
/// are taken out of the seen list, and Instagram's server is not told.

/// The option is read each time.
FOUNDATION_EXPORT BOOL SPKInstantsManualSeenIsEnabled(void);

/// Remembers the Instants to keep unseen.
FOUNDATION_EXPORT void SPKInstantsManualSeenNoteServiceMedia(NSArray *mediaList);

/// Takes them out of the saved seen list, each time Instagram writes it. Nothing is refreshed
/// while the viewer is open, or a watched Instant would come back under it.
FOUNDATION_EXPORT void SPKInstantsManualSeenHoldUnseen(id service);

/// Whether the viewer is on screen.
FOUNDATION_EXPORT void SPKInstantsManualSeenSetViewerOpen(BOOL open);

/// When the viewer closes, refreshes the list so the Instants come back.
FOUNDATION_EXPORT void SPKInstantsManualSeenEndViewerSession(id service);

/// Keeps Instagram's server from being told that they were seen.
FOUNDATION_EXPORT void SPKInstallInstantsManualSeenHooksIfEnabled(void);

/// Marks one Instant as seen for real.
FOUNDATION_EXPORT void SPKInstantsManualSeenMarkMediaPK(NSString *mediaPK);

