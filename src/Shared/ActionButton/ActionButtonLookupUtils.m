#import "ActionButtonLookupUtils.h"

#import <objc/message.h>
#import <objc/runtime.h>
#import <os/lock.h>
#import <stdarg.h>

#import "../../Utils.h"

id SPKObjectForSelector(id target, NSString *selectorName) {
    if (!target || selectorName.length == 0)
        return nil;

    SEL selector = NSSelectorFromString(selectorName);
    if (![target respondsToSelector:selector])
        return nil;

    NSMethodSignature *signature = [target methodSignatureForSelector:selector];
    const char *returnType = signature.methodReturnType;
    if (!returnType || (returnType[0] != '@' && returnType[0] != '#'))
        return nil;

    return ((id (*)(id, SEL))objc_msgSend)(target, selector);
}

static BOOL SPKClassOverridesNSObjectMethod(Class cls, SEL selector) {
    Method base = class_getInstanceMethod([NSObject class], selector);
    Method own = class_getInstanceMethod(cls, selector);
    return own && base && method_getImplementation(own) != method_getImplementation(base);
}

static BOOL SPKKVCKeyIsResolvableUncached(id target, Class cls, NSString *key) {
    // Some Swift objects cannot be asked anything.
    if (!class_respondsToSelector(cls, @selector(valueForKey:)))
        return NO;
    // Lists and layers answer in their own way.
    if (SPKClassOverridesNSObjectMethod(cls, @selector(valueForKey:)) ||
        SPKClassOverridesNSObjectMethod(cls, @selector(valueForUndefinedKey:)))
        return YES;

    NSString *capitalized = [[key substringToIndex:1].uppercaseString stringByAppendingString:[key substringFromIndex:1]];
    // The usual ways to read a value, in order.
    for (NSString *name in @[ [@"get" stringByAppendingString:capitalized], key,
                              [@"is" stringByAppendingString:capitalized], [@"_" stringByAppendingString:key] ]) {
        if ([target respondsToSelector:NSSelectorFromString(name)])
            return YES;
    }
    // Values given one by one.
    if ([target respondsToSelector:NSSelectorFromString([@"countOf" stringByAppendingString:capitalized])])
        return YES;
    // Values read directly.
    if ([cls respondsToSelector:@selector(accessInstanceVariablesDirectly)] && [cls accessInstanceVariablesDirectly]) {
        for (NSString *name in @[ [@"_" stringByAppendingString:key], [@"_is" stringByAppendingString:capitalized],
                                  key, [@"is" stringByAppendingString:capitalized] ]) {
            Ivar ivar = class_getInstanceVariable(cls, name.UTF8String);
            if (!ivar)
                continue;
            // Reading this kind of value would fail.
            const char *encoding = ivar_getTypeEncoding(ivar);
            return encoding && encoding[0] != '\0';
        }
    }
    return NO;
}

BOOL SPKKVCKeyIsResolvable(id target, NSString *key) {
    if (!target || key.length == 0)
        return NO;
    Class cls = object_getClass(target);
    if (!cls)
        return NO;
    // The answer is the same for all objects of a class, so it is remembered.
    static NSMutableDictionary<NSString *, NSNumber *> *cache;
    static os_unfair_lock lock = OS_UNFAIR_LOCK_INIT;
    NSString *cacheKey = [NSString stringWithFormat:@"%p|%@", (__bridge void *)cls, key];
    os_unfair_lock_lock(&lock);
    if (!cache)
        cache = [NSMutableDictionary dictionary];
    NSNumber *cached = cache[cacheKey];
    os_unfair_lock_unlock(&lock);
    if (cached)
        return cached.boolValue;

    BOOL resolvable = SPKKVCKeyIsResolvableUncached(target, cls, key);
    os_unfair_lock_lock(&lock);
    if (cache.count > 4096)
        [cache removeAllObjects];
    cache[cacheKey] = @(resolvable);
    os_unfair_lock_unlock(&lock);
    return resolvable;
}

