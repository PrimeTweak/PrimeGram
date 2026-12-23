#import <objc/runtime.h>

#import "../../AssetUtils.h"
#import "../../Shared/Messages/SPKDirectReflection.h"
#import "../../Utils.h"

// The round picture that stands for nobody.
static UIImage *SPKBannerNeutralPicture(void) {
    CGSize size = CGSizeMake(40.0, 40.0);
    UIImage *person = [SPKAssetUtils instagramIconNamed:@"user" pointSize:24.0];
    return [[[UIGraphicsImageRenderer alloc] initWithSize:size] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [UIColor.tertiarySystemFillColor setFill];
        [[UIBezierPath bezierPathWithOvalInRect:(CGRect){CGPointZero, size}] fill];
        CGRect frame = CGRectMake((size.width - person.size.width) / 2.0, (size.height - person.size.height) / 2.0, person.size.width, person.size.height);
        [[person imageWithTintColor:UIColor.secondaryLabelColor renderingMode:UIImageRenderingModeAlwaysOriginal] drawInRect:frame];
    }];
}

// Instagram's picture for a banner is one of several kinds; the fourth holds an image as is.
static id SPKBannerNeutralImage(id original) {
    Class imageClass = NSClassFromString(@"IGNotificationBarImage");
    if (!imageClass || !class_getInstanceVariable(imageClass, "_subtype") || !class_getInstanceVariable(imageClass, "_iconImage_image"))
        return original;
    id image = [imageClass new];
    [image setValue:@3 forKey:@"subtype"];
    [image setValue:SPKBannerNeutralPicture() forKey:@"iconImage_image"];
    return image;
}

static NSAttributedString *SPKBannerText(NSString *text, NSAttributedString *model) {
    NSDictionary *attributes = model.length > 0 ? [model attributesAtIndex:0 effectiveRange:NULL] : nil;
    return [[NSAttributedString alloc] initWithString:text attributes:attributes];
}

static NSAttributedString *SPKBannerTextWithoutName(NSAttributedString *text, NSString *name) {
    if (name.length == 0 || text.length == 0)
        return text;
    // As a whole word only.
    NSString *pattern = [NSString stringWithFormat:@"(?<!\\w)%@(?!\\w)", [NSRegularExpression escapedPatternForString:name]];
    NSMutableAttributedString *hidden = [text mutableCopy];
    [hidden.mutableString replaceOccurrencesOfString:pattern withString:@"Someone" options:NSRegularExpressionSearch range:NSMakeRange(0, hidden.length)];
    return hidden;
}

static BOOL SPKBannerIsForMessage(id options) {
    return SPKDirectStringValue(SPKDirectValueForSelectorNamed(options, @"threadId")) != nil ||
           [SPKDirectStringValue(SPKDirectValueForSelectorNamed(options, @"notificationCategory")) hasPrefix:@"direct"];
}

%group SPKInstagramBannerHooks

%hook IGNotificationBar
- (void)showWithImage:(id)image attributedTitle:(NSAttributedString *)title attributedSubtitle:(NSAttributedString *)subtitle attributedBody:(NSAttributedString *)body module:(id)module actionSource:(NSUInteger)source options:(id)options block:(id)block notificationHandler:(id)handler onImpression:(id)onImpression {
    if (options && [SPKUtils getBoolPref:@"notifs_ig_mute_sound"])
        [options setValue:nil forKey:@"soundFileName"];

    BOOL message = SPKBannerIsForMessage(options);
    if (message && [SPKUtils getBoolPref:@"notifs_ig_hide_text"]) {
        body = SPKBannerText(@"New message", body);
        for (NSString *key in @[ @"mediaThumbnailURL", @"mediaThumbnailImage", @"mediaThumbnailStackURLs" ])
            [options setValue:nil forKey:key];
    }
    if (message && [SPKUtils getBoolPref:@"notifs_ig_hide_sender"]) {
        body = SPKBannerTextWithoutName(body, title.string);
        body = SPKBannerTextWithoutName(body, SPKDirectStringValue(SPKDirectValueForSelectorNamed(options, @"senderName")));
        title = SPKBannerText(@"Instagram", title);
        subtitle = nil;
        image = SPKBannerNeutralImage(image);
    }
    %orig(image, title, subtitle, body, module, source, options, block, handler, onImpression);
}
%end

%end

void SPKInstallInstagramBannerHooksIfEnabled(void) {
    if (![SPKUtils getBoolPref:@"notifs_ig_hide_sender"] && ![SPKUtils getBoolPref:@"notifs_ig_hide_text"] &&
        ![SPKUtils getBoolPref:@"notifs_ig_mute_sound"])
        return;

    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKInstagramBannerHooks);
    });
}
