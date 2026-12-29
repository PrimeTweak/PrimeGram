#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <substrate.h>

// The rows added to the + menu of a chat and to the menu of a message. What each one does is
// written in other files.

#import "../../AssetUtils.h"
#import "../../Shared/ActionButton/ActionButtonCore.h"
#import "../../Shared/ActionButton/SPKActionDescriptor.h"
#import "../../Shared/Audio/SPKAudioDMUploadCoordinator.h"
#import "../../Shared/Audio/SPKAudioDownloadCoordinator.h"
#import "../../Shared/Audio/SPKAudioItem.h"
#import "../../Shared/Gallery/SPKGallerySaveMetadata.h"
#import "../../Shared/MediaUpload/SPKFileDMUploadCoordinator.h"
#import "../../Shared/MediaUpload/SPKMediaDMUploadCoordinator.h"
#import "../../Shared/Messages/SPKDirectAudioResolver.h"
#import "../../Shared/Messages/SPKDirectMenuElement.h"
#import "../../Shared/Messages/SPKDirectReflection.h"
#import "../../Shared/MobileConfig/SPKMobileConfigOverrides.h"
#import "../../Shared/UI/SPKNotificationCenter.h"
#import "../../Shared/UI/SPKSheet.h"
#import "../../Utils.h"
#import "DMGifSave.h"
#import "DMGifTitle.h"

static __unsafe_unretained id sSPKDMComposerForOverflowMenu = nil;
// The + menu goes through two places, so each row is added in one of them only.
static BOOL sSPKDMComposerAudioInjected = NO;
static BOOL sSPKDMComposerMediaInjected = NO;
static BOOL sSPKDMComposerFileInjected = NO;
static BOOL sSPKDMAudioRowPending = NO;
static id sSPKDMAudioRowViewModel = nil;

static id (*orig_SPKDMPrismMenuViewInit3)(id, SEL, NSArray *, id, BOOL);
static id (*orig_SPKDMPrismMenuViewInit5)(id, SEL, NSArray *, id, BOOL, BOOL, BOOL);
static id (*orig_SPKDMPrismMenuInit3)(id, SEL, NSArray *, id, BOOL);
static id (*orig_SPKDMPrismMenuInit6)(id, SEL, NSArray *, id, BOOL, BOOL, BOOL, BOOL);


static id SPKDMComposerSenderTarget(id composer) {
    if ([composer respondsToSelector:@selector(buttonDelegate)]) {
        return ((id (*)(id, SEL))objc_msgSend)(composer, @selector(buttonDelegate));
    }
    // The real message field can be inside another object.
    id innerComposer = SPKDirectValueForSelectorNamed(composer, @"composer");
    if ([innerComposer respondsToSelector:@selector(buttonDelegate)]) {
        return ((id (*)(id, SEL))objc_msgSend)(innerComposer, @selector(buttonDelegate));
    }
    return nil;
}

static id SPKDMComposerFromOverflowController(id overflowController) {
    return SPKDirectIvarValue(overflowController, "_delegate");
}

static BOOL SPKDMUploadMenuEnabled(void) {
    return [SPKUtils getBoolPref:@"msgs_upload_audio_messages"] ||
           [SPKUtils getBoolPref:@"msgs_upload_gallery_media"] ||
           [SPKUtils getBoolPref:@"msgs_send_files"];
}

static id SPKDMMenuItem(NSString *title, UIImage *image, void (^handler)(id item)) {
    Class menuItemClass = NSClassFromString(@"IGDSMenuItem");
    SEL initializer = NSSelectorFromString(@"initWithTitle:image:handler:");
    if (![menuItemClass instancesRespondToSelector:initializer])
        return nil;
    return ((id (*)(id, SEL, id, id, id))objc_msgSend)([menuItemClass alloc], initializer, title, image, handler);
}

