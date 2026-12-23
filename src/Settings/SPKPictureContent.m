#import "SPKPictureContent.h"

#import <objc/message.h>

#import "../Shared/ActionButton/ActionButtonCore.h"
#import "../Shared/ActionButton/ActionButtonLookupUtils.h"
#import "../Shared/Messages/SPKDirectHiddenChats.h"
#import "../Utils.h"

static NSUInteger const kSPKPicturePostCount = 6;
static NSUInteger const kSPKPictureStoryPeopleLimit = 7;
static NSUInteger const kSPKPictureChatLimit = 3;
static NSUInteger const kSPKPictureSearchLimit = 40;  // how far into a list to look

@implementation SPKPicturePerson
@end

@implementation SPKPicturePost
@end

#pragma mark - Reading Instagram's models

static NSArray *SPKPictureList(id object, NSString *selectorName) {
    NSArray *list = SPKObjectForSelector(object, selectorName);
    if (![list isKindOfClass:[NSArray class]])
        return @[];
    return [list subarrayWithRange:NSMakeRange(0, MIN(list.count, kSPKPictureSearchLimit))];
}

static NSString *SPKPictureText(id object, NSString *selectorName) {
    id text = SPKObjectForSelector(object, selectorName);
    return [text isKindOfClass:[NSString class]] && [text length] > 0 ? text : nil;
}

static NSNumber *SPKPictureNumber(id object, NSString *selectorName) {
    id number = SPKObjectForSelector(object, selectorName);
    return [number isKindOfClass:[NSNumber class]] ? number : nil;
}

static SPKPicturePerson *SPKPicturePersonFromUser(id user) {
    NSString *name = SPKPictureText(user, @"username");
    if (!name)
        return nil;
    SPKPicturePerson *person = [SPKPicturePerson new];
    person.name = name;
    person.fullName = SPKPictureText(user, @"fullName");
    person.followerCount = SPKPictureNumber(user, @"followerCount");
    person.postCount = SPKPictureNumber(user, @"mediaCount");
    person.pk = [SPKUtils pkFromIGUser:user];
    person.avatarURL = [SPKUtils getBestProfilePictureURLForUser:user].absoluteString;
    return person;
}

NSString *SPKPictureCount(NSNumber *number, NSString *example) {
    double value = number.doubleValue;
    if (value < 1.0)
        return example;
    if (value < 1000.0)
        return [NSString stringWithFormat:@"%.0f", value];
    NSString *unit = value < 1000000.0 ? @"K" : @"M";
    double scaled = value / (value < 1000000.0 ? 1000.0 : 1000000.0);
    double shown = scaled < 10.0 ? floor(scaled * 10.0) / 10.0 : floor(scaled);
    return [NSString stringWithFormat:shown < 10.0 && shown != floor(shown) ? @"%.1f%@" : @"%.0f%@", shown, unit];
}

NSString *SPKPictureProfileCount(NSNumber *number, BOOL exact) {
    double value = number.doubleValue;
    if (exact || value < 10000.0)
        return [NSNumberFormatter localizedStringFromNumber:number numberStyle:NSNumberFormatterDecimalStyle];
    BOOL thousands = value < 1000000.0;
    NSNumber *scaled = @(floor(value / (thousands ? 100.0 : 100000.0)) / 10.0);
    return [[NSNumberFormatter localizedStringFromNumber:scaled numberStyle:NSNumberFormatterDecimalStyle] stringByAppendingString:thousands ? @"K" : @"M"];
}

// A carousel has no photo of its own: its first page stands for it.
static NSURL *SPKPicturePhotoURL(id media) {
    return [SPKUtils getPhotoUrlForMedia:media] ?: [SPKUtils getPhotoUrlForMedia:SPKActionButtonCarouselChildren(media).firstObject];
}

static BOOL SPKPictureFlag(id object, SEL selector) {
    return [object respondsToSelector:selector] && ((BOOL (*)(id, SEL))objc_msgSend)(object, selector);
}

@implementation SPKPictureContent

#pragma mark - Examples

+ (SPKPicturePerson *)exampleNamed:(NSString *)name sample:(SPKPictureSample)sample line:(NSString *)line {
    SPKPicturePerson *person = [SPKPicturePerson new];
    person.name = name;
    person.sample = SPKPictureSampleImage(sample);
    person.line = line;
    return person;
}

+ (SPKPicturePost *)exampleByPersonNamed:(NSString *)name sample:(SPKPictureSample)sample {
    SPKPicturePost *post = [SPKPicturePost new];
    post.author = [self exampleNamed:name sample:sample line:nil];
    post.place = @"Montréal";
    post.samplePhoto = SPKPictureSampleImage(sample);
    post.likes = @"248";
    post.comments = @"17";
    post.reposts = @"6";
    post.shares = @"9";
    post.saves = @"4";
    return post;
}

