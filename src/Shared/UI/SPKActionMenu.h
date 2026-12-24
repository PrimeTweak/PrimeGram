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

@property (nonatomic, copy, readonly) NSString *title;
@property (nonatomic, strong, readonly, nullable) UIImage *image;
@property (nonatomic, copy, readonly, nullable) dispatch_block_t handler;
@property (nonatomic, copy, readonly, nullable) NSArray<SPKActionMenuNode *> *children;

@end

@interface SPKActionMenu : NSObject

/// Opens under `anchorView`, or above when there is no room.
+ (void)presentNodes:(NSArray<SPKActionMenuNode *> *)nodes
            fromView:(UIView *)anchorView
           onDismiss:(void (^_Nullable)(void))onDismiss;

@end

NS_ASSUME_NONNULL_END