static id SPKDMUploadAudioMenuItemForComposer(id composer) {
    id senderTarget = SPKDMComposerSenderTarget(composer);
    BOOL supports = [SPKAudioDMUploadCoordinator senderTargetSupportsAudioUpload:senderTarget];
    if (!supports) {
        return nil;
    }

    __weak id weakComposer = composer;
    return SPKDMMenuItem(@"Audio files", [SPKAssetUtils instagramIconNamed:@"audio_upload" pointSize:24.0], ^(__unused id item) {
        id strongComposer = weakComposer;
        if (!strongComposer)
            return;
        UIView *composerView = [strongComposer isKindOfClass:UIView.class] ? (UIView *)strongComposer : nil;
        UIViewController *presenter = (composerView ? [SPKUtils viewControllerForAncestralView:composerView] : nil) ?: topMostController();
        [SPKAudioDMUploadCoordinator presentUploadPickerForSenderTarget:senderTarget
                                                              presenter:presenter
                                                             sourceView:composerView];
    });
}

static id SPKDMUploadMediaMenuItemForComposer(id composer) {
    id senderTarget = SPKDMComposerSenderTarget(composer);
    BOOL supports = [SPKMediaDMUploadCoordinator senderTargetSupportsMediaUpload:senderTarget];
    if (!supports) {
        return nil;
    }

    __weak id weakComposer = composer;
    return SPKDMMenuItem(@"Gallery", [SPKAssetUtils instagramIconNamed:@"sparkle_gallery" pointSize:24.0], ^(__unused id item) {
        id strongComposer = weakComposer;
        if (!strongComposer)
            return;
        UIView *composerView = [strongComposer isKindOfClass:UIView.class] ? (UIView *)strongComposer : nil;
        UIViewController *presenter = (composerView ? [SPKUtils viewControllerForAncestralView:composerView] : nil) ?: topMostController();
        [SPKMediaDMUploadCoordinator presentGalleryUploadPickerForSenderTarget:senderTarget
                                                                     presenter:presenter
                                                                    sourceView:composerView];
    });
}

// What the file row does, or nil when there is none.
static void (^SPKDMUploadFileHandler(id composer))(void) {
    if (sSPKDMComposerFileInjected)
        return nil;
    id senderTarget = SPKDMComposerSenderTarget(composer);
    if (![SPKUtils getBoolPref:@"msgs_send_files"] || ![SPKFileDMUploadCoordinator senderTargetSupportsFileUpload:senderTarget])
        return nil;
    __weak id weakComposer = composer;
    return ^{
        id strongComposer = weakComposer;
        if (!strongComposer)
            return;
        UIView *composerView = [strongComposer isKindOfClass:UIView.class] ? (UIView *)strongComposer : nil;
        UIViewController *presenter = (composerView ? [SPKUtils viewControllerForAncestralView:composerView] : nil) ?: topMostController();
        [SPKFileDMUploadCoordinator presentFilePickerForSenderTarget:senderTarget presenter:presenter];
    };
}

static UIImage *SPKDMUploadFileIcon(void) {
    return [SPKAssetUtils instagramIconNamed:@"document" pointSize:24.0];
}

// The rows of the + menu. The audio row is added later when it can open inside the menu.
static NSArray *SPKDMComposerExtraMenuItems(id composer) {
    NSMutableArray *items = [NSMutableArray array];
    BOOL audioPref = [SPKUtils getBoolPref:@"msgs_upload_audio_messages"];
    BOOL mediaPref = [SPKUtils getBoolPref:@"msgs_upload_gallery_media"];
    if (mediaPref && !sSPKDMComposerMediaInjected) {
        id mediaItem = SPKDMUploadMediaMenuItemForComposer(composer);
        if (mediaItem) {
            [items addObject:mediaItem];
            sSPKDMComposerMediaInjected = YES;
        }
    }
    void (^fileHandler)(void) = SPKDMUploadFileHandler(composer);
    if (fileHandler) {
        id fileItem = SPKDMMenuItem(@"Files", SPKDMUploadFileIcon(), ^(__unused id item) {
            fileHandler();
        });
        if (fileItem) {
            [items addObject:fileItem];
            sSPKDMComposerFileInjected = YES;
        }
    }
    if (audioPref && !sSPKDMComposerAudioInjected && !SPKDirectPrismSubmenuAvailable()) {
        id audioItem = SPKDMUploadAudioMenuItemForComposer(composer);
        if (audioItem) {
            [items addObject:audioItem];
            sSPKDMComposerAudioInjected = YES;
        }
    }
    return items;
}

