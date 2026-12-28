#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/message.h>

#import "InstagramHeaders.h"
#import "Shared/MediaPreview/SPKFullScreenMediaPlayer.h"
#import "Shared/UI/SPKNotificationCenter.h"

#import "Settings/SPKSettingsViewController.h"

/// Writes a failure to the device console, tagged with the part of the tweak it comes from.
FOUNDATION_EXPORT void SPKLog(NSString *category, NSString *format, ...) NS_FORMAT_FUNCTION(2, 3);

/// Master toggle for per-account preferences (global, default off).
FOUNDATION_EXPORT NSString *const kSPKPrefPerAccountSettings;
FOUNDATION_EXPORT NSNotificationName const SPKHideExploreGridPreferenceDidChangeNotification;

/// The key a setting is really stored under: the account's own key when settings are per
/// account, the plain one otherwise. Every write must go through it.
FOUNDATION_EXPORT NSString *SPKEffectivePreferenceKey(NSString *key);

/// Reads and writes a setting directly, with the same per-account rule as getBoolPref:.
FOUNDATION_EXPORT id SPKPreferenceObjectForKey(NSString *key);
FOUNDATION_EXPORT void SPKPreferenceSetObject(id _Nullable value, NSString *key);

/// YES when settings are per account and the account is known.
FOUNDATION_EXPORT BOOL SPKPerAccountModeActive(void);

/// YES for a setting shared by every account, such as the app icon or the tabs.
FOUNDATION_EXPORT BOOL SPKPreferenceKeyIsGlobal(NSString *key);

/// An Instagram Swift class from its "Module.Class" name, or nil.
FOUNDATION_EXPORT Class _Nullable SPKResolveIGClass(NSString *qualifiedName);

/// The column of buttons on a reel.
FOUNDATION_EXPORT Class _Nullable SPKReelsVerticalUFIClass(void);

/// The controller of one person's stories in the story viewer.
FOUNDATION_EXPORT Class _Nullable SPKStoryFullscreenSectionControllerClass(void);

/// The object that reports a story as seen.
FOUNDATION_EXPORT Class _Nullable SPKStoryViewerItemSeenReporterClass(void);

/// The message inbox screen.
FOUNDATION_EXPORT Class _Nullable SPKDirectInboxClass(void);

/*
 *  System Versioning Preprocessor Macros
 */

#define SYSTEM_VERSION_GREATER_THAN_OR_EQUAL_TO(v) ([[[UIDevice currentDevice] systemVersion] compare:v options:NSNumericSearch] != NSOrderedAscending)

@interface SPKUtils : NSObject

// Preferences
+ (BOOL)getBoolPref:(NSString *)key;
+ (double)getDoublePref:(NSString *)key;
+ (NSString *)getStringPref:(NSString *)key;

// Misc
+ (NSString *)IGVersionString;

// Session and user.
// The signed-in session, found through the app's windows.
+ (nullable id)activeUserSession;
// The Instagram object that knows whether the sound is on. It depends on the session.
+ (nullable id)soundStatusAnnouncer;
// The account number of an Instagram user object.
+ (nullable NSString *)pkFromIGUser:(nullable id)user;
// The signed-in account's number, or nil.
+ (nullable NSString *)currentUserPK;
// The signed-in account's number, username, name and picture, without any network request.
// Missing values are left out.
+ (nullable NSDictionary<NSString *, NSString *> *)currentUserIdentity;

/// Instagram's answer for a glass switch, or NO when the glass is turned off.
+ (_Bool)spk_liquidGlassLauncherPrefKey:(NSString *)key orig:(_Bool)fallback;

/// YES when "Disable Liquid Glass" was on at launch.
+ (BOOL)spk_isLiquidGlassDisabled;

+ (void)cleanCache;
+ (unsigned long long)cacheSizeBytes;
/// The last measured cache size, nil before the first one. An old value starts a new
/// measurement in the background.
+ (nullable NSString *)cachedFormattedCacheSize;
/// Clears the cache in the background, then calls `completion` on the main thread. Returns NO
/// when a clear is already running.
+ (BOOL)cleanCacheInBackgroundWithCompletion:(nullable void (^)(unsigned long long freedBytes))completion;

/// The time format of the phone, 12 or 24 hours.
+ (NSString *)spk_localizedTimeComponent;

/// The day and month in the order of the phone's region, with the year when asked.
+ (NSString *)spk_localizedDateComponentIncludingYear:(BOOL)includeYear;

/// The date a post, story or message was published, searched in the object and what it holds.
+ (nullable NSDate *)postedDateFromMediaObject:(nullable id)media;

/// A full date and time in the phone's format.
+ (nullable NSString *)spk_formattedDateHeader:(nullable NSDate *)date;


+ (NSString *)cacheAutoClearMode;
+ (BOOL)shouldAutomaticallyClearCacheNow;
+ (void)markCacheClearedNow;
+ (void)evaluateAutomaticCacheClearIfNeeded;

// Display View Controllers
+ (void)showShareVC:(id)item;
+ (void)showSettingsVC:(UIWindow *)window;
+ (void)showSettingsFromController:(UIViewController *)controller;
+ (void)showSettingsForTopicTitle:(NSString *)title;
+ (void)presentViewControllerInSheet:(UIViewController *)vc;
// Screens that exist once: a screen tagged with a key comes back to the front instead of
// opening twice. Returns NO when none is on screen.
+ (void)setRevealKey:(nullable NSString *)key forViewController:(UIViewController *)viewController;
+ (BOOL)revealViewControllerWithKey:(NSString *)key;
+ (BOOL)revealViewControllerMatching:(BOOL (^)(UIViewController *viewController))match;
+ (void)presentViewControllerInSheet:(UIViewController *)vc revealKey:(nullable NSString *)revealKey;

