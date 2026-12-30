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
/// The icons at the top of the menu.
- (SPKActionMenuSection *)quickSection;
- (SPKActionMenuSection *)topLevelSection;
- (NSArray<SPKActionMenuSection *> *)submenuSections;
- (nullable SPKActionMenuSection *)bulkSection;
- (NSArray<NSString *> *)bulkActionsInOrder;
/// What can be done with the photos chosen in "Select media": the actions of "Bulk", or all of them
/// when "Bulk" has none.
- (NSArray<NSString *> *)bulkSelectionActions;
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

// The parts of the menu: "quick" is the icons at the top, "menu" the first level and "bulk" the one
// for several photos. The others are submenus. An action is in one part, or in none.
FOUNDATION_EXPORT NSString *const kSPKActionMenuQuickSectionIdentifier;
FOUNDATION_EXPORT NSString *const kSPKActionMenuTopLevelSectionIdentifier;
FOUNDATION_EXPORT NSString *const kSPKActionMenuBulkSectionIdentifier;

// The most icons the top of the menu can have.
FOUNDATION_EXPORT NSUInteger const SPKActionMenuMaxCircles;
// The actions that can be an icon at the top, with their short name there.
FOUNDATION_EXPORT NSArray<NSString *> *SPKActionMenuCircleActions(void);
FOUNDATION_EXPORT NSString *SPKActionMenuCircleTitle(NSString *identifier);
// YES for an action of "Bulk" that is drawn as an icon at its top.
FOUNDATION_EXPORT BOOL SPKActionMenuBulkActionIsCircle(NSString *identifier);
// The actions of a submenu that are icons at its top: the ones that save, share and copy the audio.
FOUNDATION_EXPORT NSArray<NSString *> *SPKActionMenuCirclesOfSubmenu(SPKActionMenuSection *submenu, NSArray<NSString *> *visibleActions);

FOUNDATION_EXPORT NSString *SPKActionButtonTopicKeyForSource(SPKActionButtonSource source);
FOUNDATION_EXPORT NSString *SPKActionButtonTopicTitleForSource(SPKActionButtonSource source);
FOUNDATION_EXPORT NSArray<NSString *> *SPKActionButtonSupportedActionsForSource(SPKActionButtonSource source);
FOUNDATION_EXPORT NSArray<SPKActionMenuSection *> *SPKActionButtonDefaultSectionsForSource(SPKActionButtonSource source);
FOUNDATION_EXPORT NSArray<NSString *> *SPKActionButtonBulkDownloadSupportedActionsForSource(SPKActionButtonSource source);
FOUNDATION_EXPORT NSArray<NSString *> *SPKActionButtonBulkCopySupportedActionsForSource(SPKActionButtonSource source);

FOUNDATION_EXPORT NSArray<NSString *> *SPKProfileCopyInfoSupportedActions(void);
FOUNDATION_EXPORT NSArray<NSString *> *SPKProfileConfiguredCopyInfoActions(void);
FOUNDATION_EXPORT void SPKProfileSetConfiguredCopyInfoActions(NSArray<NSString *> *actions);

NS_ASSUME_NONNULL_END
