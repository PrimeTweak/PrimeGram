#pragma once

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// The tweak's own menu, drawn by hand: rows of 44 points with a line between them. A submenu
// replaces the rows and has a way back.

@interface SPKActionMenuNode : NSObject

/// A row. `handler` runs once the menu has closed. Without it, the row is only a text.
+ (instancetype)leafWithTitle:(NSString *)title
                        image:(nullable UIImage *)image
                      handler:(nullable dispatch_block_t)handler;

/// A row that opens others.
+ (instancetype)branchWithTitle:(NSString *)title
                          image:(nullable UIImage *)image
                       children:(NSArray<SPKActionMenuNode *> *)children;

/// Up to four rows without children, drawn side by side as circles with their name below.
+ (instancetype)circlesOfNodes:(NSArray<SPKActionMenuNode *> *)nodes;

@property (nonatomic, copy, readonly) NSString *title;
@property (nonatomic, strong, readonly, nullable) UIImage *image;
@property (nonatomic, copy, readonly, nullable) dispatch_block_t handler;
@property (nonatomic, copy, readonly, nullable) NSArray<SPKActionMenuNode *> *children;
@property (nonatomic, readonly) BOOL drawsCircles;
/// A check at the end of the row, for a choice in use.
@property (nonatomic, assign) BOOL checked;

@end

@interface SPKActionMenu : NSObject

/// Opens under a button, or above when there is no room, by a long press and, with `opensOnTap`, by a tap. `nodes` is read at each
/// opening. nil takes the menu away.
+ (void)setNodes:(nullable NSArray<SPKActionMenuNode *> * (^)(void))nodes ofButton:(UIButton *)button opensOnTap:(BOOL)opensOnTap;

/// Opens next to any view.
+ (void)presentNodes:(NSArray<SPKActionMenuNode *> *)nodes fromView:(UIView *)anchorView;

/// YES until the menu is gone from the screen.
+ (BOOL)isOpen;

@end

NS_ASSUME_NONNULL_END
