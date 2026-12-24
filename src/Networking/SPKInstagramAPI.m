// Talks to Instagram's private servers as the signed-in account.

#import "SPKInstagramAPI.h"
#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
#import "../Utils.h"
#import <objc/message.h>
#import <sys/sysctl.h>

#define SPK_API_BASE @"https://i.instagram.com/api/v1/"
#define SPK_APP_ID @"124024574287414"

static NSString *spkUserAgent(void) {
    static NSString *ua = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSString *version = [NSBundle mainBundle].infoDictionary[@"CFBundleShortVersionString"];
        char machine[64] = {0};
        size_t size = sizeof(machine);
        sysctlbyname("hw.machine", machine, &size, NULL, 0);
        NSString *device = machine[0] ? [NSString stringWithUTF8String:machine] : @"iPhone15,2";
        NSString *iosVersion = [[UIDevice currentDevice].systemVersion stringByReplacingOccurrencesOfString:@"." withString:@"_"];
        NSString *locale = [NSLocale currentLocale].localeIdentifier ?: @"en_US";
        NSString *language = [[NSLocale preferredLanguages] firstObject] ?: @"en";
        UIScreen *screen = [UIScreen mainScreen];
        ua = [NSString stringWithFormat:@"Instagram %@ (%@; iOS %@; %@; %@; scale=%.2f; %.0fx%.0f; 0)",
                                        version,
                                        device,
                                        iosVersion,
                                        locale,
                                        language,
                                        screen.scale,
                                        screen.nativeBounds.size.width,
                                        screen.nativeBounds.size.height];
    });
    return ua;
}

static id spkCurrentUserSession(void) {
    @try {
        UIApplication *application = [UIApplication sharedApplication];
        NSMutableArray *windows = [NSMutableArray array];
        if (application.keyWindow) {
            [windows addObject:application.keyWindow];
        }
        for (UIWindow *window in application.windows) {
            if (window)
                [windows addObject:window];
        }
        for (UIScene *scene in application.connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]])
                continue;
            for (UIWindow *window in ((UIWindowScene *)scene).windows) {
                if (window)
                    [windows addObject:window];
            }
        }
        for (id window in windows) {
            if ([window respondsToSelector:@selector(userSession)]) {
                id session = [window valueForKey:@"userSession"];
                if (session)
                    return session;
            }
        }
    } @catch (__unused NSException *exception) {
    }
    return nil;
}

static NSString *spkAuthHeader(void) {
    @try {
        id session = spkCurrentUserSession();
        SEL authHeaderManagerSel = NSSelectorFromString(@"authHeaderManager");
        if (!session || ![session respondsToSelector:authHeaderManagerSel])
            return nil;
        id manager = ((id (*)(id, SEL))objc_msgSend)(session, authHeaderManagerSel);
        SEL authHeaderSel = NSSelectorFromString(@"authHeader");
        if (!manager || ![manager respondsToSelector:authHeaderSel])
            return nil;
        id header = ((id (*)(id, SEL))objc_msgSend)(manager, authHeaderSel);
        if ([header isKindOfClass:[NSString class]] && [(NSString *)header length] > 0) {
            return (NSString *)header;
        }
    } @catch (__unused NSException *exception) {
    }
    return nil;
}

static NSString *spkFormEncode(NSDictionary *params) {
    if (!params.count)
        return @"";
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    NSCharacterSet *allowed = [NSCharacterSet URLQueryAllowedCharacterSet];
    for (NSString *key in params) {
        NSString *value = [NSString stringWithFormat:@"%@", params[key]];
        NSString *encodedKey = [key stringByAddingPercentEncodingWithAllowedCharacters:allowed] ?: @"";
        NSString *encodedValue = [value stringByAddingPercentEncodingWithAllowedCharacters:allowed] ?: @"";
        [parts addObject:[NSString stringWithFormat:@"%@=%@", encodedKey, encodedValue]];
    }
    return [parts componentsJoinedByString:@"&"];
}

