#import "SPKFileDMUploadCoordinator.h"

#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <objc/message.h>

#import "../../Utils.h"
#import "../Messages/SPKDirectReflection.h"
#import "../UI/SPKNotificationCenter.h"

// Instagram's own limit, checked in its picker and not in what sends the file.
static unsigned long long const kSPKFileDMMaximumSize = 25ULL * 1024 * 1024;

static SEL SPKFileDMSendSelector(void) {
    return NSSelectorFromString(@"fileSharingController:didUploadFileWithURL:");
}

static id SPKFileDMMember(id object, NSString *name) {
    return SPKDirectValueForSelectorNamed(object, name)
               ?: SPKDirectIvarValue(object, [@"_" stringByAppendingString:name].UTF8String);
}

static id SPKFileDMControllerFromTarget(id target) {
    id featureDelegate = SPKFileDMMember(target, @"featureDelegate");
    NSArray *owners = @[
        target ?: NSNull.null,
        SPKFileDMMember(target, @"threadViewControllerContext") ?: NSNull.null,
        featureDelegate ?: NSNull.null,
        SPKFileDMMember(featureDelegate, @"threadViewControllerContext") ?: NSNull.null,
        SPKFileDMMember(featureDelegate, @"composerTapHandler") ?: NSNull.null,
    ];
    for (id owner in owners) {
        id controller = SPKFileDMMember(owner, @"fileSharingController");
        if ([controller respondsToSelector:SPKFileDMSendSelector()])
            return controller;
    }
    return nil;
}

@interface SPKFileDMUploadCoordinator () <UIDocumentPickerDelegate>
@property (nonatomic, strong) id controller;
@end

// The picker holds its delegate weakly.
static SPKFileDMUploadCoordinator *sSPKActiveFileDMUpload;

@implementation SPKFileDMUploadCoordinator

+ (BOOL)senderTargetSupportsFileUpload:(id)senderTarget {
    return SPKFileDMControllerFromTarget(senderTarget) != nil;
}

+ (void)presentFilePickerForSenderTarget:(id)senderTarget presenter:(UIViewController *)presenter {
    id controller = SPKFileDMControllerFromTarget(senderTarget);
    if (!controller || !presenter) {
        [self notifyFailure:@"This chat doesn't take files."];
        return;
    }
    SPKFileDMUploadCoordinator *coordinator = [self new];
    coordinator.controller = controller;
    sSPKActiveFileDMUpload = coordinator;

    // A copy, because a sideloaded app is refused access to the original.
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[ UTTypeData ] asCopy:YES];
    picker.delegate = coordinator;
    [presenter presentViewController:picker animated:YES completion:nil];
}

+ (void)notifyFailure:(NSString *)reason {
    SPKNotify(kSPKNotificationDownloadShare, @"Could not send file", reason, @"error_filled", SPKNotificationToneError);
}

- (void)documentPicker:(UIDocumentPickerViewController *)picker didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    sSPKActiveFileDMUpload = nil;
    NSURL *url = urls.firstObject;
    NSNumber *size = nil;
    if (!url || ![url getResourceValue:&size forKey:NSURLFileSizeKey error:nil] || size.unsignedLongLongValue == 0) {
        [SPKFileDMUploadCoordinator notifyFailure:@"The file is empty or can't be read."];
        return;
    }
    if (size.unsignedLongLongValue > kSPKFileDMMaximumSize) {
        [SPKFileDMUploadCoordinator notifyFailure:@"Instagram takes files up to 25 MB."];
        return;
    }
    ((void (*)(id, SEL, id, id))objc_msgSend)(self.controller, SPKFileDMSendSelector(), SPKDirectIvarValue(self.controller, "fileSharingController"), url);
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)picker {
    sSPKActiveFileDMUpload = nil;
}

@end
