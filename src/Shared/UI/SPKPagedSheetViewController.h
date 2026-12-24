#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// One page: a title, a text and rows. A row has a "text" and an "icon"; without an icon, it is
/// a closing line.
@interface SPKPagedSheetPage : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *body;
@property (nonatomic, copy, nullable) NSArray<NSDictionary *> *rows;

+ (instancetype)pageWithTitle:(NSString *)title
                         body:(NSString *)body
                         rows:(nullable NSArray<NSDictionary *> *)rows;
@end

/// A sheet with pages, such as the welcome screen, with the logo at the top. Each one gives its
/// pages and its buttons.
@interface SPKPagedSheetViewController : UIViewController

/// Called once at the end.
@property (nonatomic, copy, nullable) void (^onFinish)(void);

/// Another title for the last button.
@property (nonatomic, copy, nullable) NSString *finishTitleOverride;

/// Opens the sheet, once.
+ (void)presentFromViewController:(UIViewController *)presenter
                         onFinish:(nullable void (^)(void))onFinish;

#pragma mark - Subclass hooks

/// The pages.
- (NSArray<SPKPagedSheetPage *> *)buildPages;

/// The button of every page but the last. "Continue" by default.
- (NSString *)continueButtonTitle;

/// The button of the last page. "Get started" by default.
- (NSString *)finishButtonTitle;

/// YES when a swipe down can close it. NO by default.
- (BOOL)allowsInteractiveDismiss;

@end

NS_ASSUME_NONNULL_END