static NSMutableURLRequest *spkBuildRequest(NSString *method, NSURL *url, NSDictionary *body) {
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.HTTPMethod = method ?: @"GET";

    [request setValue:spkUserAgent() forHTTPHeaderField:@"User-Agent"];
    [request setValue:SPK_APP_ID forHTTPHeaderField:@"X-IG-App-ID"];
    [request setValue:@"WIFI" forHTTPHeaderField:@"X-IG-Connection-Type"];
    [request setValue:@"en-US" forHTTPHeaderField:@"Accept-Language"];

    NSString *auth = spkAuthHeader();
    if (auth.length > 0) {
        [request setValue:auth forHTTPHeaderField:@"Authorization"];
    }

    for (NSHTTPCookie *cookie in [[NSHTTPCookieStorage sharedHTTPCookieStorage] cookiesForURL:url]) {
        if ([cookie.name isEqualToString:@"csrftoken"]) {
            [request setValue:cookie.value forHTTPHeaderField:@"X-CSRFToken"];
            break;
        }
    }

    if (body) {
        request.HTTPBody = [spkFormEncode(body) dataUsingEncoding:NSUTF8StringEncoding];
        [request setValue:@"application/x-www-form-urlencoded; charset=UTF-8"
            forHTTPHeaderField:@"Content-Type"];
    }

    return request;
}

static void spkPerformRequest(NSMutableURLRequest *request, SPKAPICompletion completion) {
    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:request
                                                                 completionHandler:^(NSData *data, NSURLResponse *response, NSError *transportError) {
                                                                     // A refused request is not a network error and can
                                                                     // come back with no text at all, so it is reported
                                                                     // as an error.
                                                                     NSError *error = transportError;
                                                                     NSInteger statusCode = [response isKindOfClass:[NSHTTPURLResponse class]]
                                                                                                ? ((NSHTTPURLResponse *)response).statusCode
                                                                                                : 0;
                                                                     if (!error && statusCode >= 400) {
                                                                         error = [NSError errorWithDomain:@"SPKInstagramAPI"
                                                                                                     code:statusCode
                                                                                                 userInfo:@{
                                                                                                     NSLocalizedDescriptionKey : [NSString stringWithFormat:@"HTTP %ld", (long)statusCode]
                                                                                                 }];
                                                                     }
                                                                     NSDictionary *parsedResponse = nil;
                                                                     if (data.length > 0) {
                                                                         @try {
                                                                             id parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
                                                                             if ([parsed isKindOfClass:[NSDictionary class]]) {
                                                                                 parsedResponse = (NSDictionary *)parsed;
                                                                             }
                                                                         } @catch (__unused NSException *exception) {
                                                                         }
                                                                     }

                                                                     if (!completion)
                                                                         return;
                                                                     dispatch_async(dispatch_get_main_queue(), ^{
                                                                         completion(parsedResponse, error);
                                                                     });
                                                                 }];
    [task resume];
}

@implementation SPKInstagramAPI

+ (void)sendRequestWithMethod:(NSString *)method
                         path:(NSString *)path
                         body:(NSDictionary *)body
                   completion:(SPKAPICompletion)completion {
    NSString *cleanPath = [path hasPrefix:@"/"] ? [path substringFromIndex:1] : path;
    NSURL *url = [NSURL URLWithString:[SPK_API_BASE stringByAppendingString:cleanPath ?: @""]];
    if (!url) {
        if (completion)
            completion(nil, nil);
        return;
    }
    spkPerformRequest(spkBuildRequest(method, url, body), completion);
}

+ (void)followUserPK:(NSString *)pk completion:(SPKAPICompletion)completion {
    if (pk.length == 0) {
        if (completion)
            completion(nil, nil);
        return;
    }
    [self sendRequestWithMethod:@"POST"
                           path:[NSString stringWithFormat:@"friendships/create/%@/", pk]
                           body:@{@"user_id" : pk, @"radio_type" : @"wifi-none"}
                     completion:completion];
}

