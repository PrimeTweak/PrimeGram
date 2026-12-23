#import "SPKInstantsPicture.h"

#import "../../Shared/ActionButton/ActionButtonCore.h"
#import "../../Shared/ActionButton/SPKActionButtonConfiguration.h"
#import "../../Utils.h"

static CGFloat const kSPKInstantsPictureHeight = 424.0;
static CGFloat const kSPKInstantsIconSide = 25.0;

@implementation SPKInstantsPictureRows
@end

@implementation SPKInstantsPicture {
    SPKInstantsPictureRows *_rows;
}

- (instancetype)initWithRows:(SPKInstantsPictureRows *)rows {
    if ((self = [super initWithCanvasHeight:kSPKInstantsPictureHeight])) {
        _rows = rows;
        [self build];
        [self finishBuilding];
    }
    return self;
}

// Instants are private: the picture keeps to examples.
- (void)build {
    SPKPicturePlace([self inboxCard], self.canvas, 8.0, 0.0, SPKPictureFree, 0.0);
    UIView *viewer = [self screenNamed:@"Viewing" sample:SPKPictureSampleStars];
    UIView *camera = [self screenNamed:@"Camera" sample:SPKPictureSampleCoffee];

    SPKPicturePlace(SPKPictureWhite(SPKPictureIcon(@"reactions", 26.0)), viewer, SPKPictureFree, 12.0, 21.0, SPKPictureFree);
    SPKPicturePlace([self buttonNamed:@"Action button" icon:@"action" row:_rows.actionButton], viewer, SPKPictureFree, SPKPictureFree, 12.0, 10.0);

    UIView *shutter = [UIView new];
    shutter.layer.cornerRadius = 26.0;
    shutter.layer.borderWidth = 4.0;
    shutter.layer.borderColor = UIColor.whiteColor.CGColor;
    SPKPictureSize(shutter, 52.0, 52.0);
    SPKPicturePlace(shutter, camera, SPKPictureFree, SPKPictureFree, 9.0, SPKPictureFree);
    [shutter.centerXAnchor constraintEqualToAnchor:camera.centerXAnchor constant:-4.0].active = YES;
    SPKPicturePlace([self buttonNamed:@"PrimeGram button" icon:SPKActionButtonOpenMenuIconName() row:_rows.cameraButton], camera, SPKPictureFree, SPKPictureFree, 12.0, 10.0);

    UIStackView *screens = SPKPictureRow(@[ viewer, camera ], 10.0);
    screens.distribution = UIStackViewDistributionFillEqually;
    SPKPicturePlace(screens, self.canvas, 72.0, 14.0, SPKPictureFree, 14.0);
}

- (UIView *)inboxCard {
    UILabel *view = SPKPictureLabel(@"View", SPKPictureNameFont(), [SPKUtils SPKColor_InstagramBlue]);
    SPKPicturePerson *person = [SPKPictureContent exampleNamed:@"mia.cat" sample:SPKPictureSampleCat line:nil];
    UIView *row = SPKPicturePersonRow(person, person.name, @"New Instant", view, 44.0, 6.0, 16.0, 6.0);
    SPKPictureElement *card = [[SPKPictureElement alloc] initWithName:@"Instants in inbox"
                                                              content:[[SPKPicturePart alloc] initWithContent:row rows:@[ _rows.inInbox ]]
                                                                 rows:@[ _rows.inInbox ]];
    [card addSignAtLeading:8.0 top:0.0];
    return card;
}

- (UIView *)screenNamed:(NSString *)name sample:(SPKPictureSample)sample {
    UIView *screen = [UIView new];
    screen.layer.cornerRadius = 24.0;
    screen.layer.cornerCurve = kCACornerCurveContinuous;
    screen.clipsToBounds = YES;
    SPKPicturePlace([[SPKPicturePhotoView alloc] initWithSample:SPKPictureSampleImage(sample)], screen, 0.0, 0.0, 0.0, 0.0);
    SPKPicturePlace([SPKPictureShadeView new], screen, 0.0, 0.0, 0.0, 0.0);
    UILabel *title = SPKPictureLabel(name, SPKPictureNameFont(), UIColor.whiteColor);
    SPKPicturePlace(title, screen, 15.0, SPKPictureFree, SPKPictureFree, SPKPictureFree);
    [title.centerXAnchor constraintEqualToAnchor:screen.centerXAnchor].active = YES;
    SPKPictureSize(screen, SPKPictureFree, 334.0);
    return screen;
}

- (SPKPictureElement *)buttonNamed:(NSString *)name icon:(NSString *)iconName row:(SPKSetting *)row {
    SPKPicturePart *part = [[SPKPicturePart alloc] initWithContent:SPKPictureOverlayButton(@[ SPKPictureIcon(iconName, kSPKInstantsIconSide) ]) rows:@[ row ]];
    part.hiddenAlpha = 0.5;
    SPKPictureElement *button = [[SPKPictureElement alloc] initWithName:name content:part rows:@[ row ]];
    [button addSignAtTrailing:-2.0 top:-3.0];
    return button;
}

@end
