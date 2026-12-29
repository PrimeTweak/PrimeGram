#import <UIKit/UIKit.h>

#import "../Shared/ActionButton/ActionButtonCore.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, SPKActionMenuLineKind) {
    /// An action on its own line. − takes it out of the menu.
    SPKActionMenuLineAction,
    /// A submenu. ••• means it can be edited.
    SPKActionMenuLineSubmenu,
    /// The submenu for several photos, always last.
    SPKActionMenuLineBulk,
    SPKActionMenuLineAdd,
};

/// A line of the menu.
@interface SPKActionMenuLine : NSObject
+ (instancetype)lineOfKind:(SPKActionMenuLineKind)kind title:(NSString *)title iconName:(NSString *)iconName;
@property (nonatomic, readonly) SPKActionMenuLineKind kind;
@property (nonatomic, copy, readonly) NSString *title;
@property (nonatomic, copy, readonly) NSString *iconName;
/// The action or the submenu behind the line.
@property (nonatomic, copy, nullable) NSString *identifier;
/// What Instagram shows instead of the title.
@property (nonatomic, copy, nullable) NSString *detail;
/// YES for an action with choices of its own. ••• opens them.
@property (nonatomic) BOOL hasChoices;
/// YES for a submenu with nothing in it, which Instagram does not show.
@property (nonatomic) BOOL pale;
@end

@class SPKActionButtonMenuPicture;

@protocol SPKActionButtonMenuPictureDelegate <NSObject>
- (void)menuPictureDidTapCircles:(SPKActionButtonMenuPicture *)picture;
- (void)menuPicture:(SPKActionButtonMenuPicture *)picture didTapLine:(SPKActionMenuLine *)line;
/// The places are counted among the lines of the same kind.
- (void)menuPicture:(SPKActionButtonMenuPicture *)picture didMoveLinesOfKind:(SPKActionMenuLineKind)kind from:(NSUInteger)from to:(NSUInteger)to;
@end

/// The menu of the action button, open over the screen of Instagram it belongs to. A tap edits the
/// icons at the top or a line, and holding a line moves it.
@interface SPKActionButtonMenuPicture : UIView

- (instancetype)initWithSource:(SPKActionButtonSource)source;
@property (nonatomic, weak, nullable) id<SPKActionButtonMenuPictureDelegate> delegate;

/// `circles` are the icons at the top of the menu. Without any, only their name is drawn.
- (void)showLines:(NSArray<SPKActionMenuLine *> *)lines circles:(NSArray<NSString *> *)circles;
@property (nonatomic, readonly) CGFloat preferredHeight;

@end

NS_ASSUME_NONNULL_END
