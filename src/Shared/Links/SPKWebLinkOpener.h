#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// The choices of the settings.
FOUNDATION_EXPORT NSString *const SPKWebLinkOpenModeInstagram;
FOUNDATION_EXPORT NSString *const SPKWebLinkOpenModeInApp;
FOUNDATION_EXPORT NSString *const SPKWebLinkOpenModeSafari;
FOUNDATION_EXPORT NSString *const SPKWebLinkOpenModeAsk;

/// The saved choice.
FOUNDATION_EXPORT NSString *SPKLinkOpeningModeSetting(void);

/// For links Instagram opens itself. "default" keeps its own browser.
FOUNDATION_EXPORT NSString *SPKBrowserLinkOpeningMode(void);

/// For links in a text. "default" opens Safari inside the app.
FOUNDATION_EXPORT NSString *SPKTappableLinkOpeningMode(void);

FOUNDATION_EXPORT BOOL SPKWebLinkIsWebURL(NSURL *_Nullable url);

/// Gives the real address behind a tracking link, without what follows the person.
FOUNDATION_EXPORT NSURL *SPKWebLinkCleanedURL(NSURL *url);

/// YES for Instagram and Facebook, which need the account of the app.
FOUNDATION_EXPORT BOOL SPKWebLinkIsMetaOwnedURL(NSURL *url);

/// YES when a link has to be confirmed before it opens.
FOUNDATION_EXPORT BOOL SPKWebLinkConfirmationEnabled(void);

/// Opens a link as chosen: inside the app, in Safari, or asks. `instagramHandler` adds
/// Instagram's own browser to the question.
FOUNDATION_EXPORT void SPKOpenWebLink(NSURL *url,
                                      NSString *_Nullable mode,
                                      UIViewController *_Nullable presenter,
                                      dispatch_block_t _Nullable instagramHandler);

NS_ASSUME_NONNULL_END