+ (void)unfollowUserPK:(NSString *)pk completion:(SPKAPICompletion)completion {
    if (pk.length == 0) {
        if (completion)
            completion(nil, nil);
        return;
    }
    [self sendRequestWithMethod:@"POST"
                           path:[NSString stringWithFormat:@"friendships/destroy/%@/", pk]
                           body:@{@"user_id" : pk, @"radio_type" : @"wifi-none"}
                     completion:completion];
}

+ (void)fetchFriendshipStatusesForPKs:(NSArray<NSString *> *)pks
                           completion:(SPKAPIStatusesCompletion)completion {
    if (pks.count == 0) {
        if (completion)
            completion(nil, nil);
        return;
    }
    [self sendRequestWithMethod:@"POST"
                           path:@"friendships/show_many/"
                           body:@{@"user_ids" : [pks componentsJoinedByString:@","]}
                     completion:^(NSDictionary *response, NSError *error) {
                         NSDictionary *statuses = nil;
                         id raw = response[@"friendship_statuses"];
                         if ([raw isKindOfClass:[NSDictionary class]]) {
                             statuses = (NSDictionary *)raw;
                         }
                         if (completion)
                             completion(statuses, error);
                     }];
}

+ (void)resolveProfilePicURLForPK:(NSString *)pk
                       completion:(void (^)(NSString *_Nullable, NSError *_Nullable))completion {
    if (pk.length == 0) {
        if (completion)
            completion(nil, nil);
        return;
    }
    [self sendRequestWithMethod:@"GET"
                           path:[NSString stringWithFormat:@"users/%@/info/", pk]
                           body:nil
                     completion:^(NSDictionary *response, NSError *error) {
                         NSString *url = nil;
                         id user = response[@"user"];
                         if ([user isKindOfClass:[NSDictionary class]]) {
                             id hd = ((NSDictionary *)user)[@"hd_profile_pic_url_info"];
                             if ([hd isKindOfClass:[NSDictionary class]] && [((NSDictionary *)hd)[@"url"] isKindOfClass:[NSString class]]) {
                                 url = ((NSDictionary *)hd)[@"url"];
                             }
                             if (url.length == 0 && [((NSDictionary *)user)[@"profile_pic_url"] isKindOfClass:[NSString class]]) {
                                 url = ((NSDictionary *)user)[@"profile_pic_url"];
                             }
                         }
                         if (completion)
                             completion(url.length > 0 ? url : nil, error);
                     }];
}

+ (void)spk_postThreadAction:(NSString *)action
                    threadId:(NSString *)threadId
                  parameters:(NSDictionary *)parameters
                  completion:(SPKAPICompletion)completion {
    if (threadId.length == 0) {
        if (completion)
            completion(nil, nil);
        return;
    }
    // These requests are refused without a body, even an empty one.
    NSString *path = [NSString stringWithFormat:@"direct_v2/threads/%@/%@/", threadId, action];
    [self sendRequestWithMethod:@"POST"
                           path:path
                           body:parameters ?: @{}
                     completion:^(NSDictionary *response, NSError *error) {
                         if (completion)
                             completion(response, error);
                     }];
}

+ (void)setThreadMuted:(BOOL)muted threadId:(NSString *)threadId completion:(SPKAPICompletion)completion {
    [self spk_postThreadAction:muted ? @"mute" : @"unmute" threadId:threadId parameters:nil completion:completion];
}

+ (void)setThreadCallsMuted:(BOOL)muted threadId:(NSString *)threadId completion:(SPKAPICompletion)completion {
    [self setThreadCallsMuted:muted threadId:threadId parameters:nil completion:completion];
}

+ (void)setThreadCallsMuted:(BOOL)muted
                   threadId:(NSString *)threadId
                 parameters:(NSDictionary *)parameters
                 completion:(SPKAPICompletion)completion {
    [self spk_postThreadAction:muted ? @"mute_video_call" : @"unmute_video_call"
                      threadId:threadId
                    parameters:parameters
                    completion:completion];
}

