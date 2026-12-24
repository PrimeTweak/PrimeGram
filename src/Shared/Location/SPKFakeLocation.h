#import <CoreLocation/CoreLocation.h>
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Sent when the fake location or the saved places change.
FOUNDATION_EXPORT NSNotificationName const SPKFakeLocationDidChangeNotification;

FOUNDATION_EXPORT NSString *const kSPKFakeLocationEnabledKey;
FOUNDATION_EXPORT NSString *const kSPKFakeLocationPlaceKey;
FOUNDATION_EXPORT NSString *const kSPKFakeLocationSavedPlacesKey;
FOUNDATION_EXPORT NSString *const kSPKFakeLocationMapButtonKey;

/// A saved place. Its identifier tells two places with the same name apart.
@interface SPKFakeLocationPlace : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy, nullable) NSString *address;
@property (nonatomic, assign) CLLocationCoordinate2D coordinate;

+ (instancetype)placeWithName:(NSString *)name address:(nullable NSString *)address coordinate:(CLLocationCoordinate2D)coordinate;
+ (nullable instancetype)placeFromDictionary:(nullable id)dictionary;
- (NSDictionary *)dictionaryRepresentation;
/// The address, or the coordinates.
- (NSString *)displaySubtitle;
@end

@interface SPKFakeLocation : NSObject

/// YES when it is on and a place is chosen.
+ (BOOL)isActive;
+ (BOOL)isEnabled;
+ (nullable SPKFakeLocationPlace *)currentPlace;

/// NO without a place, so the map opens instead.
+ (BOOL)setEnabled:(BOOL)enabled;
/// Chooses a place, and turns the option on if asked.
+ (void)applyPlace:(SPKFakeLocationPlace *)place enable:(BOOL)enable;

+ (NSArray<SPKFakeLocationPlace *> *)savedPlaces;
+ (void)addSavedPlace:(SPKFakeLocationPlace *)place;
+ (void)removeSavedPlaceWithIdentifier:(NSString *)identifier;
+ (void)renameSavedPlaceWithIdentifier:(NSString *)identifier toName:(NSString *)name;
+ (BOOL)savedPlaceMatchesCurrent:(SPKFakeLocationPlace *)place;

/// The place given to Instagram, or nil when off. Can be asked from anywhere.
+ (nullable CLLocation *)spoofedLocation;

/// Reads the settings again. Main thread only.
+ (void)reloadCache;

/// Asks Instagram to update the map now.
+ (void)pushToFriendsMap;

@end

NS_ASSUME_NONNULL_END