// The audio rows. The sound is looked for only after a tap.
static void SPKDMRunAudioAction(id viewModel, SPKAudioAction action, NSString *notificationIdentifier);

static NSArray<SPKDirectMenuAction *> *SPKDMAudioActionsForViewModel(id viewModel) {
    __strong id capturedViewModel = viewModel;
    NSArray<NSArray *> *specs = @[
        @[ kSPKActionDownloadAudio, @(SPKAudioActionSaveToFiles), kSPKNotificationDownloadAudio ],
        @[ kSPKActionDownloadAudioShare, @(SPKAudioActionConvertAndShare), kSPKNotificationDownloadAudioShare ],
        @[ kSPKActionDownloadAudioGallery, @(SPKAudioActionConvertAndSaveToGallery), kSPKNotificationDownloadAudioGallery ],
        @[ kSPKActionPlayAudio, @(SPKAudioActionPlay), kSPKNotificationPlayAudio ],
        @[ kSPKActionCopyAudioURL, @(SPKAudioActionCopyURL), kSPKNotificationCopyAudioURL ],
    ];

    NSMutableArray<SPKDirectMenuAction *> *actions = [NSMutableArray arrayWithCapacity:specs.count];
    for (NSArray *spec in specs) {
        SPKAudioAction action = (SPKAudioAction)[spec[1] integerValue];
        NSString *notificationIdentifier = spec[2];
        SPKDirectMenuAction *menuAction =
            [SPKDirectMenuAction actionWithTitle:SPKActionButtonTitleForIdentifier(spec[0])
                                           image:[SPKAssetUtils instagramIconNamed:SPKActionDescriptorIconName(spec[0]) pointSize:24.0]
                                         handler:^{
                                             SPKDMRunAudioAction(capturedViewModel, action, notificationIdentifier);
                                         }];
        if (menuAction)
            [actions addObject:menuAction];
    }
    return [actions copy];
}

static void SPKDMRunAudioAction(id viewModel, SPKAudioAction action, NSString *notificationIdentifier) {
    UIViewController *presenter = topMostController();
    UIView *sourceView = presenter.view;
    SPKAudioItem *audioItem = [SPKAudioDownloadCoordinator audioItemFromMediaObject:viewModel source:SPKAudioSourceDMs];
    if (!audioItem) {
        SPKNotify(kSPKNotificationDownloadShare,
                  @"Could not find the audio",
                  @"The link may have expired: open the chat again and retry.",
                  @"error",
                  SPKNotificationToneError);
        return;
    }

    SPKGallerySaveMetadata *metadata = [[SPKGallerySaveMetadata alloc] init];
    NSString *username = SPKDirectAudioResolvedUsername(viewModel);
    metadata.source = (int16_t)[audioItem gallerySource];
    metadata.sourceUsername = username.length > 0 ? username : (audioItem.artist.length > 0 ? audioItem.artist : @"direct");
    metadata.sourceMediaPK = audioItem.mediaIdentifier;
    metadata.sourceMediaURLString = audioItem.sourceURLString ?: audioItem.url.absoluteString;

    [SPKAudioDownloadCoordinator performAction:action
                                          item:audioItem
                                     presenter:presenter
                                    sourceView:sourceView
                                      metadata:metadata
                        notificationIdentifier:notificationIdentifier];
}

// For a menu that cannot open another one inside.
static void SPKDMPresentDownloadAudioActionsForViewModel(id viewModel) {
    UIViewController *presenter = topMostController();
    if (![SPKAudioDownloadCoordinator bestAudioURLFromMediaObject:viewModel]) {
        SPKNotify(kSPKNotificationDownloadShare,
                  @"Could not find the audio",
                  @"The link may have expired: open the chat again and retry.",
                  @"error",
                  SPKNotificationToneError);
        return;
    }

    NSMutableArray<SPKSetting *> *actions = [NSMutableArray array];
    for (SPKDirectMenuAction *action in SPKDMAudioActionsForViewModel(viewModel))
        [actions addObject:SPKSheetAction(action.title, action.image, action.handler)];
    SPKPresentActionSheet(presenter, @"Audio", actions);
}

