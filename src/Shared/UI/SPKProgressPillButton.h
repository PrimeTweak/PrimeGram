#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// A button that fills up while it works.
@interface SPKProgressPillButton : UIControl

/// From 0 to 1, only while busy.
@property (nonatomic, assign) double progress;

/// YES shows the progress.
@property (nonatomic, assign, getter=isBusy) BOOL busy;

- (void)setText:(NSString *)text;
/// Same, with a fade. Not for a text that changes often.
- (void)setTextAnimated:(NSString *)text;
- (void)setProgress:(double)progress animated:(BOOL)animated;

@end

NS_ASSUME_NONNULL_END
