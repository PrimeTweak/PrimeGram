#pragma once

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SPKAppIconItem : NSObject

@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) NSString *displayName;
@property (nonatomic, copy) NSArray<NSString *> *iconFiles;
@property (nonatomic) BOOL isPrimary;

@end

@interface SPKAppIconCatalog : NSObject

+ (NSArray<SPKAppIconItem *> *)availableAppIcons;
+ (nullable SPKAppIconItem *)currentAppIcon;
+ (NSString *)currentAppIconIdentifier;
+ (nullable SPKAppIconItem *)appIconWithIdentifier:(nullable NSString *)identifier;
+ (nullable UIImage *)imageForAppIcon:(SPKAppIconItem *)item;

/// Remembers the chosen icon, because iOS does not always report it on a sideloaded app.
+ (void)setStoredSelectedIdentifier:(nullable NSString *)identifier;

/// Applies the saved icon when the app shows another one, after a settings import for example.
+ (void)applyStoredIconIfNeeded;

/// The icon picked in PrimeGram, nil when none ever was. An empty text is the default icon.
+ (nullable NSString *)storedSelectedIdentifier;

/// Changes the app icon. Every change made by the tweak goes through here, so the reset guard
/// lets it pass.
+ (void)setSystemAlternateIconName:(nullable NSString *)name
                        completion:(nullable void (^)(NSError *_Nullable error))completion;

/// YES while the tweak itself is changing the icon.
+ (BOOL)isPerformingOwnedIconWrite;

@end

NS_ASSUME_NONNULL_END
