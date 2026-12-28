#pragma once

#import "ActionButtonCore.h"
#import "SPKActionMenuSection.h"
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface SPKActionButtonConfiguration : NSObject

@property (nonatomic) SPKActionButtonSource source;
@property (nonatomic, copy) NSString *topicTitle;
@property (nonatomic, copy) NSArray<NSString *> *supportedActions;
@property (nonatomic, strong) NSMutableArray<SPKActionMenuSection *> *sections;
@property (nonatomic, strong) NSMutableArray<NSString *> *disabledActions;
@property (nonatomic, strong) NSMutableArray<NSString *> *unassignedActions;
// The actions removed from "Bulk".
@property (nonatomic, strong) NSMutableArray<NSString *> *excludedBulkActions;

+ (instancetype)configurationForSource:(SPKActionButtonSource)source
                            topicTitle:(NSString *)topicTitle
                      supportedActions:(NSArray<NSString *> *)supportedActions
                       defaultSections:(NSArray<SPKActionMenuSection *> *)defaultSections;

- (NSString *)configDefaultsKey;
- (SPKActionMenuSection *)topLevelSection;
- (NSArray<SPKActionMenuSection *> *)submenuSections;
- (nullable SPKActionMenuSection *)bulkSection;
- (NSArray<NSString *> *)bulkActionsInOrder;
/// Every action "Bulk" can hold here. None on a profile.
- (NSArray<NSString *> *)supportedBulkActions;
- (void)setBulkActions:(NSArray<NSString *> *)actions;
- (SPKActionMenuSection *)addSubmenu;
- (void)moveSubmenuFromIndex:(NSInteger)sourceIndex toIndex:(NSInteger)destinationIndex;
- (NSDictionary *)dictionaryRepresentation;
- (void)save;
- (void)normalize;
- (nullable SPKActionMenuSection *)sectionWithIdentifier:(NSString *)identifier;
- (NSArray<SPKActionMenuSection *> *)visibleSections;
- (nullable NSString *)sectionIdentifierForAction:(NSString *)identifier;
- (void)setAction:(NSString *)identifier assignedToSectionIdentifier:(nullable NSString *)sectionIdentifier;
/// Puts the actions of a section in the order of a longer list.
- (void)arrangeActionsInSectionIdentifier:(NSString *)sectionIdentifier like:(NSArray<NSString *> *)order;
- (void)moveActionInSectionIdentifier:(NSString *)sectionIdentifier fromIndex:(NSInteger)sourceIndex toIndex:(NSInteger)destinationIndex;

@end

// The parts of the menu: "menu" is the first level, the others are submenus, and "bulk" is for
// several photos. An action can also be in none of them.
FOUNDATION_EXPORT NSString *const kSPKActionMenuTopLevelSectionIdentifier;
FOUNDATION_EXPORT NSString *const kSPKActionMenuBulkSectionIdentifier;

// The actions also drawn as circles at the top of the menu, with their name and their icon there.
// One that is taken out of the menu loses its circle.
FOUNDATION_EXPORT NSArray<NSString *> *SPKActionMenuCircleActions(void);
FOUNDATION_EXPORT NSString *SPKActionMenuCircleTitle(NSString *identifier);
FOUNDATION_EXPORT NSString *SPKActionMenuCircleIconName(NSString *identifier);

FOUNDATION_EXPORT NSString *SPKActionButtonTopicKeyForSource(SPKActionButtonSource source);
FOUNDATION_EXPORT NSString *SPKActionButtonTopicTitleForSource(SPKActionButtonSource source);
FOUNDATION_EXPORT NSArray<NSString *> *SPKActionButtonSupportedActionsForSource(SPKActionButtonSource source);
FOUNDATION_EXPORT NSArray<SPKActionMenuSection *> *SPKActionButtonDefaultSectionsForSource(SPKActionButtonSource source);
FOUNDATION_EXPORT NSArray<NSString *> *SPKActionButtonBulkDownloadSupportedActionsForSource(SPKActionButtonSource source);
FOUNDATION_EXPORT NSArray<NSString *> *SPKActionButtonBulkCopySupportedActionsForSource(SPKActionButtonSource source);
// The actions for several photos, taken from the ones for a single photo.
FOUNDATION_EXPORT NSArray<NSString *> *SPKActionButtonConfiguredBulkDownloadActionsForSource(SPKActionButtonSource source);
FOUNDATION_EXPORT NSArray<NSString *> *SPKActionButtonConfiguredBulkCopyActionsForSource(SPKActionButtonSource source);

FOUNDATION_EXPORT NSArray<NSString *> *SPKProfileCopyInfoSupportedActions(void);
FOUNDATION_EXPORT NSArray<NSString *> *SPKProfileConfiguredCopyInfoActions(void);
FOUNDATION_EXPORT void SPKProfileSetConfiguredCopyInfoActions(NSArray<NSString *> *actions);

NS_ASSUME_NONNULL_END
