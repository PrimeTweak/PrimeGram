#import <Security/Security.h>
#import <objc/runtime.h>

#import "Header.h"
#import "../fishhook/fishhook.h"

// A sideloaded app cannot use Instagram's keychain group, so every request is given its own.

static OSStatus (*origSecItemAdd)(CFDictionaryRef attributes, CFTypeRef *result);
static OSStatus (*origSecItemCopyMatching)(CFDictionaryRef query, CFTypeRef *result);
static OSStatus (*origSecItemUpdate)(CFDictionaryRef query, CFDictionaryRef attributesToUpdate);
static OSStatus (*origSecItemDelete)(CFDictionaryRef query);

// A text, or the first one of a list.
static NSString *SPKStringFromEntitlementValue(id value) {
	if ([value isKindOfClass:[NSString class]] && [value length] > 0) {
		return value;
	}
	if ([value isKindOfClass:[NSArray class]]) {
		for (id entry in (NSArray *)value) {
			if ([entry isKindOfClass:[NSString class]] && [entry length] > 0) {
				return entry;
			}
		}
	}
	return nil;
}

static NSString *SPKAccessGroupFromEntitlements(void) {
	LSBundleProxy *bundleProxy = [objc_getClass("LSBundleProxy") bundleProxyForCurrentProcess];
	NSDictionary *entitlements = bundleProxy.entitlements;
	if (![entitlements isKindOfClass:[NSDictionary class]]) {
		return nil;
	}

	NSString *accessGroup = SPKStringFromEntitlementValue(entitlements[@"keychain-access-groups"]);
	if (accessGroup.length > 0) {
		return accessGroup;
	}

	NSString *applicationIdentifier = SPKStringFromEntitlementValue(entitlements[@"application-identifier"]);
	return applicationIdentifier.length > 0 ? applicationIdentifier : nil;
}

// Saves an empty item, then reads the group iOS gave it.
static NSString *SPKAccessGroupFromSentinelKeychainItem(void) {
	if (!origSecItemCopyMatching || !origSecItemAdd) return nil;

	NSDictionary *query = @{
		(__bridge NSString *)kSecClass: (__bridge NSString *)kSecClassGenericPassword,
		(__bridge NSString *)kSecAttrAccount: @"SPKSideloadFixGenericEntry",
		(__bridge NSString *)kSecAttrService: @"SPKSideloadFix",
		(__bridge NSString *)kSecReturnAttributes: (id)kCFBooleanTrue,
	};
	NSMutableDictionary *attributes = [query mutableCopy];
	attributes[(__bridge NSString *)kSecValueData] = [NSData data];

	CFTypeRef result = nil;
	OSStatus status = origSecItemCopyMatching((__bridge CFDictionaryRef)query, &result);
	if (status == errSecItemNotFound) {
		status = origSecItemAdd((__bridge CFDictionaryRef)attributes, &result);
	}
	if (status != errSecSuccess || !result) {
		if (result) CFRelease(result);
		return nil;
	}

	id resultObject = (__bridge id)result;
	NSString *accessGroup = [resultObject isKindOfClass:[NSDictionary class]]
		? [resultObject objectForKey:(__bridge NSString *)kSecAttrAccessGroup]
		: nil;
	accessGroup = [accessGroup copy];
	CFRelease(result);
	return accessGroup.length > 0 ? accessGroup : nil;
}

// The keychain group this copy of the app can use, or nil. Asked again until it is known.
static NSString *SPKSideloadAccessGroup(void) {
	static NSString *accessGroup;
	static NSObject *resolutionLock;
	static BOOL loggedResolutionFailure = NO;
	static dispatch_once_t lockOnceToken;
	dispatch_once(&lockOnceToken, ^{
		resolutionLock = [NSObject new];
	});

	@synchronized (resolutionLock) {
		if (accessGroup.length > 0) return accessGroup;

		accessGroup = [(SPKAccessGroupFromSentinelKeychainItem() ?: SPKAccessGroupFromEntitlements()) copy];
		if (accessGroup.length > 0) return accessGroup;

		if (!loggedResolutionFailure) {
			loggedResolutionFailure = YES;
			SPKSideloadLog(@"No usable keychain group");
		}
		return nil;
	}
}

// A copy with the right group, or NULL when nothing has to change. `injectWhenMissing` adds the
// group when there is none.
static CFDictionaryRef SPKCopyDictionaryByReplacingAccessGroup(CFDictionaryRef dictionary, BOOL injectWhenMissing) {
	NSDictionary *source = (__bridge NSDictionary *)dictionary;
	if (![source isKindOfClass:[NSDictionary class]]) return NULL;

	NSString *accessGroup = SPKSideloadAccessGroup();
	BOOL hasGroup = source[(__bridge NSString *)kSecAttrAccessGroup] != nil;
	if (accessGroup.length == 0 || (!hasGroup && !injectWhenMissing)) return NULL;

	NSMutableDictionary *mutableDictionary = [source mutableCopy];
	mutableDictionary[(__bridge NSString *)kSecAttrAccessGroup] = accessGroup;
	return (CFDictionaryRef)CFBridgingRetain(mutableDictionary);
}

static OSStatus zxSecItemAdd(CFDictionaryRef attributes, CFTypeRef *result) {
	CFDictionaryRef patchedAttributes = SPKCopyDictionaryByReplacingAccessGroup(attributes, YES);
	OSStatus status = origSecItemAdd(patchedAttributes ?: attributes, result);
	if (patchedAttributes) CFRelease(patchedAttributes);
	return status;
}

static OSStatus zxSecItemCopyMatching(CFDictionaryRef query, CFTypeRef *result) {
	CFDictionaryRef patchedQuery = SPKCopyDictionaryByReplacingAccessGroup(query, YES);
	OSStatus status = origSecItemCopyMatching(patchedQuery ?: query, result);
	if (patchedQuery) CFRelease(patchedQuery);
	return status;
}

// The new values keep their group when they have none, so the item never moves.
static OSStatus zxSecItemUpdate(CFDictionaryRef query, CFDictionaryRef attributesToUpdate) {
	CFDictionaryRef patchedQuery = SPKCopyDictionaryByReplacingAccessGroup(query, YES);
	CFDictionaryRef patchedAttributes = SPKCopyDictionaryByReplacingAccessGroup(attributesToUpdate, NO);
	OSStatus status = origSecItemUpdate(patchedQuery ?: query, patchedAttributes ?: attributesToUpdate);
	if (patchedQuery) CFRelease(patchedQuery);
	if (patchedAttributes) CFRelease(patchedAttributes);
	return status;
}

static OSStatus zxSecItemDelete(CFDictionaryRef query) {
	CFDictionaryRef patchedQuery = SPKCopyDictionaryByReplacingAccessGroup(query, YES);
	OSStatus status = origSecItemDelete(patchedQuery ?: query);
	if (patchedQuery) CFRelease(patchedQuery);
	return status;
}

void rebindSecFuncs() {
	struct rebinding rebinds[4] = {
		{"SecItemAdd", (void *)zxSecItemAdd, (void **)&origSecItemAdd},
		{"SecItemCopyMatching", (void *)zxSecItemCopyMatching, (void **)&origSecItemCopyMatching},
		{"SecItemUpdate", (void *)zxSecItemUpdate, (void **)&origSecItemUpdate},
		{"SecItemDelete", (void *)zxSecItemDelete, (void **)&origSecItemDelete}
	};
	if (rebind_symbols(rebinds, 4) != 0) SPKSideloadLog(@"The keychain could not be redirected");
}
