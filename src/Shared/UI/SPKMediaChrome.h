#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN


void SPKApplyMediaChromeNavigationBar(UINavigationBar *bar);

/// The bars of every page of the tweak, all with the same look and the same back arrow.
@interface SPKChromeNavigationController : UINavigationController
@end

UIImage *SPKMediaChromeTopIcon(NSString *resourceName);
UIImage *SPKMediaChromeBottomIcon(NSString *resourceName);
UIImage *SPKMediaChromeTopBarIcon(NSString *resourceName);
UIBarButtonItem *SPKMediaChromeTopBarButtonItem(NSString *resourceName, id target, SEL action);
UIBarButtonItem *SPKMediaChromeTopBarButtonItemWithTint(NSString *resourceName, id target, SEL action,
                                                        UIColor *_Nullable tintColor,
                                                        NSString *_Nullable accessibilityLabel);
/// Same, with a style. "Done" makes it stand out.
UIBarButtonItem *SPKMediaChromeTopBarButtonItemWithStyle(NSString *resourceName, id target, SEL action,
                                                         UIBarButtonItemStyle style,
                                                         UIColor *_Nullable tintColor,
                                                         NSString *_Nullable accessibilityLabel);
// A button that opens a menu.
UIBarButtonItem *SPKMediaChromeTopBarMenuButtonItem(NSString *resourceName, UIMenu *menu, NSString *_Nullable accessibilityLabel);
/// Same, with a color.
UIBarButtonItem *SPKMediaChromeTopBarMenuButtonItemWithTint(NSString *resourceName, UIMenu *menu, UIColor *_Nullable tintColor, NSString *_Nullable accessibilityLabel);
void SPKMediaChromeSetLeadingTopBarItems(UINavigationItem *navigationItem, NSArray<UIBarButtonItem *> *items);
void SPKMediaChromeSetTrailingTopBarItems(UINavigationItem *navigationItem, NSArray<UIBarButtonItem *> *items);
/// Each group is on its own since iOS 26. The last one is the closest to the edge.
void SPKMediaChromeSetTrailingTopBarItemGroups(UINavigationItem *navigationItem, NSArray<NSArray<UIBarButtonItem *> *> *groups);

// The bottom bar is the one of iOS, in glass since iOS 26.

/// An icon for the bottom bar.
UIImage *SPKMediaChromeBottomBarIcon(NSString *resourceName);

/// A button for the bottom bar. A menu can be added later.
UIBarButtonItem *SPKMediaChromeBottomBarButtonItem(NSString *resourceName, NSString *accessibilityLabel, id _Nullable target, SEL _Nullable action);

/// Together in the center since iOS 26, spread before.
NSArray<UIBarButtonItem *> *SPKMediaChromeBottomToolbarItems(NSArray<UIBarButtonItem *> *contentItems);

/// Same, with `trailingItems` on their own.
NSArray<UIBarButtonItem *> *SPKMediaChromeBottomToolbarItemsWithTrailingGroup(NSArray<UIBarButtonItem *> *primaryItems, NSArray<UIBarButtonItem *> *trailingItems);

/// Same, with any number of groups.
NSArray<UIBarButtonItem *> *SPKMediaChromeBottomToolbarItemsWithGroups(NSArray<NSArray<UIBarButtonItem *> *> *groups);

/// The title. It gets a glass background when needed, to stay readable. nil removes it.
void SPKMediaChromeSetGlassTitle(UIViewController *viewController, NSString *_Nullable title);

/// The look of the bottom bar.
void SPKMediaChromeConfigureBottomToolbar(UIToolbar *toolbar);

/// A blur behind the bars while a photo passes under them. Nothing to do since iOS 26.
void SPKMediaChromeSetBarsMaterialActive(UINavigationController *navigationController, BOOL active);

NS_ASSUME_NONNULL_END