static NSNumber *spkThreadFlag(NSDictionary *thread, NSString *key) {
    id value = thread[key];
    return [value respondsToSelector:@selector(boolValue)] ? @([value boolValue]) : nil;
}

+ (void)fetchThreadMuteStateForThreadId:(NSString *)threadId
                             completion:(void (^)(NSNumber *_Nullable, NSNumber *_Nullable, NSError *_Nullable))completion {
    if (!completion)
        return;
    if (threadId.length == 0) {
        completion(nil, nil, nil);
        return;
    }
    // A limit of 0 asks for the chat's details without its messages.
    [self sendRequestWithMethod:@"GET"
                           path:[NSString stringWithFormat:@"direct_v2/threads/%@/?limit=0", threadId]
                           body:nil
                     completion:^(NSDictionary *response, NSError *error) {
                         NSDictionary *thread = [response[@"thread"] isKindOfClass:[NSDictionary class]] ? response[@"thread"] : nil;
                         // The calls value is missing for chats that cannot take calls.
                         completion(spkThreadFlag(thread, @"muted"), spkThreadFlag(thread, @"vc_muted"), error);
                     }];
}

static NSString *spkNormalizePK(NSString *pk) {
    if (pk.length == 0)
        return nil;
    NSRange range = [pk rangeOfString:@"_"];
    if (range.location != NSNotFound) {
        return [pk substringToIndex:range.location];
    }
    return pk;
}

