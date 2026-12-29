// Temporary. Copies what happens to a tap on the names or the pictures at the top of a post:
// the view that gets it, the gesture that takes it and the screen that opens.

#import <objc/message.h>
#import <objc/runtime.h>
#import <substrate.h>

#import "../../App/SPKCore.h"
#import "../../Shared/UI/SPKNotificationCenter.h"
#import "../../Utils.h"

// Leaves Instagram the time to open something.
static const NSTimeInterval kSPKTapReportDelay = 1.6;
// One for the names, one for the pictures.
static const NSUInteger kSPKTapReportsKept = 2;
// A tap that iOS never ends is forgotten.
static const NSTimeInterval kSPKTapReportLimit = 10.0;

static __weak UITouch *sTapTouch;
static BOOL sTapRecording;
static CFTimeInterval sTapStart;
static CGPoint sTapPoint;
static CGFloat sTapDistance;
static NSUInteger sTapNumber;
static NSMutableString *sTapText;
static NSMutableArray<NSString *> *sTapEvents;
static NSMutableArray<NSString *> *sTapReports;

#pragma mark - Words

static NSString *SPKTapName(id object) {
    if (!object)
        return @"nil";
    if ([object isKindOfClass:NSString.class] || [object isKindOfClass:NSURL.class] || [object isKindOfClass:NSNumber.class]) {
        NSString *text = [object description];
        return text.length > 160 ? [[text substringToIndex:160] stringByAppendingString:@"…"] : text;
    }
    NSString *name = NSStringFromClass(object_getClass(object));
    if ([object isKindOfClass:UINavigationController.class])
        return [NSString stringWithFormat:@"%@[%@]", name, SPKTapName(((UINavigationController *)object).topViewController)];
    return name;
}

static NSString *SPKTapRect(CGRect rect) {
    return [NSString stringWithFormat:@"(%.0f %.0f %.0f %.0f)", rect.origin.x, rect.origin.y, rect.size.width, rect.size.height];
}

static NSString *SPKTapView(UIView *view) {
    if (!view)
        return @"nil";
    NSMutableString *text = [NSMutableString stringWithFormat:@"%@ %@", SPKTapName(view), SPKTapRect([view convertRect:view.bounds toView:nil])];
    if (view.hidden)
        [text appendString:@" hidden"];
    if (view.alpha < 1.0)
        [text appendFormat:@" alpha=%.2f", view.alpha];
    if (!view.userInteractionEnabled)
        [text appendString:@" no-touches"];
    if (view.accessibilityIdentifier.length > 0)
        [text appendFormat:@" id=%@", view.accessibilityIdentifier];
    return text;
}

// The description of iOS already names the target and the options that are not the usual ones.
static NSString *SPKTapGesture(UIGestureRecognizer *gesture) {
    static NSRegularExpression *addresses;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        addresses = [NSRegularExpression regularExpressionWithPattern:@":? ?0x[0-9a-fA-F]+|\\s*\\n\\s*" options:0 error:nil];
    });
    NSString *text = gesture.description ?: @"";
    text = [addresses stringByReplacingMatchesInString:text options:0 range:NSMakeRange(0, text.length) withTemplate:@""];
    return [NSString stringWithFormat:@"%@ delegate=%@", text, SPKTapName(gesture.delegate)];
}

static void SPKTapNote(NSString *line) {
    [sTapEvents addObject:[NSString stringWithFormat:@"%5.0f ms  %@", (CACurrentMediaTime() - sTapStart) * 1000.0, line]];
}

#pragma mark - Methods followed during the tap

static NSString *SPKTapArgument(uintptr_t value, NSString *type) {
    if ([type hasPrefix:@"@?"])
        return value ? @"block" : @"no block";
    if ([type hasPrefix:@"@"] || [type hasPrefix:@"#"])
        return SPKTapName((__bridge id)(void *)value);
    if ([type hasPrefix:@":"])
        return value ? NSStringFromSelector((SEL)(void *)value) : @"nil";
    if ([type hasPrefix:@"B"] || [type hasPrefix:@"c"])
        return (value & 0xFF) ? @"YES" : @"NO";
    return [NSString stringWithFormat:@"%lld", (long long)value];
}

