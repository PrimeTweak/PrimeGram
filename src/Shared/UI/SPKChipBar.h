#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@class SPKChipBar;

@protocol SPKChipBarDelegate <NSObject>
@optional
- (void)chipBar:(SPKChipBar *)bar didSelectIndex:(NSInteger)index;
@end

// A row of buttons, one of which is always chosen.
@interface SPKChipBar : UIView

@property (nonatomic, weak, nullable) id<SPKChipBarDelegate> delegate;

// YES shares the width instead of scrolling. Set it first.
@property (nonatomic, assign) BOOL distributesToFit;

@property (nonatomic, assign) NSInteger selectedIndex;

- (void)setItems:(NSArray<NSString *> *)titles symbols:(nullable NSArray<NSString *> *)symbols;

- (void)setItems:(NSArray<NSString *> *)titles
            symbols:(nullable NSArray<NSString *> *)symbols
    selectedSymbols:(nullable NSArray<NSString *> *)selectedSymbols;

@end

NS_ASSUME_NONNULL_END