+ (void)fetchWebMediaInfoForPK:(NSString *)mediaPK
                    completion:(nullable SPKAPICompletion)completion {
    if (mediaPK.length == 0) {
        if (completion) {
            completion(nil, [NSError errorWithDomain:@"SPKInstagramAPI" code:1 userInfo:@{NSLocalizedDescriptionKey: @"Empty PK"}]);
        }
        return;
    }
    
    NSString *normPK = spkNormalizePK(mediaPK);
    
    static NSMutableDictionary<NSString *, NSMutableArray<SPKAPICompletion> *> *pendingCompletions = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        pendingCompletions = [NSMutableDictionary dictionary];
    });

    @synchronized (pendingCompletions) {
        NSMutableArray<SPKAPICompletion> *callbacks = pendingCompletions[normPK];
        if (callbacks) {
            if (completion) {
                [callbacks addObject:completion];
            }
            return;
        }
        callbacks = [NSMutableArray array];
        if (completion) {
            [callbacks addObject:completion];
        }
        pendingCompletions[normPK] = callbacks;
    }
    
    // Cookies must be read on the main thread.
    dispatch_async(dispatch_get_main_queue(), ^{
        WKHTTPCookieStore *cookieStore = [WKWebsiteDataStore defaultDataStore].httpCookieStore;
        [cookieStore getAllCookies:^(NSArray<NSHTTPCookie *> *webkitCookies) {
            
            NSString *urlString = [NSString stringWithFormat:@"https://www.instagram.com/api/v1/media/%@/info/", normPK];
            NSURL *url = [NSURL URLWithString:urlString];
            NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
            request.HTTPMethod = @"GET";

            // The same headers as the website.
            [request setValue:@"Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36" forHTTPHeaderField:@"User-Agent"];
            [request setValue:@"936619743392459" forHTTPHeaderField:@"X-IG-App-ID"];
            [request setValue:@"XMLHttpRequest" forHTTPHeaderField:@"X-Requested-With"];
            [request setValue:@"https://www.instagram.com/" forHTTPHeaderField:@"Referer"];

            // Uses the cookies of both the app and its web pages.
            NSMutableDictionary<NSString *, NSString *> *cookieDict = [NSMutableDictionary dictionary];
            for (NSHTTPCookie *cookie in [[NSHTTPCookieStorage sharedHTTPCookieStorage] cookiesForURL:url]) {
                if ([cookie.domain containsString:@"instagram.com"]) {
                    cookieDict[cookie.name] = cookie.value;
                }
            }
            for (NSHTTPCookie *cookie in webkitCookies) {
                if ([cookie.domain containsString:@"instagram.com"]) {
                    cookieDict[cookie.name] = cookie.value;
                }
            }

            // The session and account numbers are inside the app's authorization token.
            NSString *authHeader = spkAuthHeader();
            if ([authHeader hasPrefix:@"Bearer IGT:"]) {
                NSRange range = [authHeader rangeOfString:@":" options:NSBackwardsSearch];
                if (range.location != NSNotFound && range.location + 1 < authHeader.length) {
                    NSString *base64Part = [authHeader substringFromIndex:range.location + 1];
                    while (base64Part.length % 4 != 0) {
                        base64Part = [base64Part stringByAppendingString:@"="];
                    }
                    NSData *data = [[NSData alloc] initWithBase64EncodedString:base64Part options:NSDataBase64DecodingIgnoreUnknownCharacters];
                    if (data) {
                        id parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
                        if ([parsed isKindOfClass:[NSDictionary class]]) {
                            NSDictionary *json = (NSDictionary *)parsed;
                            NSString *sessionIDValue = json[@"sessionid"];
                            NSString *dsUserIDValue = json[@"ds_user_id"];
                            if (sessionIDValue.length > 0) {
                                cookieDict[@"sessionid"] = sessionIDValue;
                            }
                            if (dsUserIDValue.length > 0) {
                                cookieDict[@"ds_user_id"] = dsUserIDValue;
                            }
                        }
                    }
                }
            }

            // The token can also be stored as a cookie.
            if (cookieDict[@"authorization"] && !cookieDict[@"sessionid"]) {
                NSString *authCookieVal = cookieDict[@"authorization"];
                if ([authCookieVal hasPrefix:@"Bearer IGT:"]) {
                    NSRange range = [authCookieVal rangeOfString:@":" options:NSBackwardsSearch];
                    if (range.location != NSNotFound && range.location + 1 < authCookieVal.length) {
                        NSString *base64Part = [authCookieVal substringFromIndex:range.location + 1];
                        while (base64Part.length % 4 != 0) {
                            base64Part = [base64Part stringByAppendingString:@"="];
                        }
                        NSData *data = [[NSData alloc] initWithBase64EncodedString:base64Part options:NSDataBase64DecodingIgnoreUnknownCharacters];
                        if (data) {
                            id parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
                            if ([parsed isKindOfClass:[NSDictionary class]]) {
                                NSDictionary *json = (NSDictionary *)parsed;
                                if (json[@"sessionid"]) cookieDict[@"sessionid"] = json[@"sessionid"];
                                if (json[@"ds_user_id"]) cookieDict[@"ds_user_id"] = json[@"ds_user_id"];
                            }
                        }
                    }
                }
            }

            NSMutableArray<NSString *> *cookieHeaders = [NSMutableArray array];
            NSString *csrfToken = cookieDict[@"csrftoken"];
            for (NSString *name in cookieDict) {
                if ([name isEqualToString:@"authorization"]) {
                    continue; // Only used by the app.
                }
                [cookieHeaders addObject:[NSString stringWithFormat:@"%@=%@", name, cookieDict[name]]];
            }

            if (cookieHeaders.count > 0) {
                [request setValue:[cookieHeaders componentsJoinedByString:@"; "] forHTTPHeaderField:@"Cookie"];
            }
            if (csrfToken.length > 0) {
                [request setValue:csrfToken forHTTPHeaderField:@"X-CSRFToken"];
            }

            NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:request
                                                                         completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
                                                                             NSDictionary *parsedResponse = nil;
                                                                             if (data.length > 0) {
                                                                                 @try {
                                                                                     id parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
                                                                                     if ([parsed isKindOfClass:[NSDictionary class]]) {
                                                                                         parsedResponse = (NSDictionary *)parsed;
                                                                                     }
                                                                                 } @catch (__unused NSException *exception) {
                                                                                 }
                                                                             }
                                                                             
                                                                             NSArray<SPKAPICompletion> *callbacksToInvoke = nil;
                                                                             @synchronized (pendingCompletions) {
                                                                                 callbacksToInvoke = [pendingCompletions[normPK] copy];
                                                                                 [pendingCompletions removeObjectForKey:normPK];
                                                                             }
                                                                             
                                                                             dispatch_async(dispatch_get_main_queue(), ^{
                                                                                 for (SPKAPICompletion cb in callbacksToInvoke) {
                                                                                     cb(parsedResponse, error);
                                                                                 }
                                                                             });
                                                                         }];
            [task resume];
        }];
    });
}

