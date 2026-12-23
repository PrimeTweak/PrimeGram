#import "SPKFeedContent.h"

#import <objc/message.h>

#import "../../Shared/ActionButton/ActionButtonCore.h"
#import "../../Shared/ActionButton/ActionButtonLookupUtils.h"
#import "../../Utils.h"
#import "../SPKPictureSamples.h"

static NSUInteger const kSPKFeedStoryLimit = 6;

@implementation SPKFeedPerson
@end

static SPKFeedPerson *SPKFeedExample(NSString *name, SPKPictureSample sample) {
    SPKFeedPerson *person = [SPKFeedPerson new];
    person.name = name;
    person.sample = SPKPictureSampleImage(sample);
    return person;
}

static SPKFeedPerson *SPKFeedPersonFromUser(id user) {
    NSString *name = SPKObjectForSelector(user, @"username");
    if (![name isKindOfClass:[NSString class]] || name.length == 0)
        return nil;
    SPKFeedPerson *person = [SPKFeedPerson new];
    person.name = name;
    person.pk = [SPKUtils pkFromIGUser:user];
    person.avatarURL = [SPKUtils getBestProfilePictureURLForUser:user].absoluteString;
    return person;
}

// Short enough for four counts to share a row: 248, 1.2K, 34K, 5.6M.
static NSString *SPKFeedCount(id number, NSString *example) {
    double value = [number respondsToSelector:@selector(doubleValue)] ? [number doubleValue] : 0.0;
    if (value < 1.0)
        return example;
    if (value < 1000.0)
        return [NSString stringWithFormat:@"%.0f", value];
    NSString *unit = value < 1000000.0 ? @"K" : @"M";
    double scaled = value / (value < 1000000.0 ? 1000.0 : 1000000.0);
    double shown = scaled < 10.0 ? floor(scaled * 10.0) / 10.0 : floor(scaled);
    return [NSString stringWithFormat:shown < 10.0 && shown != floor(shown) ? @"%.1f%@" : @"%.0f%@", shown, unit];
}

static NSString *SPKFeedAge(id post) {
    id date = SPKObjectForSelector(post, @"takenAtDate") ?: SPKObjectForSelector(post, @"takenAt");
    if ([date isKindOfClass:[NSNumber class]])
        date = [NSDate dateWithTimeIntervalSince1970:[date doubleValue]];
    if (![date isKindOfClass:[NSDate class]])
        return nil;
    NSRelativeDateTimeFormatter *formatter = [NSRelativeDateTimeFormatter new];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US"];
    formatter.unitsStyle = NSRelativeDateTimeFormatterUnitsStyleFull;
    return [formatter localizedStringForDate:date relativeToDate:[NSDate date]];
}

// A carousel has no photo of its own: its first page stands for it.
static NSURL *SPKFeedPhotoURL(id post) {
    return [SPKUtils getPhotoUrlForMedia:post] ?: [SPKUtils getPhotoUrlForMedia:SPKActionButtonCarouselChildren(post).firstObject];
}

static BOOL SPKFeedIsSponsored(id post) {
    SEL selector = @selector(isSponsored);
    return [post respondsToSelector:selector] && ((BOOL (*)(id, SEL))objc_msgSend)(post, selector);
}

@implementation SPKFeedContent

+ (instancetype)loadedContent {
    SPKFeedContent *content = [self new];
    id session = [SPKUtils activeUserSession];
    [content readPostsOfSession:session];
    [content readStoriesOfSession:session];
    return content;
}

- (instancetype)init {
    if ((self = [super init])) {
        _author = SPKFeedExample(@"espresso.bar", SPKPictureSampleCoffee);
        _place = @"Montréal";
        _caption = @"The first one of the day.";
        _age = @"2 hours ago";
        _samplePhoto = SPKPictureSampleImage(SPKPictureSampleCoffee);
        _likes = @"248";
        _comments = @"17";
        _reposts = @"6";
        _shares = @"9";
        _stories = @[
            SPKFeedExample(@"Your story", SPKPictureSampleCoffee), SPKFeedExample(@"mia.cat", SPKPictureSampleCat),
            SPKFeedExample(@"launch.day", SPKPictureSampleRocket), SPKFeedExample(@"deep.sky", SPKPictureSampleStars),
            SPKFeedExample(@"espresso.bar", SPKPictureSampleCoffee)
        ];
        _ad = SPKFeedExample(@"launch.day", SPKPictureSampleRocket);
        _suggestion = SPKFeedExample(@"mia.cat", SPKPictureSampleCat);
    }
    return self;
}

- (void)readPostsOfSession:(id)session {
    NSArray *posts = SPKObjectForSelector(SPKObjectForSelector(session, @"selectedMainFeedViewModel"), @"posts");
    if (![posts isKindOfClass:[NSArray class]])
        return;
    BOOL foundPost = NO, foundAd = NO;
    for (id post in posts) {
        BOOL sponsored = SPKFeedIsSponsored(post);
        if (sponsored ? foundAd : foundPost)
            continue;
        SPKFeedPerson *person = SPKFeedPersonFromUser(SPKObjectForSelector(post, @"user"));
        NSURL *photo = person && !sponsored ? SPKFeedPhotoURL(post) : nil;
        if (person && sponsored) {
            self.ad = person;
            foundAd = YES;
        } else if (photo) {
            [self readPost:post by:person photo:photo];
            foundPost = YES;
        }
        if (foundPost && foundAd)
            return;
    }
}

- (void)readPost:(id)post by:(SPKFeedPerson *)author photo:(NSURL *)photo {
    self.author = author;
    self.photoURL = photo;
    id place = SPKObjectForSelector(SPKObjectForSelector(post, @"location"), @"name");
    self.place = [place isKindOfClass:[NSString class]] ? place : nil;
    NSString *caption = SPKCaptionFromMediaObject(post);
    self.caption = [[caption componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet] componentsJoinedByString:@" "];
    self.age = SPKFeedAge(post);
    self.likes = SPKFeedCount(SPKObjectForSelector(post, @"likeCount"), self.likes);
    self.comments = SPKFeedCount(SPKObjectForSelector(post, @"commentCount"), self.comments);
    self.reposts = SPKFeedCount(SPKObjectForSelector(post, @"mediaRepostCount"), self.reposts);
    self.shares = SPKFeedCount(SPKObjectForSelector(post, @"reshareCount"), self.shares);
}

- (void)readStoriesOfSession:(id)session {
    SPKFeedPerson *me = SPKFeedPersonFromUser(SPKObjectForSelector(session, @"user"));
    NSArray *reels = SPKObjectForSelector(SPKObjectForSelector(session, @"storyDataController"), @"trayReels");
    if (!me || ![reels isKindOfClass:[NSArray class]])
        return;
    me.name = @"Your story";
    NSMutableArray<SPKFeedPerson *> *stories = [NSMutableArray arrayWithObject:me];
    for (id reel in reels) {
        if (stories.count == kSPKFeedStoryLimit)
            break;
        SPKFeedPerson *person = SPKFeedPersonFromUser([SPKUtils getIvarForObj:SPKObjectForSelector(reel, @"owner") name:"_userReelOwner_user"]);
        if (person && ![person.pk isEqualToString:me.pk])
            [stories addObject:person];
    }
    if (stories.count > 1)
        self.stories = stories;
}

@end
