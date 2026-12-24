#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Reads values from the objects of a chat. nil when a name does not exist.

/// Reads a stored value.
FOUNDATION_EXPORT id _Nullable SPKDirectIvarValue(id _Nullable object, const char *name);

/// Asks for a value by its name.
FOUNDATION_EXPORT id _Nullable SPKDirectValueForSelectorNamed(id _Nullable object, NSString *selectorName);

/// The same, another way.
FOUNDATION_EXPORT id _Nullable SPKDirectValueForKey(id _Nullable object, NSString *key);

/// A text, or nil when empty.
FOUNDATION_EXPORT NSString *_Nullable SPKDirectStringValue(id _Nullable value);

NS_ASSUME_NONNULL_END