id SPKKVCObject(id target, NSString *key) {
    if (!SPKKVCKeyIsResolvable(target, key))
        return nil;

    @try {
        return [target valueForKey:key];
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

NSArray *SPKArrayFromCollection(id collection) {
    if (!collection ||
        [collection isKindOfClass:[NSDictionary class]] ||
        [collection isKindOfClass:[NSString class]] ||
        [collection isKindOfClass:[NSURL class]]) {
        return nil;
    }

    if ([collection isKindOfClass:[NSArray class]]) {
        return collection;
    }

    if ([collection isKindOfClass:[NSOrderedSet class]]) {
        return [(NSOrderedSet *)collection array];
    }

    if ([collection isKindOfClass:[NSSet class]]) {
        return [(NSSet *)collection allObjects];
    }

    if ([collection conformsToProtocol:@protocol(NSFastEnumeration)]) {
        NSMutableArray *array = [NSMutableArray array];
        for (id item in collection) {
            [array addObject:item];
        }
        return array;
    }

    return nil;
}

NSURL *SPKURLFromValue(id value) {
    if (!value)
        return nil;

    if ([value isKindOfClass:[NSURL class]]) {
        return value;
    }

    if ([value isKindOfClass:[NSString class]]) {
        NSString *string = (NSString *)value;
        if (string.length == 0)
            return nil;
        return [NSURL URLWithString:string];
    }

    return nil;
}

NSString *SPKStringFromValue(id value) {
    if ([value isKindOfClass:[NSString class]])
        return value;
    if ([value respondsToSelector:@selector(stringValue)])
        return [value stringValue];
    return nil;
}

id SPKSundialCellMedia(id cell) {
    if (!cell)
        return nil;

    // The media of a reel cell. Its variable has no declared type, or an object one.
    Ivar ivar = class_getInstanceVariable(object_getClass(cell), "videoAccess");
    if (!ivar)
        return nil;
    const char *type = ivar_getTypeEncoding(ivar);
    if (type && type[0] != '\0' && type[0] != '@')
        return nil;
    id media = object_getIvar(cell, ivar);
    Class mediaClass = NSClassFromString(@"IGMedia");
    return !mediaClass || [media isKindOfClass:mediaClass] ? media : nil;
}

id SPKSundialSectionController(UIView *cell) {
    // The list of reels knows which object runs each cell.
    UIView *list = cell.superview;
    while (list && ![list isKindOfClass:UICollectionView.class])
        list = list.superview;
    id adapter = [(UICollectionView *)list dataSource];
    SEL selector = NSSelectorFromString(@"sectionControllerForView:");
    if (![adapter respondsToSelector:selector])
        return nil;
    return ((id (*)(id, SEL, id))objc_msgSend)(adapter, selector, cell);
}

static NSString *SPKShallowUsernameFromObject(id object);

static BOOL SPKRelationNameLooksRelevant(NSString *name) {
    if (name.length == 0)
        return NO;
    NSString *lower = name.lowercaseString;
    for (NSString *token in @[ @"user", @"sender", @"author", @"owner", @"participant", @"thread", @"message", @"item", @"media" ]) {
        if ([lower containsString:token])
            return YES;
    }
    return NO;
}

static BOOL SPKAppendUniqueObject(NSMutableArray<NSDictionary *> *queue,
                                  NSMutableSet<NSValue *> *seen,
                                  id object,
                                  NSString *path,
                                  NSUInteger depth) {
    if (!object)
        return NO;
    if ([object isKindOfClass:[NSString class]] || [object isKindOfClass:[NSNumber class]] || [object isKindOfClass:[NSURL class]] || [object isKindOfClass:[NSDate class]]) {
        return NO;
    }
    NSValue *key = [NSValue valueWithNonretainedObject:object];
    if ([seen containsObject:key])
        return NO;
    [seen addObject:key];
    [queue addObject:@{
        @"obj" : object,
        @"path" : path ?: @"(unknown)",
        @"depth" : @(depth)
    }];
    return YES;
}

static NSArray<NSString *> *SPKUsernameTraversalKeys(void) {
    static NSArray<NSString *> *keys;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        keys = @[
            @"user", @"owner", @"author", @"sender", @"fromUser", @"participants", @"threadUsers",
            @"thread", @"otherUser", @"recipientUser", @"targetUser", @"message", @"visualMessage",
            @"media", @"item", @"items", @"mediaItems", @"storyItem", @"reelShare",
            @"currentMessage"
        ];
    });
    return keys;
}

