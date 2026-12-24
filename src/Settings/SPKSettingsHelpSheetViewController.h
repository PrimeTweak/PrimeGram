#import <UIKit/UIKit.h>

#import "SPKSetting.h"

NS_ASSUME_NONNULL_BEGIN

/// The explanations behind the ⓘ of a section: the icon, title and text of each row that has
/// one.
@interface SPKSettingsHelpSheetViewController : UIViewController

+ (void)presentForSectionTitle:(nullable NSString *)sectionTitle
                          rows:(NSArray<SPKSetting *> *)rows
            fromViewController:(UIViewController *)presenter;

@end

/// The visible rows of a section that have an explanation.
FOUNDATION_EXPORT NSArray<SPKSetting *> *SPKSettingsHelpRowsInSection(NSDictionary *section);

/// The explanation of the whole section, shown first and without a title.
FOUNDATION_EXPORT NSString *const SPKTopicSectionHelpKey;

NS_ASSUME_NONNULL_END
