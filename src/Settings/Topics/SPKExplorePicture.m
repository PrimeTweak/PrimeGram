#import "SPKExplorePicture.h"

#import "../../Utils.h"
#import "../SPKSettingsViewController.h"

static CGFloat const kSPKExplorePictureHeight = 410.0;

@implementation SPKExplorePictureRows
@end

@implementation SPKExplorePicture {
    SPKExplorePictureRows *_rows;
    SPKPictureGridView *_grid;
}

- (instancetype)initWithRows:(SPKExplorePictureRows *)rows {
    if ((self = [super initWithCanvasHeight:kSPKExplorePictureHeight])) {
        _rows = rows;
        [self build];
        [self finishBuilding];
    }
    return self;
}

- (void)build {
    SPKPicturePlace([self searchBar], self.canvas, 10.0, 16.0, SPKPictureFree, 8.0);
    SPKPicturePlace([self recentSearch], self.canvas, 64.0, 0.0, SPKPictureFree, 0.0);
    SPKPicturePlace([self trendingSearch], self.canvas, 114.0, 0.0, SPKPictureFree, 0.0);

    _grid = [[SPKPictureGridView alloc] initWithPosts:[SPKPictureContent posts]];
    SPKPictureElement *posts = [[SPKPictureElement alloc] initWithName:@"Posts grid"
                                                               content:[[SPKPicturePart alloc] initWithContent:_grid rows:@[ _rows.postsGrid ]]
                                                                  rows:@[ _rows.postsGrid, _rows.squareGrid ]];
    [posts addSignAtLeading:11.0 top:11.0];
    SPKPicturePlace(posts, self.canvas, 166.0, 0.0, 0.0, 0.0);
}

- (SPKPictureElement *)elementNamed:(NSString *)name content:(UIView *)content row:(SPKSetting *)row {
    return [[SPKPictureElement alloc] initWithName:name content:[[SPKPicturePart alloc] initWithContent:content rows:@[ row ]] rows:@[ row ]];
}

- (UIView *)searchBar {
    UILabel *hint = SPKPictureLabel(@"Search", [UIFont systemFontOfSize:16.0], [SPKUtils SPKColor_InstagramSecondaryText]);
    UIImageView *glass = SPKPictureIcon(@"search", 20.0);
    glass.tintColor = [SPKUtils SPKColor_InstagramSecondaryText];
    UIStackView *field = SPKPictureInset(SPKPictureRow(@[ glass, hint, SPKPictureSpacer() ], 8.0), 44.0, 0.0, 13.0, 0.0);
    field.backgroundColor = [SPKUtils SPKColor_InstagramSecondaryBackground];
    field.layer.cornerRadius = 13.0;
    SPKPictureElement *metaAI = [self elementNamed:@"Meta AI" content:SPKPictureButtonArea(@[ SPKPictureIcon(@"meta_ai", 26.0) ], 48.0) row:_rows.metaAI];
    [metaAI addSignAtTrailing:0.0 top:0.0];
    return SPKPictureRow(@[ field, metaAI ], 6.0);
}

// Someone from the stories tray: the searches themselves are nobody's business.
- (UIView *)recentSearch {
    SPKPicturePerson *person = [SPKPictureContent storyPeople][1];
    UIImageView *remove = SPKPictureIcon(@"xmark", 18.0);
    remove.tintColor = [SPKUtils SPKColor_InstagramSecondaryText];
    SPKPictureElement *recent = [self elementNamed:@"Recent searches" content:SPKPicturePersonRow(person, person.name, person.fullName, remove, 36.0, 7.0, 16.0, 7.0) row:_rows.recentSearches];
    [recent addSignAtLeading:7.0 top:1.0];
    return recent;
}

- (UIView *)trendingSearch {
    UILabel *text = SPKPictureLabel(@"winter market", [UIFont systemFontOfSize:15.0], [SPKUtils SPKColor_InstagramPrimaryText]);
    UIStackView *row = SPKPictureInset(SPKPictureRow(@[ SPKPictureIcon(@"trending", 25.0), text, SPKPictureSpacer() ], 15.0), 46.0, 0.0, 21.0, 0.0);
    SPKPictureElement *trending = [self elementNamed:@"Trending searches" content:row row:_rows.trendingSearches];
    [trending addSignAtLeading:7.0 top:0.0];
    return trending;
}

- (void)refreshAnimated:(BOOL)animated {
    [super refreshAnimated:animated];
    _grid.square = SPKSettingsSwitchRowIsOn(_rows.squareGrid);
    [UIView animateWithDuration:animated ? 0.3 : 0.0 animations:^{
        [self->_grid layoutIfNeeded];
    }];
}

@end
