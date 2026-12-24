#import "../../InstagramHeaders.h"
#import "../../Utils.h"

// This button is stored under one of two names.
static IGStoryEyedropperToggleButton *SPKEyedropperToggleButton(UIView *controls) {
    SEL getter = @selector(eyedropperToggleButton);
    if ([controls respondsToSelector:getter]) {
        id button = ((id (*)(id, SEL))objc_msgSend)(controls, getter);
        return [button isKindOfClass:%c(IGStoryEyedropperToggleButton)] ? button : nil;
    }

    Ivar ivar = class_getInstanceVariable(object_getClass(controls), "_eyedropperToggleButton");
    if (ivar == NULL)
        return nil;
    id button = object_getIvar(controls, ivar);
    return [button isKindOfClass:%c(IGStoryEyedropperToggleButton)] ? button : nil;
}

%group SPKDetailedColorPickerHooks

%hook IGStoryEyedropperToggleButton
- (void)didMoveToWindow {
    %orig;

    if ([SPKUtils getBoolPref:@"stories_detailed_color_picker"]) {
        [self addLongPressGestureRecognizer];
    }

    return;
}

%new - (void)addLongPressGestureRecognizer {
if ([self.gestureRecognizers count] == 0) {
    UILongPressGestureRecognizer *longPress = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleLongPress:)];
    longPress.minimumPressDuration = 0.25;
    [self addGestureRecognizer:longPress];
}
}
%new - (void)handleLongPress:(UILongPressGestureRecognizer *)sender {
if (sender.state != UIGestureRecognizerStateBegan)
    return;

UIColorPickerViewController *colorPickerController = [[UIColorPickerViewController alloc] init];

colorPickerController.delegate = (id<UIColorPickerViewControllerDelegate>)self;
colorPickerController.title = @"Select color";
colorPickerController.modalPresentationStyle = UIModalPresentationPopover;
colorPickerController.supportsAlpha = NO;
colorPickerController.selectedColor = self.color;

UIViewController *presentingVC = [SPKUtils nearestViewControllerForView:self];

if (presentingVC != nil) {
    [presentingVC presentViewController:colorPickerController animated:YES completion:nil];
}
}

// A color was picked.
%new - (void)colorPickerViewController:(UIColorPickerViewController *)viewController
didSelectColor : (UIColor *)color
                 continuously : (BOOL)continuously {
    UIColor *opaque = [color colorWithAlphaComponent:1.0];
    self.color = opaque;

    [self setPushedDown:YES];

    // Changes the color of the text.
    id presentingVC = [SPKUtils nearestViewControllerForView:self];

    if ([presentingVC isKindOfClass:%c(IGStoryTextEntryViewController)]) {
        if ([presentingVC respondsToSelector:@selector(textViewControllerDidUpdateWithColor:colorSource:textColorEffect:)]) {
            [presentingVC textViewControllerDidUpdateWithColor:color colorSource:0 textColorEffect:nil];
        }
    } else if (
        [presentingVC isKindOfClass:SPKResolveIGClass(@"IGStoryPostCaptureDrawing.IGStoryCreationDrawingViewController")] || [presentingVC isKindOfClass:%c(IGDirectThreadViewDrawingViewController)]) {
        [presentingVC drawingControls:nil didSelectColor:color];
    }
};
%end

%hook IGStoryColorPaletteView
- (void)collectionView:(id)view didSelectItemAtIndexPath:(id)index {
    UIView *colorPickingControls = [self superview];

    if (
        [colorPickingControls isKindOfClass:SPKResolveIGClass(@"IGStoryPostCaptureDrawingControls.IGStoryColorPickingControls")] || [colorPickingControls isKindOfClass:%c(IGDirectThreadColorPickingControls)]) {
        IGStoryEyedropperToggleButton *eyedropperToggleButton = SPKEyedropperToggleButton(colorPickingControls);
        if ([eyedropperToggleButton respondsToSelector:@selector(setPushedDown:)]) {
            [eyedropperToggleButton setPushedDown:NO];
        }
    }

    %orig;
}
%end

%end

extern "C" void SPKInstallDetailedColorPickerHooksIfEnabled(void) {
    if (![SPKUtils getBoolPref:@"stories_detailed_color_picker"])
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKDetailedColorPickerHooks);
    });
}