+ (void)resolveUserForUsername:(NSString *)username
                    completion:(void (^)(NSDictionary *_Nullable userDict, NSError *_Nullable error))completion {
    NSString *cleanUsername = [SPKUtils usernameFromUserInput:username];
    if (cleanUsername.length == 0) {
        if (completion) {
            completion(nil, [NSError errorWithDomain:@"SPKInstagramAPI" code:400 userInfo:@{NSLocalizedDescriptionKey: @"Invalid username"}]);
        }
        return;
    }

    NSString *encodedUsername = [cleanUsername stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
    [self sendRequestWithMethod:@"GET"
                           path:[NSString stringWithFormat:@"users/%@/username_info/", encodedUsername]
                           body:nil
                     completion:^(NSDictionary *response, NSError *error) {
                         NSDictionary *user = [response[@"user"] isKindOfClass:[NSDictionary class]] ? response[@"user"] : nil;
                         if (user && (user[@"pk"] || user[@"id"])) {
                             NSMutableDictionary *mUser = [user mutableCopy];
                             if (!mUser[@"pk"] && mUser[@"id"]) mUser[@"pk"] = [mUser[@"id"] description];
                             if (completion) completion(mUser, nil);
                             return;
                         }

                         [self sendRequestWithMethod:@"GET"
                                                path:[NSString stringWithFormat:@"users/search/?q=%@", encodedUsername]
                                                body:nil
                                          completion:^(NSDictionary *searchResp, NSError *searchErr) {
                             NSArray *users = [searchResp[@"users"] isKindOfClass:[NSArray class]] ? searchResp[@"users"] : nil;
                             for (NSDictionary *u in users) {
                                 if ([u isKindOfClass:[NSDictionary class]]) {
                                     NSString *uName = [u[@"username"] description].lowercaseString;
                                     if ([uName isEqualToString:cleanUsername]) {
                                         NSMutableDictionary *mUser = [u mutableCopy];
                                         if (!mUser[@"pk"] && mUser[@"id"]) mUser[@"pk"] = [mUser[@"id"] description];
                                         if (completion) completion(mUser, nil);
                                         return;
                                     }
                                 }
                             }

                             [self sendRequestWithMethod:@"GET"
                                                    path:[NSString stringWithFormat:@"users/web_profile_info/?username=%@", encodedUsername]
                                                    body:nil
                                              completion:^(NSDictionary *webResp, NSError *webErr) {
                                 NSDictionary *webUser = [webResp[@"data"][@"user"] isKindOfClass:[NSDictionary class]] ? webResp[@"data"][@"user"] : webResp[@"user"];
                                 if ([webUser isKindOfClass:[NSDictionary class]] && (webUser[@"id"] || webUser[@"pk"])) {
                                     NSMutableDictionary *mUser = [webUser mutableCopy];
                                     if (!mUser[@"pk"] && mUser[@"id"]) mUser[@"pk"] = [mUser[@"id"] description];
                                     if (completion) completion(mUser, nil);
                                 } else {
                                     if (completion) completion(nil, webErr ?: searchErr ?: error);
                                 }
                             }];
                         }];
                     }];
}

@end
