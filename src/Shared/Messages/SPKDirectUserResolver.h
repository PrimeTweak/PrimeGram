// Finds an account from its number, in what Instagram has in memory.

#import <Foundation/Foundation.h>

#ifdef __cplusplus
extern "C" {
#endif

void spkDirectUserResolverSetActiveApplicator(id applicator);

id _Nullable spkDirectUserResolverUserForPK(NSString *_Nullable pk);
NSString *_Nullable spkDirectUserResolverUsernameForPK(NSString *_Nullable pk);
NSString *_Nullable spkDirectUserResolverProfilePicURLStringForPK(NSString *_Nullable pk);

// Reads a value of an account.
NSString *_Nullable spkDirectUserResolverPKFromUser(id _Nullable user);
NSString *_Nullable spkDirectUserResolverUsernameFromUser(id _Nullable user);
NSString *_Nullable spkDirectUserResolverProfilePicURLStringFromUser(id _Nullable user);

#ifdef __cplusplus
}
#endif
