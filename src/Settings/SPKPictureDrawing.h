#import <UIKit/UIKit.h>

#import "SPKPictureContent.h"

NS_ASSUME_NONNULL_BEGIN

// What every settings picture is drawn with.

/// A photo that fills its frame, over a gray ground until it is loaded.
@interface SPKPicturePhotoView : UIImageView
- (instancetype)initWithPost:(SPKPicturePost *)post;
- (instancetype)initWithSample:(nullable UIImage *)sample;
@end

/// Posts in three columns, as on Explore and on a profile.
@interface SPKPictureGridView : UIView
@property (nonatomic) BOOL square;
- (instancetype)initWithPosts:(NSArray<SPKPicturePost *> *)posts;
@end

/// Darkens the top and the bottom of a photo under white text.
@interface SPKPictureShadeView : UIView
@end

#pragma mark - Placing

/// An edge left free by SPKPicturePlace.
FOUNDATION_EXPORT CGFloat const SPKPictureFree;

/// Adds `view` to `host`, at these distances from its edges.
void SPKPicturePlace(UIView *view, UIView *host, CGFloat top, CGFloat leading, CGFloat bottom, CGFloat trailing);
void SPKPictureSize(UIView *view, CGFloat width, CGFloat height);

/// A line of views, centered on each other.
UIStackView *SPKPictureRow(NSArray<UIView *> *views, CGFloat spacing);
UIStackView *SPKPictureColumn(NSArray<UIView *> *views, CGFloat spacing, UIStackViewAlignment alignment);
/// Gives a row its height, its margins included.
UIStackView *SPKPictureInset(UIStackView *row, CGFloat height, CGFloat top, CGFloat side, CGFloat bottom);
/// Takes the room left in a row.
UIView *SPKPictureSpacer(void);

#pragma mark - Pieces

UIImageView *SPKPictureIcon(NSString *iconName, CGFloat side);
/// For the few glyphs PrimeGram has no Instagram icon for.
UIImageView *SPKPictureSymbol(NSString *symbolName, CGFloat side);
UILabel *SPKPictureLabel(NSString *_Nullable text, UIFont *font, UIColor *color);
UIFont *SPKPictureNameFont(void);

UIView *SPKPictureAvatar(SPKPicturePerson *person, CGFloat side);
/// A name over a smaller line.
UIStackView *SPKPictureNames(NSString *name, NSString *_Nullable detail);
/// An avatar, the names, and what ends the row.
UIStackView *SPKPicturePersonRow(SPKPicturePerson *person, NSString *name, NSString *_Nullable detail, UIView *trailing, CGFloat avatarSide, CGFloat top, CGFloat side, CGFloat bottom);

/// What a small button holds: as wide as it needs, and never narrower than a finger.
UIView *SPKPictureButtonArea(NSArray<UIView *> *views, CGFloat height);
/// The dark round button that Instagram lays over photos, in white.
UIView *SPKPictureOverlayButton(NSArray<UIView *> *views);
/// Text on a rounded ground: a chat bubble, a note.
UIView *SPKPictureBubble(NSString *text, UIFont *font, UIColor *textColor, UIColor *ground, CGFloat height, CGFloat side);

/// A bubble that takes the room left in its row: a text field, a wide button.
UIView *SPKPictureField(NSString *text, UIFont *font, UIColor *textColor, UIColor *ground, CGFloat height, CGFloat side);
/// The outline of a field over a photo.
UIView *SPKPictureOutlinedField(NSString *text);

/// Paints the icons and the text of `view` white, for a screen drawn over a photo.
UIView *SPKPictureWhite(UIView *view);

NS_ASSUME_NONNULL_END