static id SPKDMPrismAudioDownloadElement(id templateElement, id viewModel) {
    Class builderClass = NSClassFromString(@"IGDSPrismMenuItemBuilder");
    if (!builderClass || !templateElement || !viewModel)
        return nil;

    // Opens inside the menu, like Instagram's own "More".
    id submenu = SPKDirectPrismSubmenuElement(templateElement,
                                              @"Audio",
                                              [SPKAssetUtils instagramIconNamed:@"audio_upload" pointSize:24.0],
                                              SPKDMAudioActionsForViewModel(viewModel));
    if (submenu)
        return submenu;

    SEL initSelector = @selector(initWithTitle:);
    SEL imageSelector = @selector(withImage:);
    SEL handlerSelector = @selector(withHandler:);
    SEL buildSelector = @selector(build);
    if (![builderClass instancesRespondToSelector:initSelector] ||
        ![builderClass instancesRespondToSelector:imageSelector] ||
        ![builderClass instancesRespondToSelector:handlerSelector] ||
        ![builderClass instancesRespondToSelector:buildSelector]) {
        return nil;
    }

    __strong id capturedViewModel = viewModel;
    void (^handler)(void) = ^{
        SPKDMPresentDownloadAudioActionsForViewModel(capturedViewModel);
    };

    id builder = ((id (*)(id, SEL, id))objc_msgSend)([builderClass alloc], initSelector, @"Audio");
    builder = ((id (*)(id, SEL, id))objc_msgSend)(builder, imageSelector, [SPKAssetUtils instagramIconNamed:@"audio_upload" pointSize:24.0]);
    builder = ((id (*)(id, SEL, id))objc_msgSend)(builder, handlerSelector, handler);
    id menuItem = ((id (*)(id, SEL))objc_msgSend)(builder, buildSelector);
    if (!menuItem)
        return nil;

    id element = [[templateElement class] new];
    Ivar subtypeIvar = class_getInstanceVariable([templateElement class], "_subtype");
    Ivar itemIvar = class_getInstanceVariable([templateElement class], "_item_menuItem");
    if (!element || !subtypeIvar || !itemIvar)
        return nil;

    ptrdiff_t subtypeOffset = ivar_getOffset(subtypeIvar);
    *(uint64_t *)((uint8_t *)(__bridge void *)element + subtypeOffset) =
        *(uint64_t *)((uint8_t *)(__bridge void *)templateElement + subtypeOffset);
    object_setIvar(element, itemIvar, menuItem);
    return element;
}

// The three sources of a sound.
static NSArray<SPKDirectMenuAction *> *SPKDMAudioUploadSourceActionsForComposer(id composer, id senderTarget) {
    NSArray<NSArray *> *specs = @[
        @[ @"Select from Photos", @"photo", @(SPKAudioDMUploadSourcePhotos) ],
        @[ @"Select from Gallery", @"sparkle_gallery", @(SPKAudioDMUploadSourceGallery) ],
        @[ @"Select from Files", @"folder", @(SPKAudioDMUploadSourceFiles) ],
    ];

    __weak id weakComposer = composer;
    NSMutableArray<SPKDirectMenuAction *> *actions = [NSMutableArray arrayWithCapacity:specs.count];
    for (NSArray *spec in specs) {
        SPKAudioDMUploadSource source = (SPKAudioDMUploadSource)[spec[2] integerValue];
        SPKDirectMenuAction *action =
            [SPKDirectMenuAction actionWithTitle:spec[0]
                                           image:[SPKAssetUtils instagramIconNamed:spec[1] pointSize:24.0]
                                         handler:^{
                                             id strongComposer = weakComposer;
                                             if (!strongComposer)
                                                 return;
                                             UIView *composerView = [strongComposer isKindOfClass:UIView.class] ? (UIView *)strongComposer : nil;
                                             UIViewController *presenter = (composerView ? [SPKUtils viewControllerForAncestralView:composerView] : nil) ?: topMostController();
                                             [SPKAudioDMUploadCoordinator presentUploadPickerForSource:source
                                                                                          senderTarget:senderTarget
                                                                                             presenter:presenter
                                                                                            sourceView:composerView];
                                         }];
        if (action)
            [actions addObject:action];
    }
    return [actions copy];
}

