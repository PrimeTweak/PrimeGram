#import <UIKit/UIKit.h>

#import "SPKPictureSamples.h"

NS_ASSUME_NONNULL_BEGIN

/// Someone drawn by a settings picture.
@interface SPKPicturePerson : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy, nullable) NSString *fullName;
/// A few words of theirs: a comment, a note, the last message of a chat.
@property (nonatomic, copy, nullable) NSString *line;
@property (nonatomic, strong, nullable) NSNumber *followerCount;
@property (nonatomic, strong, nullable) NSNumber *postCount;
@property (nonatomic, copy, nullable) NSString *pk;
@property (nonatomic, copy, nullable) NSString *avatarURL;
/// Shown while the profile picture is missing.
@property (nonatomic, strong, nullable) UIImage *sample;
@end

/// A post, a reel or a story drawn by a settings picture.
@interface SPKPicturePost : NSObject
@property (nonatomic, strong) SPKPicturePerson *author;
@property (nonatomic, copy, nullable) NSString *place;
@property (nonatomic, strong, nullable) NSURL *photoURL;
/// Stands in when there is no photo, or it cannot be loaded.
@property (nonatomic, strong, nullable) UIImage *samplePhoto;
@property (nonatomic, copy) NSString *likes;
@property (nonatomic, copy) NSString *comments;
@property (nonatomic, copy) NSString *reposts;
@property (nonatomic, copy) NSString *shares;
@property (nonatomic, copy) NSString *saves;
@end

/// What the settings pictures are filled with: what Instagram has already loaded for this
/// account. Examples take the place of whatever is missing.
@interface SPKPictureContent : NSObject

/// Six posts of the feed, without its ads.
+ (NSArray<SPKPicturePost *> *)posts;
/// The first video of the feed, or its first post.
+ (SPKPicturePost *)reel;
/// The first story of the tray that has a photo.
+ (SPKPicturePost *)story;
/// The account in use, then the people of the stories tray.
+ (NSArray<SPKPicturePerson *> *)storyPeople;
/// The people of the three latest chats. Hidden and locked chats never show.
+ (NSArray<SPKPicturePerson *> *)chatPeople;
/// Someone who commented on the first post, with the comment as their line.
+ (SPKPicturePerson *)commenter;
+ (SPKPicturePerson *)advertiser;

+ (SPKPicturePerson *)exampleNamed:(NSString *)name sample:(SPKPictureSample)sample line:(nullable NSString *)line;

@end

/// Short enough for several counts to share a row: 248, 1.2K, 34K, 5.6M.
NSString *SPKPictureCount(NSNumber *_Nullable number, NSString *example);
/// As a profile writes its numbers: 1,284, 12.4K, 2.4M. `exact` keeps every digit.
NSString *SPKPictureProfileCount(NSNumber *number, BOOL exact);

NS_ASSUME_NONNULL_END
