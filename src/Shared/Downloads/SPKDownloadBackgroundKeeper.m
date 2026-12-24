#import "SPKDownloadBackgroundKeeper.h"

#import "../../InstagramHeaders.h"
#import "../../Utils.h"
#import "../UI/SPKDialog.h"
#import "SPKDownloadTypes.h"

#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>
#import <UserNotifications/UserNotifications.h>

// How often the remaining time is checked.
static NSTimeInterval const kSPKKeeperWatchdogInterval = 5.0;
// The silence starts with this much time left.
static NSTimeInterval const kSPKKeeperEscalationThreshold = 20.0;

static NSString *const kSPKKeeperReasonDrained = @"queue drained";
// Recognizes this notification among Instagram's.
NSString *const kSPKDownloadFinishedNotificationMarker = @"spk_downloads_finished";

// A silent sound of one second, created when needed.
static NSString *_Nullable SPKSilentAudioFilePath(void) {
    static NSString *cached = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"spk-download-silence.wav"];
        uint32_t const sampleRate = 8000;
        uint16_t const channels = 1;
        uint16_t const bitsPerSample = 16;
        uint32_t const blockAlign = channels * (bitsPerSample / 8);
        uint32_t const byteRate = sampleRate * blockAlign;
        uint32_t const dataBytes = byteRate; // one second
        uint32_t const riffSize = 36 + dataBytes;
        uint16_t const pcmFormat = 1;
        uint32_t const fmtChunkSize = 16;

        NSMutableData *wav = [NSMutableData dataWithCapacity:44 + dataBytes];
        [wav appendBytes:"RIFF" length:4];
        [wav appendBytes:&riffSize length:4];
        [wav appendBytes:"WAVEfmt " length:8];
        [wav appendBytes:&fmtChunkSize length:4];
        [wav appendBytes:&pcmFormat length:2];
        [wav appendBytes:&channels length:2];
        [wav appendBytes:&sampleRate length:4];
        [wav appendBytes:&byteRate length:4];
        [wav appendBytes:&blockAlign length:2];
        [wav appendBytes:&bitsPerSample length:2];
        [wav appendBytes:"data" length:4];
        [wav appendBytes:&dataBytes length:4];
        [wav increaseLengthBy:dataBytes];

        if ([wav writeToFile:path atomically:YES])
            cached = path;
        else
            SPKLog(@"Downloads", @"Could not write the silent sound file");
    });
    return cached;
}

@interface SPKDownloadBackgroundKeeper ()
@property (nonatomic, assign) BOOL hasActiveWork;
@property (nonatomic, assign) BOOL inBackground;
@property (nonatomic, assign) UIBackgroundTaskIdentifier backgroundTask;
@property (nonatomic, strong, nullable) dispatch_source_t watchdog;
@property (nonatomic, strong, nullable) AVAudioPlayer *silencePlayer;
@property (nonatomic, copy, nullable) NSString *restoreCategory;
@property (nonatomic, copy, nullable) NSString *restoreMode;
@property (nonatomic, assign) AVAudioSessionCategoryOptions restoreOptions;
@property (nonatomic, assign) NSTimeInterval armedAt;
@property (nonatomic, assign) NSUInteger succeededWhileArmed;
@property (nonatomic, assign) NSUInteger failedWhileArmed;
@property (nonatomic, assign) BOOL destinationIsUniform;
@property (nonatomic, assign) SPKDownloadDestination uniformDestination;
@end

@implementation SPKDownloadBackgroundKeeper

+ (SPKDownloadBackgroundKeeper *)shared {
    static SPKDownloadBackgroundKeeper *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        shared = [SPKDownloadBackgroundKeeper new];
    });
    return shared;
}

- (instancetype)init {
    if (!(self = [super init]))
        return nil;
    _backgroundTask = UIBackgroundTaskInvalid;
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserver:self selector:@selector(applicationDidEnterBackground) name:UIApplicationDidEnterBackgroundNotification object:nil];
    [center addObserver:self selector:@selector(applicationWillEnterForeground) name:UIApplicationWillEnterForegroundNotification object:nil];
    [center addObserver:self selector:@selector(applicationWillTerminate) name:UIApplicationWillTerminateNotification object:nil];
    return self;
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

// Read each time, so the switch works right away.
- (BOOL)isEnabled {
    return [SPKUtils getBoolPref:kSPKDownloadBackgroundKey];
}

#pragma mark - State

- (void)setHasActiveWork:(BOOL)hasActiveWork {
    if (NSThread.isMainThread) {
        [self applyActiveWork:hasActiveWork];
        return;
    }
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf applyActiveWork:hasActiveWork];
    });
}

- (void)applyActiveWork:(BOOL)hasActiveWork {
    if (_hasActiveWork == hasActiveWork)
        return;
    _hasActiveWork = hasActiveWork;
    if (!hasActiveWork) {
        [self stopKeepAliveWithReason:kSPKKeeperReasonDrained];
    } else if (self.inBackground) {
        [self startKeepAlive];
    }
}

