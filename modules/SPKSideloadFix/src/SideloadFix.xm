#import "Header.h"

static NSString * const SPKOriginalInstagramBundleIdentifier = @"com.burbn.instagram";

static BOOL SPKIsMainBundle(NSBundle *bundle) {
	// Not in the notification extension, which has its own identifier: with another one, iOS
	// cannot reach it and closes it after 30 seconds.
	if (isAppExtensionProcess()) {
		return NO;
	}
	return bundle != nil && bundle == [NSBundle mainBundle];
}

static NSURL *redirectedAppGroupURL(NSString *groupIdentifier) {
	if (![groupIdentifier hasPrefix:@"group"]) return nil;

	if (NSURL *appGroupURL = getAppGroupPathIfExists()) {
		return [appGroupURL URLByAppendingPathComponent:groupIdentifier];
	}

	NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
	NSString *documentsPath = [paths lastObject];
	if (!documentsPath) return nil;

	NSString *fakePath = [documentsPath stringByAppendingPathComponent:groupIdentifier];
	return [NSURL fileURLWithPath:fakePath];
}

// iCloud needs a permission that a sideloaded app does not have, so it is turned off.
%hook CKContainer
- (id)_setupWithContainerID:(id)a options:(id)b { return nil; }
- (id)_initWithContainerIdentifier:(id)a { return nil; }
%end

%hook CKEntitlements
- (id)initWithEntitlementsDict:(NSDictionary *)entitlements {
	NSMutableDictionary *mutEntitlements = [entitlements mutableCopy];
	[mutEntitlements removeObjectForKey:@"com.apple.developer.icloud-container-environment"];
	[mutEntitlements removeObjectForKey:@"com.apple.developer.icloud-services"];
	return %orig([mutEntitlements copy]);
}
%end

// The folder shared with the extensions, or a folder of the app when there is none.
%hook NSFileManager
- (NSURL *)containerURLForSecurityApplicationGroupIdentifier:(NSString *)groupIdentifier {
	if (NSURL *fakeAppGroupURL = redirectedAppGroupURL(groupIdentifier)) {
		createDirectoryIfNotExists(fakeAppGroupURL.path);
		return fakeAppGroupURL;
	}

	return %orig(groupIdentifier);
}
%end

BOOL isAppExtensionProcess(void) {
	static BOOL cached = NO;
	static dispatch_once_t onceToken;
	dispatch_once(&onceToken, ^{
		cached = ([[NSBundle mainBundle] infoDictionary][@"NSExtension"] != nil);
	});
	return cached;
}

// The extensions read the settings from the same shared folder.
%hook NSUserDefaults
- (id)_initWithSuiteName:(NSString *)suiteName container:(NSURL *)container {
	if (!isAppExtensionProcess()) {
		return %orig(suiteName, container);
	}

	if (![suiteName hasPrefix:@"group"]) {
		return %orig(suiteName, container);
	}

	if (NSURL *customContainerURL = redirectedAppGroupURL(suiteName)) {
		createDirectoryIfNotExists(customContainerURL.path);
		return %orig(suiteName, customContainerURL);
	}

	SPKSideloadLog(@"No shared folder for the settings %@", suiteName);
	return %orig(suiteName, container);
}
%end

// A copy of Instagram installed under another identifier still answers with the original one,
// which its saved data depends on. Only for the app itself.
%hook NSBundle
- (NSString *)bundleIdentifier {
	NSString *runtimeIdentifier = %orig;
	if (SPKIsMainBundle(self) &&
		![runtimeIdentifier isEqualToString:SPKOriginalInstagramBundleIdentifier]) {
		return SPKOriginalInstagramBundleIdentifier;
	}
	return runtimeIdentifier;
}

- (id)objectForInfoDictionaryKey:(NSString *)key {
	id value = %orig(key);
	if (SPKIsMainBundle(self) &&
		[key isEqualToString:@"CFBundleIdentifier"] &&
		![value isEqual:SPKOriginalInstagramBundleIdentifier]) {
		return SPKOriginalInstagramBundleIdentifier;
	}
	return value;
}
%end

// Instagram opens its own links itself only when their scheme is in Info.plist. A signing app can
// remove that list, and then no mention or collaborator opens. These are the original ones.
%hook NSURL
- (BOOL)ig_isInternal {
	if (%orig) return YES;

	static NSSet<NSString *> *instagramSchemes;
	static dispatch_once_t onceToken;
	dispatch_once(&onceToken, ^{
		instagramSchemes = [NSSet setWithArray:@[
			@"instagram", @"instagram-auth", @"instagram-capture", @"instagram-notes-sharing", @"instagram-reels",
			@"instagram-secure-share", @"instagram-stories", @"fb124024574287414production"
		]];
	});
	NSString *scheme = self.scheme.lowercaseString;
	return scheme != nil && [instagramSchemes containsObject:scheme];
}
%end