static NSArray *SPKDMPrismUploadElementsForComposer(id composer, id templateElement) {
    if (!composer || !templateElement)
        return @[];

    id senderTarget = SPKDMComposerSenderTarget(composer);
    NSMutableArray *elements = [NSMutableArray array];

    if (!sSPKDMComposerMediaInjected &&
        [SPKUtils getBoolPref:@"msgs_upload_gallery_media"] &&
        [SPKMediaDMUploadCoordinator senderTargetSupportsMediaUpload:senderTarget]) {
        __weak id weakComposer = composer;
        id mediaElement = SPKDirectPrismMenuElement(templateElement,
                                                @"Gallery",
                                                [SPKAssetUtils instagramIconNamed:@"sparkle_gallery"
                                                                        pointSize:24.0],
                                                ^{
                                                    id strongComposer = weakComposer;
                                                    if (!strongComposer)
                                                        return;
                                                    UIView *composerView = [strongComposer isKindOfClass:UIView.class] ? (UIView *)strongComposer : nil;
                                                    UIViewController *presenter = (composerView ? [SPKUtils viewControllerForAncestralView:composerView] : nil) ?: topMostController();
                                                    [SPKMediaDMUploadCoordinator presentGalleryUploadPickerForSenderTarget:senderTarget
                                                                                                                 presenter:presenter
                                                                                                                sourceView:composerView];
                                                });
        if (mediaElement) {
            [elements addObject:mediaElement];
            sSPKDMComposerMediaInjected = YES;
        }
    }

    void (^fileHandler)(void) = SPKDMUploadFileHandler(composer);
    id fileElement = fileHandler ? SPKDirectPrismMenuElement(templateElement, @"Files", SPKDMUploadFileIcon(), fileHandler) : nil;
    if (fileElement) {
        [elements addObject:fileElement];
        sSPKDMComposerFileInjected = YES;
    }

    if (!sSPKDMComposerAudioInjected &&
        [SPKUtils getBoolPref:@"msgs_upload_audio_messages"] &&
        [SPKAudioDMUploadCoordinator senderTargetSupportsAudioUpload:senderTarget]) {
        __weak id weakComposer = composer;
        // The sources open inside the menu.
        id audioElement = SPKDirectPrismSubmenuElement(templateElement,
                                                       @"Audio files",
                                                       [SPKAssetUtils instagramIconNamed:@"audio_upload" pointSize:24.0],
                                                       SPKDMAudioUploadSourceActionsForComposer(composer, senderTarget));
        if (!audioElement) {
            audioElement = SPKDirectPrismMenuElement(templateElement,
                                                @"Audio files",
                                                [SPKAssetUtils instagramIconNamed:@"audio_upload"
                                                                        pointSize:24.0],
                                                ^{
                                                    id strongComposer = weakComposer;
                                                    if (!strongComposer)
                                                        return;
                                                    UIView *composerView = [strongComposer isKindOfClass:UIView.class] ? (UIView *)strongComposer : nil;
                                                    UIViewController *presenter = (composerView ? [SPKUtils viewControllerForAncestralView:composerView] : nil) ?: topMostController();
                                                    [SPKAudioDMUploadCoordinator presentUploadPickerForSenderTarget:senderTarget
                                                                                                          presenter:presenter
                                                                                                         sourceView:composerView];
                                                });
        }
        if (audioElement) {
            [elements addObject:audioElement];
            sSPKDMComposerAudioInjected = YES;
        }
    }

    return elements;
}

