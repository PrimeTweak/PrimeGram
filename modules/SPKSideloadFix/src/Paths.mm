#import <objc/runtime.h>

#import "Header.h"

BOOL createDirectoryIfNotExists(NSString *path) {
	NSFileManager *fileManager = [NSFileManager defaultManager];
	if ([fileManager fileExistsAtPath:path]) {
		return YES;
	}

	NSError *error = nil;
	[fileManager createDirectoryAtPath:path
		   withIntermediateDirectories:YES
							attributes:nil
								 error:&error];

	if (error) {
		SPKSideloadLog(@"Could not create the folder %@: %@", path, error);
		return NO;
	}

	return YES;
}

// The folder of the first app group, or nil. Asked again until it is known.
NSURL *getAppGroupPathIfExists() {
	static NSURL *cachedAppGroupPath = nil;
	if (cachedAppGroupPath) return cachedAppGroupPath;

	LSBundleProxy *bundleProxy = [objc_getClass("LSBundleProxy") bundleProxyForCurrentProcess];
	NSDictionary *entitlements = bundleProxy.entitlements;
	if (![entitlements isKindOfClass:[NSDictionary class]]) return nil;

	NSArray *appGroups = entitlements[@"com.apple.security.application-groups"];
	if (appGroups.count == 0) return nil;

	NSDictionary *appGroupsPaths = bundleProxy.groupContainerURLs;
	if (![appGroupsPaths isKindOfClass:[NSDictionary class]]) return nil;

	cachedAppGroupPath = appGroupsPaths[appGroups.firstObject];
	return cachedAppGroupPath;
}
