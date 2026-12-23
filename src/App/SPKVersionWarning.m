#import "SPKVersionWarning.h"

#import "../Shared/UI/SPKDialog.h"
#import "../Utils.h"
#import "SPKStabilityGuard.h"

// The Instagram version this PrimeGram is made for. Changes with each update.
static NSInteger const kSPKTestedInstagramVersion = 457;
static NSString *const kSPKWarnedInstagramVersionKey = @"app_last_unsupported_version";

void SPKPresentVersionWarningIfNeeded(void) {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSInteger version = [SPKUtils IGVersionString].integerValue;
    if (version <= 0 || version == kSPKTestedInstagramVersion || version == [defaults integerForKey:kSPKWarnedInstagramVersionKey] ||
        SPKStabilityGuardIsSafeStartupMode())
        return;

    BOOL shown = [SPKDialog presentFromController:nil
                                            title:[NSString stringWithFormat:@"Instagram %ld is not tested", (long)version]
                                          message:[NSString stringWithFormat:@"PrimeGram is made for %ld. Some options may not work until it is updated.", (long)kSPKTestedInstagramVersion]
                                          actions:@[ [SPKDialogAction actionWithTitle:@"OK" style:SPKDialogActionStyleCancel handler:nil] ]];
    if (shown)
        [defaults setInteger:version forKey:kSPKWarnedInstagramVersionKey];
}