static NSArray *SPKDMPrismMenuElementsWithAudioDownload(NSArray *elements) {
    if (!sSPKDMAudioRowPending)
        return elements;
    sSPKDMAudioRowPending = NO;

    id viewModel = sSPKDMAudioRowViewModel;
    sSPKDMAudioRowViewModel = nil;
    if (![SPKUtils getBoolPref:@"msgs_download_audio_messages"] || ![elements isKindOfClass:NSArray.class] || elements.count == 0) {
        return elements;
    }

    id newElement = SPKDMPrismAudioDownloadElement(elements.firstObject, viewModel);
    if (!newElement)
        return elements;

    // Last, since it opens upward and would cover the menu.
    NSMutableArray *updated = [NSMutableArray arrayWithArray:elements];
    if (SPKDirectMenuContainsSparkleSubmenu(@[ newElement ])) {
        [updated addObject:newElement];
    } else {
        [updated insertObject:newElement atIndex:0];
    }
    return [updated copy];
}

// For a GIF: its name, then Save.
static NSArray *SPKDMPrismMenuElementsWithGifRows(NSArray *elements) {
    if (![elements isKindOfClass:NSArray.class] || elements.count == 0)
        return elements;

    NSArray *gifElements = [SPKDMGifTitleElementsForMenu(elements) arrayByAddingObjectsFromArray:SPKDMGifSaveElementsForMenu(elements)];
    return [gifElements arrayByAddingObjectsFromArray:elements];
}

static NSArray *SPKDMPrismMenuElementsWithInjections(NSArray *elements) {
    NSArray *updated = SPKDMPrismMenuElementsWithGifRows(elements);
    updated = SPKDMPrismMenuElementsWithAudioDownload(updated);
    if (!SPKDMUploadMenuEnabled() || !sSPKDMComposerForOverflowMenu ||
        ![updated isKindOfClass:NSArray.class] || updated.count == 0) {
        return updated;
    }

    NSArray *uploadElements = SPKDMPrismUploadElementsForComposer(sSPKDMComposerForOverflowMenu, updated.firstObject);
    if (uploadElements.count == 0)
        return updated;

    NSMutableArray *merged = [NSMutableArray arrayWithArray:updated];
    [merged addObjectsFromArray:uploadElements];
    return [merged copy];
}

// Lets the inner menu be wider than the first one, or long rows would be cut.
static void SPKDMAllowSubmenuDynamicWidth(id view, NSArray *elements) {
    SEL selector = @selector(setShouldAllowSubmenuDynamicWidth:);
    if (!SPKDirectMenuContainsSparkleSubmenu(elements) || ![view respondsToSelector:selector])
        return;
    ((void (*)(id, SEL, BOOL))objc_msgSend)(view, selector, YES);
}

static id SPKDMPrismMenuViewInit3(id self, SEL _cmd, NSArray *elements, id headerText, BOOL edrEnabled) {
    NSArray *injected = SPKDMPrismMenuElementsWithInjections(elements);
    id view = orig_SPKDMPrismMenuViewInit3(self, _cmd, injected, headerText, edrEnabled);
    SPKDMAllowSubmenuDynamicWidth(view, injected);
    SPKDMGifTitleRegisterMenuView(view);
    return view;
}

static id SPKDMPrismMenuViewInit5(id self, SEL _cmd, NSArray *elements, id headerText, BOOL edrEnabled, BOOL allowScrollingItems, BOOL allowMixedTextAlignment) {
    NSArray *injected = SPKDMPrismMenuElementsWithInjections(elements);
    id view = orig_SPKDMPrismMenuViewInit5(self, _cmd, injected, headerText, edrEnabled, allowScrollingItems, allowMixedTextAlignment);
    SPKDMAllowSubmenuDynamicWidth(view, injected);
    SPKDMGifTitleRegisterMenuView(view);
    return view;
}

static id SPKDMPrismMenuInit3(id self, SEL _cmd, NSArray *elements, id headerText, BOOL edrEnabled) {
    id menu = orig_SPKDMPrismMenuInit3(self, _cmd, SPKDMPrismMenuElementsWithInjections(elements), headerText, edrEnabled);
    SPKDMGifTitleRegisterMenuView(menu);
    return menu;
}