static BOOL SPKPathLooksLikeSessionPath(NSString *path) {
    if (path.length == 0)
        return NO;
    NSString *lower = path.lowercaseString;
    return ([lower containsString:@"usersession"] ||
            [lower containsString:@"_usersession"] ||
            [lower containsString:@"->session"] ||
            [lower containsString:@".session"]);
}

static NSString *SPKUsernameFromObjectGraph(id root,
                                            NSUInteger maxDepth,
                                            NSString *usernameToAvoid) {
    if (!root)
        return nil;

    NSMutableArray<NSDictionary *> *queue = [NSMutableArray array];
    NSMutableSet<NSValue *> *seen = [NSMutableSet set];
    SPKAppendUniqueObject(queue, seen, root, @"root", 0);

    NSUInteger processed = 0;
    const NSUInteger kMaxNodes = 220;

    while (queue.count > 0 && processed < kMaxNodes) {
        NSDictionary *node = queue.firstObject;
        [queue removeObjectAtIndex:0];
        processed++;

        id object = node[@"obj"];
        NSString *path = node[@"path"];
        NSUInteger depth = [node[@"depth"] unsignedIntegerValue];

        NSString *username = SPKShallowUsernameFromObject(object);
        if (username.length > 0) {
            BOOL isAvoided = (usernameToAvoid.length > 0 &&
                              [username caseInsensitiveCompare:usernameToAvoid] == NSOrderedSame);
            BOOL isSessionPath = SPKPathLooksLikeSessionPath(path);
            if (!isAvoided && !isSessionPath) {
                return username;
            }
        }
        if (depth >= maxDepth)
            continue;

        for (NSString *key in SPKUsernameTraversalKeys()) {
            id child = SPKObjectForSelector(object, key);
            if (!child)
                child = SPKKVCObject(object, key);
            if (!child)
                continue;

            NSArray *array = SPKArrayFromCollection(child);
            if (array) {
                NSUInteger index = 0;
                for (id item in array) {
                    SPKAppendUniqueObject(queue, seen, item, [NSString stringWithFormat:@"%@.%@[%lu]", path, key, (unsigned long)index], depth + 1);
                    index++;
                }
                continue;
            }

            SPKAppendUniqueObject(queue, seen, child, [NSString stringWithFormat:@"%@.%@", path, key], depth + 1);
        }

        unsigned int ivarCount = 0;
        Ivar *ivars = class_copyIvarList([object class], &ivarCount);
        for (unsigned int i = 0; i < ivarCount; i++) {
            Ivar ivar = ivars[i];
            const char *type = ivar_getTypeEncoding(ivar);
            if (!type || type[0] != '@')
                continue;

            const char *rawName = ivar_getName(ivar);
            if (!rawName)
                continue;
            NSString *name = [NSString stringWithUTF8String:rawName];
            if (!SPKRelationNameLooksRelevant(name))
                continue;

            id child = object_getIvar(object, ivar);
            if (!child)
                continue;
            SPKAppendUniqueObject(queue, seen, child, [NSString stringWithFormat:@"%@->%@", path, name], depth + 1);
        }
        free(ivars);
    }

    return nil;
}

static NSString *SPKUsernameFromUserObject(id user) {
    if (!user)
        return nil;

    id username = SPKObjectForSelector(user, @"username");
    if (!username) {
        username = SPKKVCObject(user, @"username");
    }
    if (!username) {
        username = SPKObjectForSelector(user, @"authorUsername");
    }
    if (!username) {
        username = SPKKVCObject(user, @"authorUsername");
    }
    if (!username) {
        username = SPKObjectForSelector(user, @"senderUsername");
    }
    if (!username) {
        username = SPKKVCObject(user, @"senderUsername");
    }

    if ([username isKindOfClass:[NSString class]] && [(NSString *)username length] > 0) {
        return (NSString *)username;
    }

    return nil;
}

