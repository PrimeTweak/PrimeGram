#import "SPKDirectInboxMenu.h"

#import <objc/message.h>
#import <objc/runtime.h>
#import <substrate.h>

#import "../../Utils.h"
#import "../ActionButton/ActionButtonLookupUtils.h"

@interface SPKDirectInboxMenuEntry : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, assign) NSInteger order;
@property (nonatomic, copy) SPKDirectInboxMenuProvider provider;
@end

@implementation SPKDirectInboxMenuEntry
@end

@interface SPKDirectInboxMenuTransformerEntry : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, assign) NSInteger order;
@property (nonatomic, copy) SPKDirectInboxMenuTransformer transformer;
@end

@implementation SPKDirectInboxMenuTransformerEntry
@end

static NSMutableArray<SPKDirectInboxMenuEntry *> *SPKDirectInboxMenuEntries;
static NSMutableArray<SPKDirectInboxMenuTransformerEntry *> *SPKDirectInboxMenuTransformerEntries;

static id (*SPKDirectOrigInboxContextMenu)(id, SEL, id);

void SPKDirectInboxMenuRegisterProvider(NSString *identifier, NSInteger order, SPKDirectInboxMenuProvider provider) {
    if (identifier.length == 0 || !provider)
        return;
    if (!SPKDirectInboxMenuEntries)
        SPKDirectInboxMenuEntries = [NSMutableArray array];

    [SPKDirectInboxMenuEntries filterUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(SPKDirectInboxMenuEntry *entry, NSDictionary *bindings) {
                                    return ![entry.identifier isEqualToString:identifier];
                                }]];

    SPKDirectInboxMenuEntry *entry = [SPKDirectInboxMenuEntry new];
    entry.identifier = identifier;
    entry.order = order;
    entry.provider = provider;
    [SPKDirectInboxMenuEntries addObject:entry];
    [SPKDirectInboxMenuEntries sortUsingComparator:^NSComparisonResult(SPKDirectInboxMenuEntry *a, SPKDirectInboxMenuEntry *b) {
        if (a.order == b.order)
            return [a.identifier compare:b.identifier];
        return a.order < b.order ? NSOrderedAscending : NSOrderedDescending;
    }];
}

void SPKDirectInboxMenuRegisterTransformer(NSString *identifier, NSInteger order, SPKDirectInboxMenuTransformer transformer) {
    if (identifier.length == 0 || !transformer)
        return;
    if (!SPKDirectInboxMenuTransformerEntries)
        SPKDirectInboxMenuTransformerEntries = [NSMutableArray array];

    [SPKDirectInboxMenuTransformerEntries filterUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(SPKDirectInboxMenuTransformerEntry *entry, NSDictionary *bindings) {
                                               return ![entry.identifier isEqualToString:identifier];
                                           }]];

    SPKDirectInboxMenuTransformerEntry *entry = [SPKDirectInboxMenuTransformerEntry new];
    entry.identifier = identifier;
    entry.order = order;
    entry.transformer = transformer;
    [SPKDirectInboxMenuTransformerEntries addObject:entry];
    [SPKDirectInboxMenuTransformerEntries sortUsingComparator:^NSComparisonResult(SPKDirectInboxMenuTransformerEntry *a, SPKDirectInboxMenuTransformerEntry *b) {
        if (a.order == b.order)
            return [a.identifier compare:b.identifier];
        return a.order < b.order ? NSOrderedAscending : NSOrderedDescending;
    }];
}

// The chat of the pressed row.
static id SPKDirectInboxMenuViewModelForIndexPath(id controller, id indexPath) {
    id adapter = SPKKVCObject(controller, @"listAdapter");
    if (!adapter)
        adapter = [SPKUtils getIvarForObj:controller name:"_listAdapter"];
    if (!adapter)
        adapter = [SPKUtils getIvarForObj:controller name:"listAdapter"];
    if (!adapter || ![indexPath respondsToSelector:@selector(section)]) {
        return nil;
    }

    SEL sectionControllerSelector = NSSelectorFromString(@"sectionControllerForSection:");
    if (![adapter respondsToSelector:sectionControllerSelector]) {
        return nil;
    }

    NSInteger section = [(NSIndexPath *)indexPath section];
    id sectionController = ((id (*)(id, SEL, NSInteger))objc_msgSend)(adapter, sectionControllerSelector, section);
    id viewModel = SPKKVCObject(sectionController, @"viewModel");
    if (!viewModel)
        viewModel = [SPKUtils getIvarForObj:sectionController name:"_viewModel"];
    if (!viewModel)
        viewModel = SPKKVCObject(sectionController, @"item");
    if (!viewModel)
        viewModel = [SPKUtils getIvarForObj:sectionController name:"_item"];

    return viewModel;
}