// Colours
+ (UIColor *)SPKColor_InstagramBlue;
+ (UIColor *)SPKColor_InstagramBackground;
+ (UIColor *)SPKColor_InstagramSecondaryBackground;
+ (UIColor *)SPKColor_InstagramTertiaryBackground;
+ (UIColor *)SPKColor_InstagramGroupedBackground;
+ (UIColor *)SPKColor_InstagramPrimaryText;
+ (UIColor *)SPKColor_InstagramSecondaryText;
+ (UIColor *)SPKColor_InstagramTertiaryText;
+ (UIColor *)SPKColor_InstagramSeparator;
+ (UIColor *)SPKColor_InstagramFavorite;
+ (UIColor *)SPKColor_InstagramDestructive;
+ (UIColor *)SPKColor_InstagramPressedBackground;
+ (UIColor *)SPKColor_ListRowPressedOverlay;
+ (UIColor *)SPKColor_SettingsSwitchOnTintForTraitCollection:(UITraitCollection *)traitCollection;
+ (UIColor *)SPKColor_SettingsSwitchThumbTintForTraitCollection:(UITraitCollection *)traitCollection;

// Errors
+ (NSError *)errorWithDescription:(NSString *)errorDesc;
+ (NSError *)errorWithDescription:(NSString *)errorDesc code:(NSInteger)errorCode;
+ (BOOL)openURL:(NSURL *)url;
/// Opens a link that was already accepted. YES during that call, so it is not asked again.
+ (void)openAnsweredURL:(NSURL *)url options:(nullable NSDictionary *)options completion:(void (^_Nullable)(BOOL success))completion;
+ (BOOL)isOpeningAnsweredURL;
+ (void)dismissPresentedViewControllers;
+ (nullable NSString *)sanitizedInstagramUsername:(nullable NSString *)rawUsername;
/// The username in typed or pasted text, which can be a profile link. nil when there is none.
+ (nullable NSString *)usernameFromUserInput:(nullable NSString *)input;
+ (BOOL)openInstagramProfileForUsername:(NSString *)username fromViewController:(nullable UIViewController *)presentingVC;
+ (BOOL)openInstagramProfileForUser:(nullable id)user pk:(nullable NSString *)pk username:(nullable NSString *)username fromViewController:(nullable UIViewController *)presentingVC;
// Finds the account number of a username, with a small progress banner. Runs on the main
// thread; nil when not found, and never called when cancelled.
+ (void)resolvePKForUsername:(NSString *)username
                  completion:(void (^)(NSString *_Nullable pk, NSString *_Nullable fullName))completion;
+ (BOOL)openInstagramMediaURL:(NSURL *)url;
/// Same, but `dismiss` NO keeps the current screens open. For callers that place the new page
/// themselves.
+ (BOOL)openInstagramMediaURL:(NSURL *)url dismissingPresentedViewControllers:(BOOL)dismiss;

/// Same. `onDismiss` runs when the opened page is closed.
+ (BOOL)pushViewControllerOnNativeHost:(UIViewController *)viewController
                    fromViewController:(nullable UIViewController *)presentingVC
                             onDismiss:(nullable void (^)(void))onDismiss;
+ (BOOL)openPhotosApp;
+ (nullable NSURL *)sanitizedInstagramShareURL:(NSURL *)url;
+ (nullable NSString *)appendImgIndex:(NSInteger)imgIndex toURLString:(nullable NSString *)urlString;
+ (nullable NSString *)instagramShortcodeForMediaPK:(NSString *)mediaPK;

// Media
+ (NSURL *)getPhotoUrl:(IGPhoto *)photo;
+ (NSURL *)getPhotoUrlForMedia:(IGMedia *)media;
+ (NSURL *)getBestProfilePictureURLForUser:(id)user;

+ (NSURL *)getVideoUrl:(IGVideo *)video;
+ (NSURL *)getVideoUrlForMedia:(IGMedia *)media;

// Scroll Views
/// Lets a list bounce only when its content is taller than the screen. Call from
/// `viewDidLayoutSubviews`.
+ (void)updateScrollingForFittedContent:(nullable UIScrollView *)scrollView;

/// The sheet height that shows the whole list with its margins, or 0 before the first layout.
+ (CGFloat)sheetHeightFittingContentOfScrollView:(nullable UIScrollView *)scrollView;

// View Controller Helpers
+ (UIViewController *)viewControllerForView:(UIView *)view;
+ (UIViewController *)viewControllerForAncestralView:(UIView *)view;
+ (UIViewController *)nearestViewControllerForView:(UIView *)view;

/// Asks before something is done. The title starts with its verb, which is also the button:
/// "Send the message" has Cancel and Send.
+ (void)showConfirmation:(void (^)(void))okHandler title:(NSString *)title message:(NSString *)message;
+ (void)showConfirmation:(void (^)(void))okHandler cancelHandler:(void (^)(void))cancelHandler title:(NSString *)title message:(NSString *)message;
+ (void)showRestartConfirmation;

// Math
+ (NSUInteger)decimalPlacesInDouble:(double)value;

// Dynamic selector helpers
+ (nullable NSNumber *)numericValueForObj:(id)obj selectorName:(NSString *)selectorName;

// Ivars
+ (id)getIvarForObj:(id)obj name:(const char *)name;
+ (void)setIvarForObj:(id)obj name:(const char *)name value:(id)value;

// Recognizes an Instagram button by its icon name or its tap action. Both are the same in every
// language, unlike its label.
+ (nullable NSString *)igImageNameForImage:(nullable UIImage *)image;
+ (BOOL)control:(nullable UIControl *)control hasTapActionContaining:(NSString *)needle;

@end