static BOOL SPKTapClassHasMethod(Class cls, SEL selector) {
    unsigned int count = 0;
    Method *methods = class_copyMethodList(cls, &count);
    BOOL found = NO;
    for (unsigned int i = 0; i < count && !found; i++)
        found = method_getName(methods[i]) == selector;
    free(methods);
    return found;
}

typedef uintptr_t (*SPKTapOriginal)(id, SEL, uintptr_t, uintptr_t, uintptr_t, uintptr_t, uintptr_t, uintptr_t);

// Notes each call, then runs Instagram's own code. Only for methods without decimal numbers or
// structures, which travel in other registers.
static void SPKTapFollow(const char *className, const char *selectorName) {
    Class cls = objc_getClass(className);
    SEL selector = sel_registerName(selectorName);
    if (!cls || !SPKTapClassHasMethod(cls, selector))
        return;
    Method method = class_getInstanceMethod(cls, selector);
    unsigned int count = method_getNumberOfArguments(method);
    if (count > 8)
        return;
    NSMutableArray<NSString *> *types = [NSMutableArray array];
    for (unsigned int i = 2; i <= count; i++) {
        char *raw = i < count ? method_copyArgumentType(method, i) : method_copyReturnType(method);
        NSString *type = raw ? @(raw) : @"?";
        free(raw);
        if ([type hasPrefix:@"d"] || [type hasPrefix:@"f"] || [type hasPrefix:@"{"])
            return;
        if (i < count)
            [types addObject:type];
    }

    IMP *original = (IMP *)calloc(1, sizeof(IMP));
    uintptr_t (^replacement)(id, uintptr_t, uintptr_t, uintptr_t, uintptr_t, uintptr_t, uintptr_t) =
        ^uintptr_t(id target, uintptr_t a, uintptr_t b, uintptr_t c, uintptr_t d, uintptr_t e, uintptr_t f) {
            if (sTapRecording && NSThread.isMainThread) {
                const uintptr_t values[] = {a, b, c, d, e, f};
                NSMutableArray<NSString *> *arguments = [NSMutableArray array];
                for (NSUInteger i = 0; i < types.count; i++)
                    [arguments addObject:SPKTapArgument(values[i], types[i])];
                SPKTapNote([NSString stringWithFormat:@"%@ %@ (%@)", SPKTapName(target), NSStringFromSelector(selector), [arguments componentsJoinedByString:@", "]]);
            }
            return ((SPKTapOriginal)*original)(target, selector, a, b, c, d, e, f);
        };
    MSHookMessageEx(cls, selector, imp_implementationWithBlock(replacement), original);
}

static void (*orig_tapGesture_setState)(UIGestureRecognizer *, SEL, NSInteger);
static void hook_tapGesture_setState(UIGestureRecognizer *self, SEL _cmd, NSInteger state) {
    if (sTapRecording && NSThread.isMainThread && state != self.state) {
        NSArray<NSString *> *names = @[ @"", @"began", @"", @"recognized", @"cancelled", @"" ];
        NSString *name = state >= 0 && state < (NSInteger)names.count ? names[state] : @"";
        if (name.length > 0)
            SPKTapNote([NSString stringWithFormat:@"GESTURE %@: %@", name, SPKTapGesture(self)]);
    }
    orig_tapGesture_setState(self, _cmd, state);
}

