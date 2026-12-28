#import "SPKWhatsNewViewController.h"
#import "../Tweak.h"

@implementation SPKWhatsNewViewController

// New features have an icon each; fixes share the same one.
- (NSArray<SPKPagedSheetPage *> *)buildPages {
    return @[
        [SPKPagedSheetPage pageWithTitle:@"New settings"
                                    body:[NSString stringWithFormat:@"What's new in %@", SPKVersionString]
                                    rows:@[
                                        @{ @"icon": @"feed", @"text": @"Every screen is drawn in its settings: tap what you want to hide" },
                                        @{ @"icon": @"action", @"text": @"The action button has its own page, where you build its menu" },
                                        @{ @"icon": @"home", @"text": @"The tabs are edited on the tab bar itself, and you choose what holding each one opens" },
                                        @{ @"icon": @"search", @"text": @"Search starts with your last changes, everything you changed and every hold gesture" },
                                        @{ @"icon": @"photo", @"text": @"Photos, Gallery, Share and Link are at the top of the action button's menu" },
                                        @{ @"icon": @"eye_off", @"text": @"One Invisible switch over everything people can see of you" },
                                        @{ @"icon": @"filter", @"text": @"Filter and sort the Gallery from the bottom of the screen" },
                                        @{ @"icon": @"trash", @"text": @"Delete Gallery files by type, source or person" },
                                        @{ @"icon": @"list", @"text": @"The same menus on every button PrimeGram adds" },
                                        @{ @"icon": @"notification", @"text": @"Banners look like Instagram's own, with a button to view, retry or cancel" },
                                        @{ @"icon": @"sliders", @"text": @"A banner says what a switch does as you turn it on or off" },
                                    ]],
        [SPKPagedSheetPage pageWithTitle:@"New features"
                                    body:@""
                                    rows:@[
                                        @{ @"icon": @"sparkle_gallery", @"text": @"Import media into the Gallery from Files or a Regram vault" },
                                        @{ @"icon": @"folder", @"text": @"Browse every Gallery file at once, without entering folders" },
                                        @{ @"icon": @"crop", @"text": @"Crop, rotate and flip a video, with finer trimming" },
                                        @{ @"icon": @"instants", @"text": @"Upload any media as an Instant" },
                                        @{ @"icon": @"instants_burst", @"text": @"Browse the Instants you saved, grouped by person" },
                                        @{ @"icon": @"download", @"text": @"Auto-save stories, disappearing photos and Instants as you view them" },
                                        @{ @"icon": @"external_link", @"text": @"Profiles, posts and reels open as real Instagram pages" },
                                    ]],
        [SPKPagedSheetPage pageWithTitle:@"More to explore"
                                    body:@""
                                    rows:@[
                                        @{ @"icon": @"hd_check_filled", @"text": @"Refined photo quality tiers with 4K fetching" },
                                        @{ @"icon": @"folder", @"text": @"Save downloads into a custom Photos album" },
                                        @{ @"icon": @"pinch", @"text": @"Pinch to zoom into videos in the full-screen preview" },
                                        @{ @"icon": @"messages", @"text": @"Refined messages-only mode" },
                                        @{ @"icon": @"story_preview", @"text": @"Hold a chat to read it without being seen" },
                                        @{ @"icon": @"sticker", @"text": @"Upload videos as story stickers from Photos or PrimeGram Gallery" },
                                        @{ @"icon": @"calendar", @"text": @"See a post's date in the action button menu" },
                                        @{ @"icon": @"profile_analyzer", @"text": @"Swipe to delete a single change in Profile analyzer" },
                                        @{ @"icon": @"filter", @"text": @"Sort, filter and search the Gallery picker across folders" },
                                        @{ @"text": @"...and plenty more!" },
                                    ]],
        [SPKPagedSheetPage pageWithTitle:@"Fixes & improvements"
                                    body:@""
                                    rows:@[
                                        @{ @"icon": @"subtract", @"text": @"Fixed a long-standing freeze that made the app crawl after a few screens" },
                                        @{ @"icon": @"subtract", @"text": @"Notifications are now instant and don't duplicate" },
                                        @{ @"icon": @"subtract", @"text": @"Much faster Gallery: instant opening, smoother picker, far less memory" },
                                        @{ @"icon": @"subtract", @"text": @"Story preview and inbox refresh work again on the latest Instagram" },
                                        @{ @"icon": @"subtract", @"text": @"Instants now download/auto-save in full resolution" },
                                        @{ @"icon": @"subtract", @"text": @"Poll votes now stay out of screenshots with the rest of PrimeGram" },
                                        @{ @"icon": @"subtract", @"text": @"Safe mode now explains itself, and offers to turn itself off" },
                                        @{ @"icon": @"subtract", @"text": @"Other bug fixes & UI improvements" },
                                    ]],
    ];
}

- (NSString *)finishButtonTitle {
    return @"Done";
}

- (BOOL)allowsInteractiveDismiss {
    return YES;
}

@end
