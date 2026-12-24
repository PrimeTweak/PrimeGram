#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@class SPKDeletedMessagesChipBar;

@protocol SPKDeletedMessagesChipBarDelegate <NSObject>
// The filters that are on. None means that everything is shown.
- (void)chipBar:(SPKDeletedMessagesChipBar *)bar didChangeSelection:(NSSet<NSNumber *> *)selectedIndices;
@end

// A row of filters. A tap turns one on or off; with none, everything is shown.
@interface SPKDeletedMessagesChipBar : UIView

@property (nonatomic, weak) id<SPKDeletedMessagesChipBarDelegate> delegate;

- (void)setItems:(NSArray<NSString *> *)titles symbols:(nullable NSArray<NSString *> *)symbols;
// Same, with another icon for the filters that are on.
- (void)setItems:(NSArray<NSString *> *)titles
            symbols:(nullable NSArray<NSString *> *)symbols
    selectedSymbols:(nullable NSArray<NSString *> *)selectedSymbols;
- (void)clearSelection;

@end

NS_ASSUME_NONNULL_END
