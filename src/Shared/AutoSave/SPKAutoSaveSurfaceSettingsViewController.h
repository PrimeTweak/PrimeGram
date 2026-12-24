#import <UIKit/UIKit.h>

#import "../../Settings/SPKSettingsViewController.h"

@class SPKAutoSaveFilterConfig;

NS_ASSUME_NONNULL_BEGIN

/// The texts of one of these pages. They all have the same rows.
@interface SPKAutoSaveSurfaceDescriptor : NSObject
/// The lists of the page.
@property (nonatomic, strong) SPKAutoSaveFilterConfig *filter;
/// The title, such as "Stories".
@property (nonatomic, copy) NSString *title;
/// The title of the switch.
@property (nonatomic, copy) NSString *masterTitle;
/// The icon of the list row.
@property (nonatomic, copy) NSString *listIcon;
/// Opens the list. It is built each time, since it depends on the mode.
@property (nonatomic, copy) UIViewController * (^listProvider)(void);
/// The explanations, for each mode.
@property (nonatomic, copy) NSString * (^footerProvider)(BOOL allMode);
@end

/// The page of stories, messages or Instants: switch, mode and list. Each one only gives its
/// texts.
@interface SPKAutoSaveSurfaceSettingsViewController : SPKSettingsViewController
+ (SPKAutoSaveSurfaceDescriptor *)descriptor;
+ (NSArray *)contentSections;
+ (NSArray *)searchSections;
@end

NS_ASSUME_NONNULL_END
