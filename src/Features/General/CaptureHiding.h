#pragma once

#import <Foundation/Foundation.h>

/// Marks a view whose content disappears from screenshots and recordings when that option is
/// on. Set it before adding anything to the view.
FOUNDATION_EXPORT const NSInteger kSPKCaptureFollowIndicatorTag;

FOUNDATION_EXPORT void SPKInstallCaptureHidingHooksIfNeeded(void);