// Instagram draws the + menu with this one.
static id SPKDMPrismMenuInit6(id self,
                              SEL _cmd,
                              NSArray *elements,
                              id headerText,
                              BOOL edrEnabled,
                              BOOL allowScrollingItems,
                              BOOL allowMixedTextAlignment,
                              BOOL enableScrollToDismiss) {
    id menu = orig_SPKDMPrismMenuInit6(self,
                                       _cmd,
                                       SPKDMPrismMenuElementsWithInjections(elements),
                                       headerText,
                                       edrEnabled,
                                       allowScrollingItems,
                                       allowMixedTextAlignment,
                                       enableScrollToDismiss);
    SPKDMGifTitleRegisterMenuView(menu);
    return menu;
}

static void SPKDMSetUploadComposerContext(id composer) {
    sSPKDMComposerForOverflowMenu = composer;
    sSPKDMComposerAudioInjected = NO;
    sSPKDMComposerMediaInjected = NO;
    sSPKDMComposerFileInjected = NO;
}

static void SPKDMClearUploadComposerContext(void) {
    sSPKDMComposerForOverflowMenu = nil;
    sSPKDMComposerAudioInjected = NO;
    sSPKDMComposerMediaInjected = NO;
    sSPKDMComposerFileInjected = NO;
}

// Remembers the message whose menu is about to open.
static void SPKDMNoteMessageMenuViewModel(id viewModel) {
    SPKDMGifTitleNoteMenuViewModel(viewModel);
    SPKDMGifSaveNoteMenuViewModel(viewModel);
    if ([SPKUtils getBoolPref:@"downloads_audio_enabled"] &&
        [SPKUtils getBoolPref:@"msgs_download_audio_messages"] &&
        [SPKAudioDownloadCoordinator bestAudioURLFromMediaObject:viewModel]) {
        sSPKDMAudioRowPending = YES;
        sSPKDMAudioRowViewModel = viewModel;
    }
}

%group SPKDirectMessageMenuHooks

%hook IGDirectComposerOverflowController

- (id)_menuWithItems:(id)items {
    id composer = SPKDMComposerFromOverflowController(self);
    if (!SPKDMUploadMenuEnabled() || !composer) {
        return %orig;
    }

    SPKDMSetUploadComposerContext(composer);
    id result = %orig;
    SPKDMClearUploadComposerContext();
    return result;
}

%end

static id SPKDMProcessMenuItems(id menuItems) {
    if (sSPKDMComposerForOverflowMenu && [menuItems isKindOfClass:NSArray.class]) {
        NSArray *extraItems = SPKDMComposerExtraMenuItems(sSPKDMComposerForOverflowMenu);
        if (extraItems.count > 0) {
            NSMutableArray *mutableItems = [(NSArray *)menuItems mutableCopy];
            [mutableItems addObjectsFromArray:extraItems];
            return [mutableItems copy];
        }
    }
    return menuItems;
}

%hook IGDSMenu

- (id)initWithMenuItems:(id)menuItems {
    return %orig(SPKDMProcessMenuItems(menuItems));
}

- (id)initWithMenuItems:(id)menuItems edr:(_Bool)edr {
    return %orig(SPKDMProcessMenuItems(menuItems), edr);
}

- (id)initWithMenuItems:(id)menuItems edr:(_Bool)edr headerLabelText:(id)headerLabelText {
    return %orig(SPKDMProcessMenuItems(menuItems), edr, headerLabelText);
}

- (id)initWithMenuItems:(id)menuItems edr:(_Bool)edr headerLabelText:(id)headerLabelText enableScrollToDismiss:(_Bool)enableScrollToDismiss {
    return %orig(SPKDMProcessMenuItems(menuItems), edr, headerLabelText, enableScrollToDismiss);
}

- (id)initWithMenuItemsWithoutUIWindow:(id)menuItems edr:(_Bool)edr headerLabelText:(id)headerLabelText {
    return %orig(SPKDMProcessMenuItems(menuItems), edr, headerLabelText);
}

%end

%hook _TtC32IGDirectMessageMenuConfiguration32IGDirectMessageMenuConfiguration