- (void)applicationDidEnterBackground {
    self.inBackground = YES;
    if (self.hasActiveWork)
        [self startKeepAlive];
}

- (void)applicationWillEnterForeground {
    self.inBackground = NO;
    [self stopKeepAliveWithReason:@"returned to foreground"];
}

- (void)applicationWillTerminate {
    [self stopKeepAliveWithReason:@"app terminating"];
}

#pragma mark - Keepalive

- (void)startKeepAlive {
    if (![self isEnabled]) {
        return;
    }
    if (self.armedAt <= 0) {
        self.armedAt = NSDate.date.timeIntervalSince1970;
        self.succeededWhileArmed = 0;
        self.failedWhileArmed = 0;
        self.destinationIsUniform = YES;
    }
    [self beginBackgroundTaskIfNeeded];
    [self startWatchdog];
}

- (void)stopKeepAliveWithReason:(NSString *)reason {
    BOOL wasArmed = self.armedAt > 0;
    // Only when everything ended while the app was away.
    if (wasArmed && self.inBackground && [reason isEqualToString:kSPKKeeperReasonDrained])
        [self postFinishedNotification];
    self.armedAt = 0;
    [self stopWatchdog];
    [self stopSilentAudio];
    [self endBackgroundTask];
}

- (void)beginBackgroundTaskIfNeeded {
    if (self.backgroundTask != UIBackgroundTaskInvalid)
        return;
    UIApplication *app = UIApplication.sharedApplication;
    if (!app)
        return;
    __weak typeof(self) weakSelf = self;
    self.backgroundTask = [app beginBackgroundTaskWithName:@"com.sparkle.downloads.keepalive"
                                         expirationHandler:^{
                                             // By now, the silence keeps the app running if
                                             // needed.
                                             [weakSelf endBackgroundTask];
                                         }];
}

- (void)endBackgroundTask {
    UIBackgroundTaskIdentifier task = self.backgroundTask;
    if (task == UIBackgroundTaskInvalid)
        return;
    self.backgroundTask = UIBackgroundTaskInvalid;
    [UIApplication.sharedApplication endBackgroundTask:task];
}

- (void)startWatchdog {
    if (self.watchdog)
        return;
    dispatch_source_t timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
    dispatch_source_set_timer(timer,
                              dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kSPKKeeperWatchdogInterval * NSEC_PER_SEC)),
                              (uint64_t)(kSPKKeeperWatchdogInterval * NSEC_PER_SEC),
                              (uint64_t)(NSEC_PER_SEC / 2));
    __weak typeof(self) weakSelf = self;
    dispatch_source_set_event_handler(timer, ^{
        [weakSelf watchdogFired];
    });
    self.watchdog = timer;
    dispatch_resume(timer);
}

- (void)stopWatchdog {
    if (!self.watchdog)
        return;
    dispatch_source_cancel(self.watchdog);
    self.watchdog = nil;
}

- (void)watchdogFired {
    if (!self.hasActiveWork || !self.inBackground || ![self isEnabled]) {
        [self stopKeepAliveWithReason:@"no longer needed"];
        return;
    }
    if (self.silencePlayer.isPlaying)
        return;
    NSTimeInterval remaining = UIApplication.sharedApplication.backgroundTimeRemaining;
    // iOS gives a huge number when there is no limit.
    if (!isfinite(remaining) || remaining > 1e6)
        return;
    if (remaining <= kSPKKeeperEscalationThreshold)
        [self startSilentAudio];
}

#pragma mark - Finish notification

- (void)noteItemFinishedWithSuccess:(BOOL)success destination:(SPKDownloadDestination)destination {
    if (NSThread.isMainThread) {
        [self applyItemFinishedWithSuccess:success destination:destination];
        return;
    }
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf applyItemFinishedWithSuccess:success destination:destination];
    });
}

- (void)applyItemFinishedWithSuccess:(BOOL)success destination:(SPKDownloadDestination)destination {
    if (self.armedAt <= 0)
        return;
    if (!success) {
        self.failedWhileArmed++;
        return;
    }
    if (self.succeededWhileArmed == 0)
        self.uniformDestination = destination;
    else if (destination != self.uniformDestination)
        self.destinationIsUniform = NO;
    self.succeededWhileArmed++;
}

- (nullable NSString *)finishedNotificationBody {
    NSUInteger saved = self.succeededWhileArmed;
    NSUInteger failed = self.failedWhileArmed;
    if (saved == 0 && failed == 0)
        return nil;
    NSString *failedText = [NSString stringWithFormat:@"%lu failed", (unsigned long)failed];
    if (saved == 0)
        return failedText;

    NSString *savedText = [NSString stringWithFormat:saved == 1 ? @"%lu item saved" : @"%lu items saved", (unsigned long)saved];
    if (self.destinationIsUniform && failed == 0) {
        savedText = [NSString stringWithFormat:@"%1$@ to %2$@",
                                               savedText,
                                               SPKDownloadDestinationDisplayName(self.uniformDestination)];
    }
    if (failed == 0)
        return savedText;
    return [NSString stringWithFormat:@"%1$@, %2$@", savedText, failedText];
}