static void SPKTapFollowEverything(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        const char *methods[][2] = {
            // The text, the pictures and the buttons.
            {"IGCoreTextView", "touchesBegan:withEvent:"},
            {"IGCoreTextView", "touchesEnded:withEvent:"},
            {"IGCoreTextView", "touchesCancelled:withEvent:"},
            {"IGCoreTextView", "_handleGestureRecognizer:"},
            {"IGCoreTextView", "_handleLongTap"},
            {"IGSimpleButton", "touchesBegan:withEvent:"},
            {"IGSimpleButton", "touchesEnded:withEvent:"},
            {"IGSimpleButton", "touchesCancelled:withEvent:"},
            {"IGStoryFacepileView", "_combinedProfilePicButtontapped"},
            {"IGStoryFacepileView", "profilePictureTapped:"},
            {"UIControl", "sendAction:to:forEvent:"},
            // The top of the post.
            {"IGFeedItemHeaderCoreTextView", "coreTextView:didTapOnString:URL:"},
            {"IGFeedItemHeader", "headerCoreTextView:didTapOnUsername:URL:"},
            {"IGFeedItemHeader", "coreTextView:didTapOnString:URL:"},
            {"IGFeedItemHeader", "coreTextViewDidTapOnNonLinkedString:touchEvent:"},
            {"IGFeedItemHeader", "onCollabFacepileExpandedTap"},
            {"IGFeedItemHeader", "openCollabBottomSheetFromFacepile"},
            {"IGFeedItemHeader", "storyFacepileView:didTapProfilePictureWithUserPk:"},
            {"IGFeedItemHeader", "_didTapAvatar"},
            {"IGFeedItemHeader", "didTapAvatarView:"},
            {"IGFeedItemHeader", "_onUserTapped"},
            {"IGFeedItemHeader", "_onFirstRowTapped"},
            // What the post answers.
            {"IGFeedItemHeaderController", "feedItemHeaderDidTapUser:"},
            {"IGFeedItemHeaderController", "feedItemHeaderDidTapSpecificUser:didTapSpecificUsername:targetView:isSponsoredPartnershipDualHeaderFormat:"},
            {"IGFeedItemHeaderController", "feedItemHeaderDidTapOnAvatar:"},
            {"IGFeedItemHeaderController", "feedItemHeader:didTapOnURL:"},
            {"IGFeedItemHeaderController", "feedItemHeader:didTapOnURL:tagsListDelegate:"},
            {"IGFeedItemHeaderController", "_openTagsListWithURL:tagsListDelegate:"},
            {"IGFeedItemHeaderController", "_didTapUser:media:"},
            {"_TtC31IGFeedItemHeaderControllerSwift31IGFeedItemHeaderControllerSwift", "feedItemHeaderDidTapUser:"},
            {"_TtC31IGFeedItemHeaderControllerSwift31IGFeedItemHeaderControllerSwift", "feedItemHeaderDidTapSpecificUser:didTapSpecificUsername:targetView:isSponsoredPartnershipDualHeaderFormat:"},
            {"_TtC31IGFeedItemHeaderControllerSwift31IGFeedItemHeaderControllerSwift", "feedItemHeaderDidTapOnAvatar:"},
            {"_TtC31IGFeedItemHeaderControllerSwift31IGFeedItemHeaderControllerSwift", "feedItemHeader:didTapOnURL:"},
            {"_TtC31IGFeedItemHeaderControllerSwift31IGFeedItemHeaderControllerSwift", "feedItemHeader:didTapOnURL:tagsListDelegate:"},
            // What opens.
            {"_TtC16IGFeedNavigation22IGFeedNavigationHelper", "handleTapWithURL:"},
            {"_TtC16IGFeedNavigation22IGFeedNavigationHelper", "handleTapWithURL:tagsListDelegate:"},
            {"_TtC16IGFeedNavigation22IGFeedNavigationHelper", "handleUserScopedIntent:"},
            {"_TtC16IGFeedNavigation22IGFeedNavigationHelper", "presentCollaborationBottomSheetWithClickPoint:tagsListDelegate:"},
            {"_TtC16IGFeedNavigation22IGFeedNavigationHelper", "presentControllerForUser:entryTrigger:preselectedTab:isFromFanClubContentPreview:"},
            {"IGUserIntentHandler", "handleUserScopedIntent:withDesignatedController:"},
            {"UIViewController", "presentViewController:animated:completion:"},
            {"UIViewController", "dismissViewControllerAnimated:completion:"},
            {"UIViewController", "viewWillAppear:"},
            {"UIViewController", "viewDidAppear:"},
            {"UINavigationController", "pushViewController:animated:"},
        };
        for (size_t i = 0; i < sizeof(methods) / sizeof(methods[0]); i++)
            SPKTapFollow(methods[i][0], methods[i][1]);
        MSHookMessageEx(UIGestureRecognizer.class, @selector(setState:), (IMP)hook_tapGesture_setState, (IMP *)&orig_tapGesture_setState);
    });
}

#pragma mark - The post under the finger