+ (id)menuConfigurationWithEligibleOptions:(id)options
                          messageViewModel:(id)viewModel
                               contentType:(id)contentType
                                 isSticker:(_Bool)isSticker
                            isMusicSticker:(_Bool)isMusicSticker
                          directNuxManager:(id)directNuxManager
                       sessionUserDefaults:(id)sessionUserDefaults
                              mobileConfig:(id)mobileConfig
                               userSession:(id)userSession
                                tapHandler:(id)tapHandler
                     moreSubmenuTapHandler:(id)moreSubmenuTapHandler
                 moreSubmenuItemTapHandler:(id)moreSubmenuItemTapHandler {
    id config = %orig(options, viewModel, contentType, isSticker, isMusicSticker, directNuxManager, sessionUserDefaults, mobileConfig,
                      userSession, tapHandler, moreSubmenuTapHandler, moreSubmenuItemTapHandler);
    SPKDMNoteMessageMenuViewModel(viewModel);
    return config;
}

%end

%end

// Instagram has a second message field, with a + menu that cannot receive these rows. Its switch
// answers "no" while one of them is on.
static void SPKDMKeepClassicMessageField(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        SPKMobileConfigParamSpec const spec = {16, SPKMobileConfigParamTypeInteger};
        unsigned long long param = 0;
        if (!SPKMobileConfigResolveParams(110297, &spec, 1, &param))
            return;
        for (NSString *prefKey in @[ @"msgs_upload_audio_messages", @"msgs_upload_gallery_media", @"msgs_send_files" ]) {
            SPKMobileConfigOverrideInteger(param, prefKey, 0);
        }
    });
}

extern "C" void SPKInstallDirectMessageMenuHooksIfNeeded(void) {
    // Sounds depend on the audio downloads switch; photos and files do not.
    BOOL audioFeatureEnabled = [SPKUtils getBoolPref:@"downloads_audio_enabled"] &&
                               ([SPKUtils getBoolPref:@"msgs_download_audio_messages"] ||
                                [SPKUtils getBoolPref:@"msgs_download_notes_audio"] ||
                                [SPKUtils getBoolPref:@"msgs_upload_audio_messages"]);
    BOOL uploadEnabled = [SPKUtils getBoolPref:@"msgs_upload_gallery_media"] || [SPKUtils getBoolPref:@"msgs_send_files"];
    if (!audioFeatureEnabled && !uploadEnabled && !SPKDMGifTitleEnabled() && !SPKDMGifSaveEnabled())
        return;
    if (SPKDMUploadMenuEnabled()) {
        SPKDMKeepClassicMessageField();
    }
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        %init(SPKDirectMessageMenuHooks);
        Class prismMenuViewClass = objc_getClass("IGDSPrismMenu.IGDSPrismMenuView");
        SEL init3 = @selector(initWithMenuElements:headerText:edrEnabled:);
        if (prismMenuViewClass && [prismMenuViewClass instancesRespondToSelector:init3]) {
            MSHookMessageEx(prismMenuViewClass,
                            init3,
                            (IMP)SPKDMPrismMenuViewInit3,
                            (IMP *)&orig_SPKDMPrismMenuViewInit3);
        }
        SEL init5 = @selector(initWithMenuElements:headerText:edrEnabled:allowScrollingItems:allowMixedTextAlignment:);
        if (prismMenuViewClass && [prismMenuViewClass instancesRespondToSelector:init5]) {
            MSHookMessageEx(prismMenuViewClass,
                            init5,
                            (IMP)SPKDMPrismMenuViewInit5,
                            (IMP *)&orig_SPKDMPrismMenuViewInit5);
        }
        Class prismMenuClass = objc_getClass("IGDSPrismMenu.IGDSPrismMenu");
        if (prismMenuClass && [prismMenuClass instancesRespondToSelector:init3]) {
            MSHookMessageEx(prismMenuClass,
                            init3,
                            (IMP)SPKDMPrismMenuInit3,
                            (IMP *)&orig_SPKDMPrismMenuInit3);
        }
        SEL init6 = @selector(initWithMenuElements:headerText:edrEnabled:allowScrollingItems:allowMixedTextAlignment:enableScrollToDismiss:);
        if (prismMenuClass && [prismMenuClass instancesRespondToSelector:init6]) {
            MSHookMessageEx(prismMenuClass,
                            init6,
                            (IMP)SPKDMPrismMenuInit6,
                            (IMP *)&orig_SPKDMPrismMenuInit6);
        }
    });
}
