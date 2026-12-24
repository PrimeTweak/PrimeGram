#import <Foundation/Foundation.h>
#import <os/log.h>

static inline void SPKSideloadLog(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);
static inline void SPKSideloadLog(NSString *format, ...) {
	va_list args;
	va_start(args, format);
	NSString *message = [[NSString alloc] initWithFormat:format arguments:args];
	va_end(args);
	os_log_error(OS_LOG_DEFAULT, "[PrimeGram SideloadFix] %{public}@", message);
}

extern void rebindSecFuncs();

extern BOOL createDirectoryIfNotExists(NSString *path);
extern NSURL *getAppGroupPathIfExists();
extern BOOL isAppExtensionProcess(void);

@interface LSBundleProxy: NSObject
@property(nonatomic, assign, readonly) NSDictionary *entitlements;
@property(nonatomic, assign, readonly) NSDictionary *groupContainerURLs;
+ (instancetype)bundleProxyForCurrentProcess;
@end