static NSArray<UIWindow *> *SPKTapWindows(void) {
    NSMutableArray<UIWindow *> *windows = [NSMutableArray array];
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if ([scene isKindOfClass:UIWindowScene.class])
            [windows addObjectsFromArray:((UIWindowScene *)scene).windows];
    }
    return windows.reverseObjectEnumerator.allObjects;
}

// The top of a post at this point, in any window, so one covered by something else is found
// too.
static UIView *SPKTapHeaderAtPoint(CGPoint point) {
    Class headerClass = objc_getClass("IGFeedItemHeader");
    UIView *other = nil;
    for (UIWindow *window in SPKTapWindows()) {
        if (window.hidden || window.alpha < 0.01)
            continue;
        NSMutableArray<UIView *> *stack = [NSMutableArray arrayWithObject:window];
        while (stack.count > 0) {
            UIView *view = stack.lastObject;
            [stack removeLastObject];
            if (view.hidden || view.alpha < 0.01)
                continue;
            BOOL isHeader = headerClass && [view isKindOfClass:headerClass];
            if (isHeader || [NSStringFromClass(view.class) containsString:@"FeedHeader"]) {
                CGRect frame = [view convertRect:view.bounds toView:nil];
                if (CGRectContainsPoint(CGRectInset(frame, 0.0, -12.0), point)) {
                    if (isHeader)
                        return view;
                    other = view;
                }
            }
            [stack addObjectsFromArray:view.subviews];
        }
    }
    return other;
}

#pragma mark - What it looks like when the finger lands

static id SPKTapValue(id object, NSString *key) {
    if (![object respondsToSelector:NSSelectorFromString(key)])
        return nil;
    return [object valueForKey:key];
}

static UIView *SPKTapLoadedView(id header, NSString *key) {
    id lazyView = SPKTapValue(header, key);
    id view = [lazyView isKindOfClass:UIView.class] ? lazyView : SPKTapValue(lazyView, @"viewIfLoaded");
    return [view isKindOfClass:UIView.class] ? view : nil;
}

static NSString *SPKTapStoredRect(id object, const char *name) {
    Ivar ivar = class_getInstanceVariable(object_getClass(object), name);
    if (!ivar)
        return @"none";
    CGRect rect;
    memcpy(&rect, (const char *)(__bridge void *)object + ivar_getOffset(ivar), sizeof(rect));
    return SPKTapRect(rect);
}

static void SPKTapDescribeText(UIView *headerText) {
    id textView = [SPKUtils getIvarForObj:headerText name:"$__lazy_storage_$_coreTextView"];
    if (![textView isKindOfClass:UIView.class])
        return;
    [sTapText appendFormat:@"  text %@ handler=%@ padding=%@\n", SPKTapView(textView), SPKTapName(SPKTapValue(textView, @"linkHandler")), SPKTapValue(textView, @"tapPadding")];
    NSAttributedString *string = SPKTapValue(SPKTapValue(textView, @"styledString"), @"attributedString");
    if (![string isKindOfClass:NSAttributedString.class])
        return;
    [string enumerateAttributesInRange:NSMakeRange(0, string.length)
                               options:0
                            usingBlock:^(NSDictionary<NSAttributedStringKey, id> *attributes, NSRange range, __unused BOOL *stop) {
                                for (NSAttributedStringKey key in attributes) {
                                    NSString *lower = key.lowercaseString;
                                    if ([lower containsString:@"link"] || [lower containsString:@"url"])
                                        [sTapText appendFormat:@"    \"%@\" %@=%@\n", [string.string substringWithRange:range], key, SPKTapName(attributes[key])];
                                }
                            }];
}

