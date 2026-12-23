#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Someone drawn by the Feed picture.
@interface SPKFeedPerson : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy, nullable) NSString *pk;
@property (nonatomic, copy, nullable) NSString *avatarURL;
/// Shown while the profile picture is missing.
@property (nonatomic, strong, nullable) UIImage *sample;
@end

/// What the Feed picture is filled with: the first post and the stories of the feed already
/// loaded by Instagram. Whatever is missing keeps its example value.
@interface SPKFeedContent : NSObject

@property (nonatomic, strong) SPKFeedPerson *author;
@property (nonatomic, copy, nullable) NSString *place;
@property (nonatomic, copy, nullable) NSString *caption;
@property (nonatomic, copy, nullable) NSString *age;
@property (nonatomic, strong, nullable) NSURL *photoURL;
/// Stands in when there is no photo, or it cannot be loaded.
@property (nonatomic, strong, nullable) UIImage *samplePhoto;

@property (nonatomic, copy) NSString *likes;
@property (nonatomic, copy) NSString *comments;
@property (nonatomic, copy) NSString *reposts;
@property (nonatomic, copy) NSString *shares;

@property (nonatomic, copy) NSArray<SPKFeedPerson *> *stories;
@property (nonatomic, strong) SPKFeedPerson *ad;
@property (nonatomic, strong) SPKFeedPerson *suggestion;

+ (instancetype)loadedContent;

@end

NS_ASSUME_NONNULL_END