- (void)postFinishedNotification {
    if (![SPKUtils getBoolPref:kSPKDownloadBackgroundNotificationKey])
        return;
    NSString *body = [self finishedNotificationBody];
    if (!body.length)
        return;

    UNMutableNotificationContent *content = [UNMutableNotificationContent new];
    content.title = @"Downloads finished";
    content.body = body;
    content.userInfo = @{kSPKDownloadFinishedNotificationMarker : @YES};
    content.sound = UNNotificationSound.defaultSound;

    UNNotificationRequest *request = [UNNotificationRequest requestWithIdentifier:NSUUID.UUID.UUIDString
                                                                         content:content
                                                                         trigger:nil];
    [UNUserNotificationCenter.currentNotificationCenter addNotificationRequest:request
                                                        withCompletionHandler:^(NSError *error) {
                                                            if (error)
                                                                SPKLog(@"Downloads", @"Finish notification failed: %@", error.localizedDescription);
                                                        }];
}

+ (void)requestNotificationAuthorization {
    UNUserNotificationCenter *center = UNUserNotificationCenter.currentNotificationCenter;
    [center getNotificationSettingsWithCompletionHandler:^(UNNotificationSettings *settings) {
        // iOS never asks twice.
        if (settings.authorizationStatus == UNAuthorizationStatusDenied) {
            [self presentAuthorizationDeniedAlert];
            return;
        }
        [center requestAuthorizationWithOptions:(UNAuthorizationOptionAlert | UNAuthorizationOptionSound)
                              completionHandler:^(BOOL granted, NSError *error) {
                                  if (granted)
                                      return;
                                  SPKLog(@"Downloads", @"Notifications were refused: %@", error.localizedDescription);
                                  [self presentAuthorizationDeniedAlert];
                              }];
    }];
}

+ (void)presentAuthorizationDeniedAlert {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *presenter = topMostController();
        if (!presenter)
            return;
        [SPKDialog presentFromController:presenter
                                   title:@"Notifications are turned off"
                                 message:@"Instagram is not allowed to send notifications, so it cannot tell you when downloads finish. Turn notifications on in iOS Settings."
                                 actions:@[
                                     [SPKDialogAction actionWithTitle:@"Cancel" style:SPKDialogActionStyleCancel handler:nil],
                                     [SPKDialogAction actionWithTitle:@"Open Settings"
                                                                style:SPKDialogActionStyleDefault
                                                              handler:^{
                                                                  NSURL *url = [NSURL URLWithString:UIApplicationOpenSettingsURLString];
                                                                  if (url)
                                                                      [UIApplication.sharedApplication openURL:url options:@{} completionHandler:nil];
                                                              }],
                                 ]];
    });
}

#pragma mark - Silent audio

- (void)startSilentAudio {
    if (self.silencePlayer.isPlaying)
        return;
    NSString *path = SPKSilentAudioFilePath();
    if (!path.length)
        return;

    AVAudioSession *session = AVAudioSession.sharedInstance;
    if (!self.restoreCategory) {
        self.restoreCategory = session.category;
        self.restoreMode = session.mode;
        self.restoreOptions = session.categoryOptions;
    }
    NSError *sessionError = nil;
    // Does not stop another sound.
    if (![session setCategory:AVAudioSessionCategoryPlayback
                         mode:AVAudioSessionModeDefault
                      options:AVAudioSessionCategoryOptionMixWithOthers
                        error:&sessionError]) {
        SPKLog(@"Downloads", @"Could not configure the audio session: %@", sessionError.localizedDescription);
        return;
    }
    if (![session setActive:YES error:&sessionError]) {
        SPKLog(@"Downloads", @"Could not activate the audio session: %@", sessionError.localizedDescription);
        return;
    }

    NSError *playerError = nil;
    AVAudioPlayer *player = [[AVAudioPlayer alloc] initWithContentsOfURL:[NSURL fileURLWithPath:path] error:&playerError];
    if (!player) {
        SPKLog(@"Downloads", @"Could not open the silent sound file: %@", playerError.localizedDescription);
        [self restoreAudioSession];
        return;
    }
    player.numberOfLoops = -1;
    player.volume = 1.0;
    if (![player play]) {
        SPKLog(@"Downloads", @"Could not start the silent sound");
        [self restoreAudioSession];
        return;
    }
    self.silencePlayer = player;
}

- (void)stopSilentAudio {
    if (!self.silencePlayer && !self.restoreCategory)
        return;
    [self.silencePlayer stop];
    self.silencePlayer = nil;
    [self restoreAudioSession];
}

- (void)restoreAudioSession {
    AVAudioSession *session = AVAudioSession.sharedInstance;
    NSError *error = nil;
    [session setActive:NO withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation error:&error];
    if (self.restoreCategory.length) {
        [session setCategory:self.restoreCategory mode:self.restoreMode ?: AVAudioSessionModeDefault options:self.restoreOptions error:nil];
    }
    self.restoreCategory = nil;
    self.restoreMode = nil;
    self.restoreOptions = 0;
}

@end