static void SPKTapDescribeHeader(UIView *header) {
    [sTapText appendFormat:@"\nTOP OF THE POST\n  boundaryTestMaxX=%@ frames=%@ / %@ gap=%@ swift=%d delegate=%@\n",
                           SPKTapValue(header, @"boundaryTestMaxX"),
                           SPKTapValue(header, @"swiftProfilePictureAndLabelsFrame"),
                           SPKTapStoredRect(header, "_profilePictureAndLabelsFrame"),
                           SPKTapValue(header, @"touchStartedInGap"),
                           ((BOOL (*)(id, SEL, NSUInteger))objc_msgSend)(objc_getClass("_TtC26IGSwiftMigrationExperiment26IGSwiftMigrationExperiment"), sel_registerName("isSwiftMigrationEnabledWithParam:"), 67),
                           SPKTapName([SPKUtils getIvarForObj:header name:"_delegate"])];
    for (NSString *key in @[ @"lazyHeaderCoreTextView", @"lazyAvatar", @"avatarWithActiveIndicator", @"lazyCollabFacepileView", @"lazyBubbleFacepileView", @"lazyCollabFacepileExpandedTapButton" ]) {
        UIView *view = SPKTapLoadedView(header, key);
        if (!view)
            continue;
        [sTapText appendFormat:@"  %@: %@ padding=%@\n", key, SPKTapView(view), SPKTapValue(view, @"tapPadding")];
        if ([view isKindOfClass:UIControl.class]) {
            UIControl *control = (UIControl *)view;
            for (id target in control.allTargets)
                [sTapText appendFormat:@"    enabled=%d %@ %@\n", control.enabled, SPKTapName(target), [[control actionsForTarget:target forControlEvent:UIControlEventTouchUpInside] componentsJoinedByString:@","]];
        }
        if ([key isEqualToString:@"lazyHeaderCoreTextView"])
            SPKTapDescribeText(view);
    }
    for (UIView *view in header.subviews) {
        if (!view.hidden && CGRectContainsPoint([view convertRect:view.bounds toView:nil], sTapPoint))
            [sTapText appendFormat:@"  under the finger: %@\n", SPKTapView(view)];
    }
}

static void SPKTapDescribeStart(UITouch *touch, UIView *header, UIEvent *event) {
    [sTapText appendFormat:@"TAP REPORT %lu · PrimeGram %@ · Instagram %@ · iOS %@\nPoint %.0f,%.0f in %@\n",
                           (unsigned long)sTapNumber,
                           [NSUserDefaults.standardUserDefaults boolForKey:@"tools_disable_all"] ? @"Off" : @"On",
                           [SPKUtils IGVersionString], UIDevice.currentDevice.systemVersion, sTapPoint.x, sTapPoint.y, SPKTapName(touch.window)];

    [sTapText appendString:@"\nWINDOWS, front to back\n"];
    for (UIWindow *window in SPKTapWindows())
        [sTapText appendFormat:@"  %@ level=%.0f key=%d root=%@ gives=%@\n", SPKTapView(window), window.windowLevel, window.isKeyWindow, SPKTapName(window.rootViewController), SPKTapName([window hitTest:sTapPoint withEvent:event])];

    [sTapText appendString:@"\nVIEW THAT GETS THE TAP, then its parents (+ gesture that follows the tap, - gesture that does not)\n"];
    for (UIView *view = touch.view; view; view = view.superview) {
        [sTapText appendFormat:@"  %@\n", SPKTapView(view)];
        for (UIGestureRecognizer *gesture in view.gestureRecognizers)
            [sTapText appendFormat:@"    %@ %@\n", [touch.gestureRecognizers containsObject:gesture] ? @"+" : @"-", SPKTapGesture(gesture)];
    }

    [sTapText appendString:@"\nFROM THE TOP OF THE POST TO THE LIST\n"];
    for (UIView *view = header; view && ![view isKindOfClass:UICollectionView.class]; view = view.superview) {
        CGPoint point = [view convertPoint:sTapPoint fromView:nil];
        [sTapText appendFormat:@"  %@ inside=%d gives=%@\n", SPKTapView(view), [view pointInside:point withEvent:event], SPKTapName([view hitTest:point withEvent:event])];
    }

    [sTapText appendString:@"\nIN FRONT OF IT AT THIS POINT\n"];
    for (UIView *view = header; view.superview; view = view.superview) {
        NSArray<UIView *> *siblings = view.superview.subviews;
        for (NSUInteger i = [siblings indexOfObjectIdenticalTo:view] + 1; i < siblings.count; i++) {
            UIView *sibling = siblings[i];
            if (sibling.hidden || !CGRectContainsPoint([sibling convertRect:sibling.bounds toView:nil], sTapPoint))
                continue;
            CGPoint point = [sibling convertPoint:sTapPoint fromView:nil];
            [sTapText appendFormat:@"  %@ in %@ gives=%@\n", SPKTapView(sibling), SPKTapName(view.superview), SPKTapName([sibling hitTest:point withEvent:event])];
        }
    }

    if ([header isKindOfClass:objc_getClass("IGFeedItemHeader")])
        SPKTapDescribeHeader(header);
}

