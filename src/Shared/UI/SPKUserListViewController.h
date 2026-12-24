#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// A row. `representedObject` is given back when it is tapped.
@interface SPKUserListItem : NSObject
@property (nonatomic, copy, nullable) NSString *pk;            // the account, for its picture
@property (nonatomic, copy, nullable) NSString *title;         // "@username"
@property (nonatomic, copy, nullable) NSString *subtitle;      // second line
@property (nonatomic, copy, nullable) NSString *avatarURLString;
@property (nonatomic, assign) BOOL isGroup;                    // the icon of a group
@property (nonatomic, assign) BOOL isVerified;
@property (nonatomic, strong, nullable) id representedObject;
@end

// The base of every list of people: search, order, swipe to delete. Each list gives its rows.
@interface SPKUserListViewController : UIViewController

// The texts of an empty list.
@property (nonatomic, copy) NSString *emptyTitle;
@property (nonatomic, copy) NSString *emptySubtitle;
@property (nonatomic, copy, nullable) NSString *emptySearchSubtitle;
// Its icon.
@property (nonatomic, copy, nullable) NSString *emptyIconName;

// Adds an explanation, "How it works".
@property (nonatomic, copy, nullable) NSString *infoText;

// The buttons at the top.
@property (nonatomic, assign) BOOL showsAddButton;
@property (nonatomic, assign) BOOL enablesSearch; // YES by default
@property (nonatomic, assign) BOOL enablesSort;   // YES by default
@property (nonatomic, assign) BOOL allowsDelete;  // YES by default

// Reads the list again.
- (void)reloadItems;

#pragma mark - Subclass overrides

- (NSArray<SPKUserListItem *> *)buildItems;                 // required
- (void)didSelectItem:(SPKUserListItem *)item;              // opens the profile by default
- (void)didDeleteItem:(SPKUserListItem *)item;              // does nothing by default
- (void)didTapAdd;                                          // does nothing by default
- (void)listDidUpdateItemCount:(NSUInteger)count;          // to change the title
- (NSArray<UIBarButtonItem *> *)additionalTrailingBarItems; // other buttons

@end

NS_ASSUME_NONNULL_END
