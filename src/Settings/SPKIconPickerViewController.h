#pragma once

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, SPKIconPickerCellStyle) {
    SPKIconPickerCellStyleGlyph = 0,   // one-color icon, for actions and menus
    SPKIconPickerCellStyleAppIcon = 1, // full-color app icon
};

/// One icon of a picker.
@interface SPKIconPickerItem : NSObject
@property (nonatomic, copy) NSString *identifier;           // returned when picked
@property (nonatomic, copy, nullable) NSString *title;      // display label
@property (nonatomic, copy, nullable) NSString *searchText; // text used by the search
@property (nonatomic, strong, nullable) id userInfo;        // free for the subclass
+ (instancetype)itemWithIdentifier:(NSString *)identifier
                             title:(nullable NSString *)title
                        searchText:(nullable NSString *)searchText;
@end

/// A titled group of icons. No title, no header.
@interface SPKIconPickerSection : NSObject
@property (nonatomic, copy, nullable) NSString *title;
@property (nonatomic, copy) NSArray<SPKIconPickerItem *> *items;
+ (instancetype)sectionWithTitle:(nullable NSString *)title items:(NSArray<SPKIconPickerItem *> *)items;
@end

/// The base of every icon picker: grid, search and scrolling to the current choice. Subclasses
/// give the icons and say what a tap does.
@interface SPKIconPickerViewController : UIViewController

@property (nonatomic, copy, nullable) NSString *selectedIdentifier;

/// Highlights the current icon and scrolls to it.
- (void)refreshSelectionHighlight;

#pragma mark - Subclass hooks (override)

/// Required: the icons, by group.
- (NSArray<SPKIconPickerSection *> *)buildSections;
/// Required: the picture of an icon.
- (nullable UIImage *)imageForItem:(SPKIconPickerItem *)item;
/// Required: what a tap does. The subclass closes the page itself.
- (void)didSelectItem:(SPKIconPickerItem *)item;

/// Optional. By default: one-color icons, three columns, "Search Icons".
- (SPKIconPickerCellStyle)cellStyle;
- (NSInteger)columnCountForWidth:(CGFloat)width;
- (CGFloat)itemHeight;
- (NSString *)searchPlaceholder;
- (BOOL)isSelectedItem:(SPKIconPickerItem *)item;

@end

NS_ASSUME_NONNULL_END