NSString *SPKCaptionFromMediaObject(id media) {
    if (!media)
        return nil;

    for (NSString *selectorName in @[ @"fullCaptionString", @"captionString", @"caption", @"captionText", @"text" ]) {
        SEL selector = NSSelectorFromString(selectorName);
        if (![media respondsToSelector:selector])
            continue;

        @try {
            id result = ((id (*)(id, SEL))objc_msgSend)(media, selector);
            if ([result isKindOfClass:[NSString class]] && [(NSString *)result length] > 0) {
                return result;
            }
            if (result && ![result isKindOfClass:[NSString class]]) {
                for (NSString *textSelectorName in @[ @"text", @"string", @"commentText", @"attributedString", @"rawText" ]) {
                    SEL textSelector = NSSelectorFromString(textSelectorName);
                    if (![result respondsToSelector:textSelector])
                        continue;

                    id text = ((id (*)(id, SEL))objc_msgSend)(result, textSelector);
                    if ([text respondsToSelector:@selector(string)] && ![text isKindOfClass:[NSString class]]) {
                        text = ((id (*)(id, SEL))objc_msgSend)(text, @selector(string));
                    }
                    if ([text isKindOfClass:[NSString class]] && [(NSString *)text length] > 0) {
                        return text;
                    }
                }
            }
        } @catch (__unused NSException *exception) {
        }
    }

    id capObj = SPKKVCObject(media, @"caption");
    if ([capObj isKindOfClass:[NSDictionary class]]) {
        id text = ((NSDictionary *)capObj)[@"text"];
        if ([text isKindOfClass:[NSString class]] && [(NSString *)text length] > 0) {
            return text;
        }
    } else if ([capObj isKindOfClass:[NSString class]] && [(NSString *)capObj length] > 0) {
        return capObj;
    }

    if (capObj && [capObj respondsToSelector:@selector(text)]) {
        @try {
            id text = ((id (*)(id, SEL))objc_msgSend)(capObj, @selector(text));
            if ([text isKindOfClass:[NSString class]] && [(NSString *)text length] > 0) {
                return text;
            }
        } @catch (__unused NSException *exception) {
        }
    }

    return nil;
}

static NSString *SPKShallowUsernameFromObject(id object) {
    if (!object)
        return nil;

    for (NSString *stringSelector in @[
             @"username",
             @"sourceUsername",
             @"authorUsername",
             @"senderUsername",
             @"ownerUsername"
         ]) {
        id value = SPKObjectForSelector(object, stringSelector);
        if (!value)
            value = SPKKVCObject(object, stringSelector);
        NSString *s = SPKStringFromValue(value);
        if (s.length > 0)
            return s;
    }

    for (NSString *userSelector in @[ @"user", @"owner", @"author", @"sender" ]) {
        id userObject = SPKObjectForSelector(object, userSelector);
        if (!userObject)
            userObject = SPKKVCObject(object, userSelector);
        NSString *username = SPKUsernameFromUserObject(userObject);
        if (username.length > 0)
            return username;
    }

    return nil;
}

NSString *SPKSessionUsernameFromController(UIViewController *controller) {
    if (!controller)
        return nil;

    id dataSource = [SPKUtils getIvarForObj:controller name:"_dataSource"];
    if (!dataSource)
        dataSource = SPKKVCObject(controller, @"dataSource");

    id userSession = [SPKUtils getIvarForObj:controller name:"_userSession"];
    if (!userSession)
        userSession = SPKKVCObject(controller, @"userSession");
    if (!userSession && dataSource) {
        userSession = [SPKUtils getIvarForObj:dataSource name:"_userSession"];
    }
    if (!userSession && dataSource) {
        userSession = SPKKVCObject(dataSource, @"userSession");
    }

    id user = SPKObjectForSelector(userSession, @"user");
    if (!user)
        user = SPKKVCObject(userSession, @"user");
    return SPKUsernameFromUserObject(user);
}