+ (NSArray<SPKPicturePost *> *)examplePosts {
    return @[
        [self exampleByPersonNamed:@"espresso.bar" sample:SPKPictureSampleCoffee], [self exampleByPersonNamed:@"launch.day" sample:SPKPictureSampleRocket],
        [self exampleByPersonNamed:@"mia.cat" sample:SPKPictureSampleCat], [self exampleByPersonNamed:@"deep.sky" sample:SPKPictureSampleStars],
        [self exampleByPersonNamed:@"espresso.bar" sample:SPKPictureSampleCoffee], [self exampleByPersonNamed:@"launch.day" sample:SPKPictureSampleRocket]
    ];
}

#pragma mark - Posts

+ (NSArray *)feedMedia {
    return SPKPictureList(SPKObjectForSelector([SPKUtils activeUserSession], @"selectedMainFeedViewModel"), @"posts");
}

+ (SPKPicturePost *)postFromMedia:(id)media {
    if (SPKPictureFlag(media, @selector(isSponsored)))
        return nil;
    SPKPicturePerson *author = SPKPicturePersonFromUser(SPKObjectForSelector(media, @"user"));
    NSURL *photo = author ? SPKPicturePhotoURL(media) : nil;
    if (!photo)
        return nil;
    SPKPicturePost *post = [self exampleByPersonNamed:author.name sample:SPKPictureSampleCoffee];
    post.author = author;
    post.photoURL = photo;
    post.place = SPKPictureText(SPKObjectForSelector(media, @"location"), @"name");
    post.likes = SPKPictureCount(SPKPictureNumber(media, @"likeCount"), post.likes);
    post.comments = SPKPictureCount(SPKPictureNumber(media, @"commentCount"), post.comments);
    post.reposts = SPKPictureCount(SPKPictureNumber(media, @"mediaRepostCount"), post.reposts);
    post.shares = SPKPictureCount(SPKPictureNumber(media, @"reshareCount"), post.shares);
    post.saves = SPKPictureCount(SPKPictureNumber(media, @"saveCount"), post.saves);
    return post;
}

+ (NSArray<SPKPicturePost *> *)posts {
    NSMutableArray<SPKPicturePost *> *posts = [NSMutableArray array];
    for (id media in [self feedMedia]) {
        SPKPicturePost *post = [self postFromMedia:media];
        if (post)
            [posts addObject:post];
        if (posts.count == kSPKPicturePostCount)
            return posts;
    }
    [posts addObjectsFromArray:[self examplePosts]];
    return [posts subarrayWithRange:NSMakeRange(0, kSPKPicturePostCount)];
}

+ (SPKPicturePost *)reel {
    for (id media in [self feedMedia]) {
        SPKPicturePost *post = SPKObjectForSelector(media, @"video") ? [self postFromMedia:media] : nil;
        if (post)
            return post;
    }
    for (id media in [self feedMedia]) {
        SPKPicturePost *post = [self postFromMedia:media];
        if (post)
            return post;
    }
    return [self examplePosts][1];
}

+ (SPKPicturePerson *)advertiser {
    for (id media in [self feedMedia]) {
        SPKPicturePerson *person = SPKPictureFlag(media, @selector(isSponsored)) ? SPKPicturePersonFromUser(SPKObjectForSelector(media, @"user")) : nil;
        if (person)
            return person;
    }
    return [self exampleNamed:@"launch.day" sample:SPKPictureSampleRocket line:nil];
}

+ (SPKPicturePerson *)commenter {
    for (id media in [self feedMedia]) {
        for (id comment in SPKPictureList(media, @"computedPreviewComments")) {
            SPKPicturePerson *person = SPKPicturePersonFromUser(SPKObjectForSelector(comment, @"user"));
            person.line = SPKPictureText(comment, @"text");
            if (person.line)
                return person;
        }
    }
    return [self exampleNamed:@"mia.cat" sample:SPKPictureSampleCat line:@"Best one so far"];
}

#pragma mark - Stories

+ (NSArray *)trayReels {
    return SPKPictureList(SPKObjectForSelector([SPKUtils activeUserSession], @"storyDataController"), @"trayReels");
}