static id SPKDirectInboxMenuWrapConfigurationForViewModel(id viewModel, id configuration) {
    if (SPKDirectInboxMenuEntries.count == 0 && SPKDirectInboxMenuTransformerEntries.count == 0)
        return configuration;
    if (![configuration isKindOfClass:[UIContextMenuConfiguration class]])
        return configuration;
    if (!viewModel)
        return configuration;

    SPKDirectThreadContext *context = SPKDirectThreadContextFromInboxViewModel(viewModel);
    if (context.threadId.length == 0) {
        return configuration;
    }

    UIContextMenuConfiguration *original = (UIContextMenuConfiguration *)configuration;
    UIContextMenuActionProvider originalProvider = SPKKVCObject(original, @"actionProvider");
    UIContextMenuContentPreviewProvider originalPreview = SPKKVCObject(original, @"previewProvider");
    id<NSCopying> originalIdentifier = SPKKVCObject(original, @"identifier");
    NSArray<SPKDirectInboxMenuEntry *> *entries = [SPKDirectInboxMenuEntries copy];
    NSArray<SPKDirectInboxMenuTransformerEntry *> *transformerEntries = [SPKDirectInboxMenuTransformerEntries copy];

    UIContextMenuActionProvider wrappedProvider = ^UIMenu *(NSArray<UIMenuElement *> *suggestedActions) {
        UIMenu *baseMenu = nil;
        @try {
            baseMenu = originalProvider ? originalProvider(suggestedActions) : [UIMenu menuWithChildren:suggestedActions ?: @[]];
        } @catch (NSException *exception) {
            SPKLog(@"Messages", @"Instagram's chat menu failed: %@", exception);
            return [UIMenu menuWithChildren:suggestedActions ?: @[]];
        }
        if (![baseMenu isKindOfClass:[UIMenu class]]) {
            return [UIMenu menuWithChildren:suggestedActions ?: @[]];
        }

        for (SPKDirectInboxMenuTransformerEntry *entry in transformerEntries) {
            UIMenu *transformedMenu = nil;
            @try {
                transformedMenu = entry.transformer(context, viewModel, baseMenu);
            } @catch (NSException *exception) {
                SPKLog(@"Messages", @"Chat menu change %@ failed: %@", entry.identifier, exception);
                continue;
            }
            if ([transformedMenu isKindOfClass:[UIMenu class]])
                baseMenu = transformedMenu;
        }

        NSMutableArray<UIMenuElement *> *sparkleElements = [NSMutableArray array];
        for (SPKDirectInboxMenuEntry *entry in entries) {
            NSArray<UIMenuElement *> *elements = nil;
            @try {
                elements = entry.provider(context, viewModel);
            } @catch (NSException *exception) {
                SPKLog(@"Messages", @"Chat menu rows %@ failed: %@", entry.identifier, exception);
                continue;
            }
            for (UIMenuElement *element in elements ?: @[]) {
                if ([element isKindOfClass:[UIMenuElement class]])
                    [sparkleElements addObject:element];
            }
        }
        if (sparkleElements.count == 0)
            return baseMenu;

        // After Instagram's own rows.
        NSMutableArray<UIMenuElement *> *children = [baseMenu.children mutableCopy] ?: [NSMutableArray array];
        [children addObjectsFromArray:sparkleElements];
        return [baseMenu menuByReplacingChildren:children];
    };

    return [UIContextMenuConfiguration configurationWithIdentifier:originalIdentifier
                                                  previewProvider:originalPreview
                                                   actionProvider:wrappedProvider];
}

static id SPKDirectInboxMenuWrapConfiguration(id controller, id indexPath, id configuration) {
    if (![configuration isKindOfClass:[UIContextMenuConfiguration class]])
        return configuration;
    return SPKDirectInboxMenuWrapConfigurationForViewModel(SPKDirectInboxMenuViewModelForIndexPath(controller, indexPath),
                                                           configuration);
}

static id SPKDirectInboxContextMenu(id self, SEL _cmd, id indexPath) {
    return SPKDirectInboxMenuWrapConfiguration(self, indexPath, SPKDirectOrigInboxContextMenu(self, _cmd, indexPath));
}

void SPKDirectInboxMenuInstallHooksIfNeeded(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        Class inbox = SPKDirectInboxClass();
        SEL selector = NSSelectorFromString(@"networkingCoordinator_contextMenuConfigurationForThreadCellAtIndexPath:");
        if (inbox && class_getInstanceMethod(inbox, selector))
            MSHookMessageEx(inbox, selector, (IMP)SPKDirectInboxContextMenu, (IMP *)&SPKDirectOrigInboxContextMenu);
    });
}