static NSString *SPKPKStringFromValue(id value) {
    if (!value)
        return nil;
    NSString *string = SPKStringFromValue(value);
    if (string.length > 0)
        return [string stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([value respondsToSelector:@selector(integerValue)]) {
        return [NSString stringWithFormat:@"%lld", (long long)[value integerValue]];
    }
    return nil;
}

static BOOL SPKIsAllDigits(NSString *value) {
    if (value.length == 0)
        return NO;
    NSCharacterSet *nonDigits = [[NSCharacterSet decimalDigitCharacterSet] invertedSet];
    return [value rangeOfCharacterFromSet:nonDigits].location == NSNotFound;
}

static NSString *SPKNormalizedNumericString(NSString *value) {
    if (value.length == 0)
        return nil;
    NSUInteger index = 0;
    while (index + 1 < value.length && [value characterAtIndex:index] == '0') {
        index++;
    }
    return [value substringFromIndex:index];
}

static BOOL SPKPKStringsEqual(NSString *lhs, NSString *rhs) {
    if (lhs.length == 0 || rhs.length == 0)
        return NO;
    lhs = [lhs stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    rhs = [rhs stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (SPKIsAllDigits(lhs) && SPKIsAllDigits(rhs)) {
        return [SPKNormalizedNumericString(lhs) isEqualToString:SPKNormalizedNumericString(rhs)];
    }
    return [lhs caseInsensitiveCompare:rhs] == NSOrderedSame;
}

static NSString *SPKUserPKStringFromObject(id object) {
    if (!object)
        return nil;
    for (NSString *key in @[
        @"pk", @"PK", @"userPk", @"userPK", @"userId", @"userID", @"id", @"identifier", @"senderPk",
        @"authorPk"
    ]) {
        id value = SPKObjectForSelector(object, key);
        if (!value)
            value = SPKKVCObject(object, key);
        NSString *pk = SPKPKStringFromValue(value);
        if (pk.length > 0)
            return pk;
    }
    return nil;
}

static NSString *SPKUsernameForSenderPKInObjectGraph(id root, NSString *senderPk, NSString *sessionUsername) {
    if (!root || senderPk.length == 0)
        return nil;

    NSMutableArray<NSDictionary *> *queue = [NSMutableArray array];
    NSMutableSet<NSValue *> *seen = [NSMutableSet set];
    SPKAppendUniqueObject(queue, seen, root, @"root", 0);

    NSUInteger processed = 0;
    const NSUInteger kMaxNodes = 260;

    static NSArray<NSString *> *traversalKeys;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        traversalKeys = @[
            @"user", @"owner", @"author", @"sender", @"fromUser", @"participants", @"threadUsers",
            @"thread", @"otherUser", @"recipientUser", @"targetUser", @"users", @"members",
            @"recipients", @"recipient", @"recipientUsers", @"message", @"visualMessage", @"media",
            @"item", @"items", @"mediaItems", @"metadata", @"currentMessage"
        ];
    });

    while (queue.count > 0 && processed < kMaxNodes) {
        NSDictionary *node = queue.firstObject;
        [queue removeObjectAtIndex:0];
        processed++;

        id object = node[@"obj"];
        NSString *path = node[@"path"];
        NSUInteger depth = [node[@"depth"] unsignedIntegerValue];

        NSString *objectPk = SPKUserPKStringFromObject(object);
        if (SPKPKStringsEqual(senderPk, objectPk)) {
            NSString *username = SPKUsernameFromUserObject(object);
            if (username.length > 0 &&
                (sessionUsername.length == 0 || [username caseInsensitiveCompare:sessionUsername] != NSOrderedSame)) {
                return username;
            }
        }

        if (depth >= 7)
            continue;

        for (NSString *key in traversalKeys) {
            id child = SPKObjectForSelector(object, key);
            if (!child)
                child = SPKKVCObject(object, key);
            if (!child)
                continue;

            NSArray *array = SPKArrayFromCollection(child);
            if (array) {
                NSUInteger index = 0;
                for (id item in array) {
                    SPKAppendUniqueObject(queue, seen, item, [NSString stringWithFormat:@"%@.%@[%lu]", path, key, (unsigned long)index], depth + 1);
                    index++;
                }
                continue;
            }

            SPKAppendUniqueObject(queue, seen, child, [NSString stringWithFormat:@"%@.%@", path, key], depth + 1);
        }

        unsigned int ivarCount = 0;
        Ivar *ivars = class_copyIvarList([object class], &ivarCount);
        for (unsigned int i = 0; i < ivarCount; i++) {
            Ivar ivar = ivars[i];
            const char *type = ivar_getTypeEncoding(ivar);
            if (!type || type[0] != '@')
                continue;

            const char *rawName = ivar_getName(ivar);
            if (!rawName)
                continue;
            NSString *name = [NSString stringWithUTF8String:rawName];
            if (!SPKRelationNameLooksRelevant(name))
                continue;

            id child = object_getIvar(object, ivar);
            if (!child)
                continue;
            SPKAppendUniqueObject(queue, seen, child, [NSString stringWithFormat:@"%@->%@", path, name], depth + 1);
        }
        free(ivars);
    }

    return nil;
}

static NSString *SPKDirectSenderPKFromMessage(id message) {
    if (!message)
        return nil;

    NSMutableArray *candidates = [NSMutableArray arrayWithObject:message];
    id envelope = SPKObjectForSelector(message, @"message");
    if (!envelope)
        envelope = SPKKVCObject(message, @"message");
    if (envelope)
        [candidates addObject:envelope];

    id metadata = SPKObjectForSelector(envelope ?: message, @"metadata");
    if (!metadata)
        metadata = SPKKVCObject(envelope ?: message, @"metadata");
    if (metadata)
        [candidates addObject:metadata];

    for (id candidate in candidates) {
        for (NSString *key in @[ @"senderPk", @"senderId", @"senderID", @"authorPk", @"userPk", @"userPK" ]) {
            id value = SPKObjectForSelector(candidate, key);
            if (!value)
                value = SPKKVCObject(candidate, key);
            NSString *pk = SPKPKStringFromValue(value);
            if (pk.length > 0) {
                return pk;
            }
        }
    }

    return nil;
}

static id SPKDirectCacheFromController(UIViewController *controller) {
    if (!controller)
        return nil;

    id dataSource = [SPKUtils getIvarForObj:controller name:"_dataSource"];
    if (!dataSource)
        dataSource = SPKKVCObject(controller, @"dataSource");

    for (id root in @[ dataSource ?: (id)NSNull.null, controller ?: (id)NSNull.null ]) {
        if (!root || root == (id)NSNull.null)
            continue;

        for (NSString *key in @[ @"directCache", @"_directCache" ]) {
            id cache = SPKObjectForSelector(root, key);
            if (!cache)
                cache = SPKKVCObject(root, key);
            if (!cache && [key hasPrefix:@"_"]) {
                cache = [SPKUtils getIvarForObj:root name:key.UTF8String];
            }
            if (cache) {
                return cache;
            }
        }
    }

    return nil;
}

static id SPKDirectCacheUpdatesApplicatorFromController(UIViewController *controller) {
    if (!controller)
        return nil;

    id dataSource = [SPKUtils getIvarForObj:controller name:"_dataSource"];
    if (!dataSource)
        dataSource = SPKKVCObject(controller, @"dataSource");

    for (id root in @[ dataSource ?: (id)NSNull.null, controller ?: (id)NSNull.null ]) {
        if (!root || root == (id)NSNull.null)
            continue;

        for (NSString *key in @[ @"directCacheUpdatesApplicator", @"_directCacheUpdatesApplicator" ]) {
            id value = SPKObjectForSelector(root, key);
            if (!value)
                value = SPKKVCObject(root, key);
            if (!value && [key hasPrefix:@"_"]) {
                value = [SPKUtils getIvarForObj:root name:key.UTF8String];
            }
            if (value) {
                return value;
            }
        }
    }

    return nil;
}

static NSString *SPKDirectUsernameFromSenderPK(UIViewController *controller, id message, NSString *sessionUsername) {
    NSString *senderPk = SPKDirectSenderPKFromMessage(message);
    if (senderPk.length == 0)
        return nil;

    id directCache = SPKDirectCacheFromController(controller);
    id applicator = SPKDirectCacheUpdatesApplicatorFromController(controller);

    id dataSource = [SPKUtils getIvarForObj:controller name:"_dataSource"];
    if (!dataSource)
        dataSource = SPKKVCObject(controller, @"dataSource");

    for (id root in @[ message ?: (id)NSNull.null, dataSource ?: (id)NSNull.null, directCache ?: (id)NSNull.null, applicator ?: (id)NSNull.null, controller ?: (id)NSNull.null ]) {
        if (!root || root == (id)NSNull.null)
            continue;
        NSString *u = SPKUsernameForSenderPKInObjectGraph(root, senderPk, sessionUsername);
        if (u.length > 0) {
            return u;
        }
    }

    return nil;
}

NSString *SPKUsernameFromMediaObject(id media) {
    if (!media)
        return nil;

    NSString *username = SPKShallowUsernameFromObject(media);
    if (username.length > 0)
        return username;

    for (NSString *nestedSelector in @[ @"media", @"item", @"message", @"visualMessage", @"storyItem", @"reelShare", @"currentMessage" ]) {
        id nested = SPKObjectForSelector(media, nestedSelector);
        if (!nested)
            nested = SPKKVCObject(media, nestedSelector);
        if (!nested || nested == media)
            continue;

        username = SPKShallowUsernameFromObject(nested);
        if (username.length > 0)
            return username;

        NSArray *nestedItems = SPKArrayFromCollection(nested);
        for (id nestedItem in nestedItems) {
            if (!nestedItem || nestedItem == media)
                continue;
            username = SPKShallowUsernameFromObject(nestedItem);
            if (username.length > 0)
                return username;
        }
    }

    return nil;
}

// The viewer of the inbox keeps the number of the photo on screen. Without it, the first one
// would always be used.
static BOOL SPKIsDirectVisualMessageViewer(UIViewController *controller) {
    Class cls = NSClassFromString(@"IGDirectVisualMessageViewerController");
    return cls && [controller isKindOfClass:cls];
}

static NSArray *SPKDirectVisualViewerMessages(UIViewController *controller) {
    id dataSource = [SPKUtils getIvarForObj:controller name:"_dataSource"];
    if (!dataSource)
        dataSource = SPKKVCObject(controller, @"dataSource");
    id value = SPKObjectForSelector(dataSource, @"visualMessages");
    if (!value)
        value = SPKKVCObject(dataSource, @"visualMessages");
    NSArray *messages = SPKArrayFromCollection(value);
    return messages.count > 0 ? messages : nil;
}

// That number, or -1 while it changes.
static NSInteger SPKDirectVisualViewerIndex(UIViewController *controller) {
    Ivar idxIvar = class_getInstanceVariable([controller class], "_currentVisualMessageIndex");
    if (!idxIvar)
        return -1;
    ptrdiff_t offset = ivar_getOffset(idxIvar);
    long long idx = *(long long *)((char *)(__bridge void *)controller + offset);
    if (idx < 0 || idx == (long long)NSIntegerMax)
        return -1;
    return (NSInteger)idx;
}

id SPKDirectCurrentMessageFromController(UIViewController *controller) {
    if (!controller)
        return nil;

    // The viewer of a chat keeps the photo on screen, with who sent it.
    if ([controller isKindOfClass:NSClassFromString(@"IGDirectAggregatedMediaViewerViewController")]) {
        id media = [SPKUtils getIvarForObj:controller name:"_mediaDisplayedInUI"];
        if (!media)
            media = SPKObjectForSelector(controller, @"mediaDisplayedInUI");
        if (media)
            return media;
    }

    if (SPKIsDirectVisualMessageViewer(controller)) {
        NSArray *messages = SPKDirectVisualViewerMessages(controller);
        if (messages.count > 0) {
            NSInteger idx = SPKDirectVisualViewerIndex(controller);
            if (idx < 0)
                idx = 0;
            if ((NSUInteger)idx >= messages.count)
                idx = (NSInteger)messages.count - 1;
            id current = messages[idx];
            return current;
        }
    }

    id dataSource = [SPKUtils getIvarForObj:controller name:"_dataSource"];
    if (!dataSource)
        dataSource = SPKKVCObject(controller, @"dataSource");

    return [SPKUtils getIvarForObj:dataSource name:"currentMessage"];
}

static NSArray *SPKItemsFromMediaContainer(id media) {
    if (!media)
        return nil;

    NSArray *items = SPKArrayFromCollection(SPKObjectForSelector(media, @"items"));
    if (items.count == 0) {
        items = SPKArrayFromCollection(SPKKVCObject(media, @"items"));
    }
    return items.count > 0 ? items : nil;
}

id SPKDirectResolvedMediaFromController(UIViewController *controller) {
    id message = SPKDirectCurrentMessageFromController(controller);
    if (!message)
        return nil;

    if (SPKItemsFromMediaContainer(message).count > 0) {
        return message;
    }

    for (NSString *nestedKey in @[ @"media", @"visualMessage", @"item" ]) {
        id nested = SPKObjectForSelector(message, nestedKey);
        if (!nested)
            nested = SPKKVCObject(message, nestedKey);
        if (!nested || nested == message)
            continue;

        if (SPKItemsFromMediaContainer(nested).count > 0) {
            return nested;
        }
    }

    return message;
}

NSInteger SPKDirectCurrentIndexFromController(UIViewController *controller) {
    if (!controller)
        return 0;

    if (SPKIsDirectVisualMessageViewer(controller)) {
        NSInteger idx = SPKDirectVisualViewerIndex(controller);
        if (idx >= 0) {
            return idx;
        }
    }

    id dataSource = [SPKUtils getIvarForObj:controller name:"_dataSource"];
    if (!dataSource)
        dataSource = SPKKVCObject(controller, @"dataSource");

    for (NSString *selectorName in @[ @"currentItemIndex", @"currentIndex", @"itemIndex" ]) {
        NSNumber *n = [SPKUtils numericValueForObj:dataSource selectorName:selectorName];
        if (n && n.integerValue >= 0) {
            return n.integerValue;
        }
    }

    for (NSString *key in @[ @"currentItemIndex", @"currentIndex", @"itemIndex" ]) {
        id v = SPKKVCObject(dataSource, key);
        if ([v respondsToSelector:@selector(integerValue)] && [v integerValue] >= 0) {
            return [v integerValue];
        }
    }

    for (NSString *key in @[ @"_currentItemIndex", @"_currentIndex", @"_itemIndex" ]) {
        id v = [SPKUtils getIvarForObj:dataSource name:key.UTF8String];
        if ([v respondsToSelector:@selector(integerValue)] && [v integerValue] >= 0) {
            return [v integerValue];
        }
    }

    return 0;
}

static BOOL SPKIsOtherUsername(NSString *username, NSString *sessionUsername) {
    return username.length > 0 && [username caseInsensitiveCompare:sessionUsername ?: @""] != NSOrderedSame;
}

NSString *SPKDirectUsernameFromController(UIViewController *controller) {
    id message = SPKDirectCurrentMessageFromController(controller);
    NSString *sessionUsername = SPKSessionUsernameFromController(controller);
    // Who sent the photo on screen, asked first: a group has several people.
    if ([controller isKindOfClass:NSClassFromString(@"IGDirectAggregatedMediaViewerViewController")]) {
        NSString *sender = SPKDirectUsernameFromSenderPK(controller, message, sessionUsername);
        if (sender.length > 0) {
            return sender;
        }
    }

    NSString *username = SPKUsernameFromMediaObject(message);
    if (SPKIsOtherUsername(username, sessionUsername))
        return username;

    NSArray *items = SPKItemsFromMediaContainer(message);
    for (id item in items) {
        username = SPKUsernameFromMediaObject(item);
        if (SPKIsOtherUsername(username, sessionUsername))
            return username;

        for (NSString *nestedKey in @[ @"media", @"visualMessage", @"item" ]) {
            id nested = SPKObjectForSelector(item, nestedKey);
            if (!nested)
                nested = SPKKVCObject(item, nestedKey);
            username = SPKUsernameFromMediaObject(nested);
            if (SPKIsOtherUsername(username, sessionUsername))
                return username;
        }
    }

    id dataSource = [SPKUtils getIvarForObj:controller name:"_dataSource"];
    if (!dataSource)
        dataSource = SPKKVCObject(controller, @"dataSource");

    for (id root in @[ message ?: (id)NSNull.null, dataSource ?: (id)NSNull.null, controller ?: (id)NSNull.null ]) {
        if (!root || root == (id)NSNull.null)
            continue;
        NSUInteger depth = (root == controller) ? 4 : 6;
        username = SPKUsernameFromObjectGraph(root, depth, sessionUsername);
        if (username.length > 0) {
            return username;
        }
    }

    username = SPKDirectUsernameFromSenderPK(controller, message, sessionUsername);
    if (username.length > 0) {
        return username;
    }

    return nil;
}