+ (SPKPicturePost *)story {
    NSString *myPK = [SPKUtils pkFromIGUser:SPKObjectForSelector([SPKUtils activeUserSession], @"user")];
    for (id reel in [self trayReels]) {
        // The owner of a story is the user, or a group without a username.
        SPKPicturePerson *author = SPKPicturePersonFromUser(SPKObjectForSelector(reel, @"owner"));
        if (!author || [author.pk isEqualToString:myPK] || SPKPictureFlag(reel, @selector(isSponsored)))
            continue;
        id item = SPKPictureList(reel, @"items").firstObject;
        NSURL *photo = SPKPicturePhotoURL(item) ?: SPKPicturePhotoURL(SPKObjectForSelector(item, @"media"));
        if (!photo)
            continue;
        SPKPicturePost *story = [self examplePosts].firstObject;
        story.author = author;
        story.photoURL = photo;
        return story;
    }
    return [self examplePosts].firstObject;
}

+ (NSArray<SPKPicturePerson *> *)storyPeople {
    SPKPicturePerson *me = SPKPicturePersonFromUser(SPKObjectForSelector([SPKUtils activeUserSession], @"user"));
    NSMutableArray<SPKPicturePerson *> *people = [NSMutableArray array];
    for (id reel in me ? [self trayReels] : @[]) {
        SPKPicturePerson *person = SPKPicturePersonFromUser(SPKObjectForSelector(reel, @"owner"));
        if (person && ![person.pk isEqualToString:me.pk])
            [people addObject:person];
        if (people.count == kSPKPictureStoryPeopleLimit - 1)
            break;
    }
    if (people.count > 0) {
        [people insertObject:me atIndex:0];
        return people;
    }
    return @[
        [self exampleNamed:@"espresso.bar" sample:SPKPictureSampleCoffee line:@"Hello!"], [self exampleNamed:@"deep.sky" sample:SPKPictureSampleStars line:@"At the lake"],
        [self exampleNamed:@"launch.day" sample:SPKPictureSampleRocket line:@"New reel"], [self exampleNamed:@"mia.cat" sample:SPKPictureSampleCat line:nil],
        [self exampleNamed:@"espresso.bar" sample:SPKPictureSampleCoffee line:nil], [self exampleNamed:@"blue.sky" sample:SPKPictureSampleRocket line:nil]
    ];
}

#pragma mark - Chats

// Only plain one to one chats: a hidden, locked, archived or requested one stays private.
static BOOL SPKPictureChatCanShow(id thread, id metadata, SPKPicturePerson *person) {
    if (!metadata || !person.pk || SPKPictureFlag(metadata, @selector(isGroup)) || SPKPictureFlag(metadata, NSSelectorFromString(@"isArchived")) ||
        SPKPictureFlag(metadata, NSSelectorFromString(@"isMessageRequest")) || SPKObjectForSelector(metadata, @"hiddenChatInfo"))
        return NO;
    SEL lockStatus = NSSelectorFromString(@"lockStatus");
    if ([metadata respondsToSelector:lockStatus] && ((NSInteger (*)(id, SEL))objc_msgSend)(metadata, lockStatus) != 0)
        return NO;
    return !SPKDirectHiddenChatListContainsThreadId(SPKPictureText(thread, @"threadId")) &&
           !SPKDirectHiddenChatListContainsParticipants(@[ person.pk ], NO);
}

+ (NSArray<SPKPicturePerson *> *)chatPeople {
    id threadSet = SPKObjectForSelector(SPKObjectForSelector([SPKUtils activeUserSession], @"directRepo"), @"publishedThreadSet");
    NSArray *threads = [SPKUtils getIvarForObj:threadSet name:"_sortedThreads"];
    NSMutableArray<SPKPicturePerson *> *people = [NSMutableArray array];
    for (id thread in [threads isKindOfClass:[NSArray class]] ? threads : @[]) {
        id metadata = SPKObjectForSelector(thread, @"metadata");
        NSArray *users = SPKPictureList(metadata, @"users");
        SPKPicturePerson *person = users.count == 1 ? SPKPicturePersonFromUser(users.firstObject) : nil;
        if (!person || !SPKPictureChatCanShow(thread, metadata, person))
            continue;
        [people addObject:person];
        if (people.count == kSPKPictureChatLimit)
            break;
    }
    [people addObjectsFromArray:@[
        [self exampleNamed:@"mia.cat" sample:SPKPictureSampleCat line:@"See you at 6? · 2h"],
        [self exampleNamed:@"launch.day" sample:SPKPictureSampleRocket line:@"Sent a reel · 5h"],
        [self exampleNamed:@"deep.sky" sample:SPKPictureSampleStars line:@"Seen · 1d"]
    ]];
    return [people subarrayWithRange:NSMakeRange(0, kSPKPictureChatLimit)];
}

@end