#pragma mark - The report

static void SPKTapDescribeOptions(void) {
    [sTapText appendString:@"\nOPTIONS CHANGED\n"];
    NSDictionary<NSString *, id> *usual = SPKCoreRegisteredDefaults();
    for (NSString *key in [usual.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        id value = SPKPreferenceObjectForKey(key);
        if ([value isEqual:usual[key]] || !([value isKindOfClass:NSNumber.class] || [value isKindOfClass:NSString.class]))
            continue;
        [sTapText appendFormat:@"  %@=%@\n", key, SPKTapName(value)];
    }
}

static void SPKTapFinish(void) {
    sTapRecording = NO;
    [sTapText appendFormat:@"\nWHAT HAPPENED (finger moved %.0f points)\n  %@\n", sTapDistance, [sTapEvents componentsJoinedByString:@"\n  "]];
    [sTapText appendFormat:@"\nSCREEN AFTER\n  %@\n", SPKTapName(topMostController())];
    SPKTapDescribeOptions();

    [sTapReports addObject:sTapText];
    if (sTapReports.count > kSPKTapReportsKept)
        [sTapReports removeObjectAtIndex:0];
    UIPasteboard.generalPasteboard.string = [sTapReports componentsJoinedByString:@"\n==========\n\n"];
    [[SPKNotificationCenter shared] showPill:[SPKNotificationPillView messagePillWithTitle:[NSString stringWithFormat:@"Tap report %lu copied", (unsigned long)sTapNumber]
                                                                                  subtitle:@"Paste it in the chat"
                                                                                      icon:SPKNotificationIconNamed(@"copy")]];
}

static BOOL SPKTapBegin(UITouch *touch, UIEvent *event) {
    CGPoint point = [touch locationInView:nil];
    UIView *header = SPKTapHeaderAtPoint(point);
    if (!header)
        return NO;
    SPKTapFollowEverything();
    if (!sTapReports)
        sTapReports = [NSMutableArray array];
    sTapTouch = touch;
    sTapPoint = point;
    sTapDistance = 0.0;
    sTapNumber++;
    sTapText = [NSMutableString string];
    sTapEvents = [NSMutableArray array];
    @try {
        SPKTapDescribeStart(touch, header, event);
    } @catch (NSException *exception) {
        [sTapText appendFormat:@"\nstopped: %@\n", exception.reason];
    }
    sTapStart = CACurrentMediaTime();
    sTapRecording = YES;
    return YES;
}

static void SPKTapContinue(UITouch *touch) {
    CGPoint point = [touch locationInView:nil];
    sTapDistance = MAX(sTapDistance, hypot(point.x - sTapPoint.x, point.y - sTapPoint.y));
    if (touch.phase != UITouchPhaseEnded && touch.phase != UITouchPhaseCancelled)
        return;
    SPKTapNote(touch.phase == UITouchPhaseEnded ? @"FINGER up" : @"FINGER cancelled by iOS");
    sTapTouch = nil;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kSPKTapReportDelay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        SPKTapFinish();
    });
}

%group SPKHeaderTapReportHooks

%hook UIWindow
- (void)sendEvent:(UIEvent *)event {
    UITouch *followed = nil;
    if (event.type == UIEventTypeTouches) {
        BOOL idle = !sTapRecording || CACurrentMediaTime() - sTapStart > kSPKTapReportLimit;
        for (UITouch *touch in [event touchesForWindow:(UIWindow *)self]) {
            if (touch == sTapTouch || (idle && !followed && touch.phase == UITouchPhaseBegan && SPKTapBegin(touch, event)))
                followed = touch;
        }
    }
    %orig;
    if (followed)
        SPKTapContinue(followed);
}
%end

%end

extern "C" void SPKInstallHeaderTapReportHooks(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKHeaderTapReportHooks);
    });
}
