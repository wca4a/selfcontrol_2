//
//  SCDaemon.m
//  SelfControl
//
//  Created by Charlie Stigler on 5/28/20.
//

#import "SCDaemon.h"
#import "SCDaemonProtocol.h"
#import "SCDaemonXPC.h"
#import"SCDaemonBlockMethods.h"
#import "SCFileWatcher.h"
#import "SCScheduleManager.h"
#import <sys/stat.h>

static NSString* serviceName = @"org.selfcontrolapp.schedule.selfcontrold";
float const INACTIVITY_LIMIT_SECS = 60 * 2; // 2 minutes

@interface NSXPCConnection(PrivateAuditToken)

// This property exists, but it's private. Make it available:
@property (nonatomic, readonly) audit_token_t auditToken;

@end

@interface SCDaemon () <NSXPCListenerDelegate>

@property (nonatomic, strong, readwrite) NSXPCListener* listener;
@property (strong, readwrite) NSTimer* checkupTimer;
@property (strong, readwrite) NSTimer* inactivityTimer;
@property (nonatomic, strong, readwrite) NSDate* lastActivityDate;

@property (nonatomic, strong) SCFileWatcher* hostsFileWatcher;
@property (nonatomic, strong) NSTimer *scheduleTimer;

@end

@implementation SCDaemon

+ (instancetype)sharedDaemon {
    static SCDaemon* daemon = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        daemon = [SCDaemon new];
    });
    return daemon;
}

- (id) init {
    _listener = [[NSXPCListener alloc] initWithMachServiceName: serviceName];
    _listener.delegate = self;
    
    return self;
}

- (void)start {
    [self.listener resume];

    self.scheduleTimer = [NSTimer timerWithTimeInterval:1 repeats:YES block:^(NSTimer *timer) {
        [SCScheduleManager.sharedManager checkSchedule];
    }];
    [[NSRunLoop mainRunLoop] addTimer:self.scheduleTimer forMode:NSRunLoopCommonModes];
    [SCScheduleManager.sharedManager checkSchedule];

    // if there's any evidence of a block (i.e. an official one running,
    // OR just block remnants remaining in hosts), we should start
    // running checkup regularly so the block gets found/removed
    // at the proper time.
    // we do NOT run checkup if there's no block, because it can result
    // in the daemon actually unloading itself before the app has a chance
    // to start the block
    if ([SCBlockUtilities anyBlockIsRunning] || [SCBlockUtilities blockRulesFoundOnSystem]) {
        [self startCheckupTimer];
    }
    
    [self startInactivityTimer];
    [self resetInactivityTimer];
    
    self.hostsFileWatcher = [SCFileWatcher watcherWithFile: @"/etc/hosts" block:^(NSError * _Nonnull error) {
        if ([SCBlockUtilities anyBlockIsRunning]) {
            NSLog(@"INFO: hosts file changed, checking block integrity");
            [SCDaemonBlockMethods checkBlockIntegrity];
        }
    }];
}

- (void)startCheckupTimer {
    // this method must always be called on the main thread, so the timer will work properly
    if (![NSThread isMainThread]) {
        dispatch_sync(dispatch_get_main_queue(), ^{
            [self startCheckupTimer];
        });
        return;
    }

    // if the timer's already running, don't stress it!
    if (self.checkupTimer != nil) {
        return;
    }
    
    self.checkupTimer = [NSTimer scheduledTimerWithTimeInterval: 1 repeats: YES block:^(NSTimer * _Nonnull timer) {
       [SCDaemonBlockMethods checkupBlock];
    }];

    // run the first checkup immediately!
    [SCDaemonBlockMethods checkupBlock];
}
- (void)stopCheckupTimer {
    if (self.checkupTimer == nil) {
        return;
    }
    
    [self.checkupTimer invalidate];
    self.checkupTimer = nil;
}


- (void)startInactivityTimer {
    self.inactivityTimer = [NSTimer scheduledTimerWithTimeInterval: 15.0 repeats: YES block:^(NSTimer * _Nonnull timer) {
        // we haven't had any activity in a while, the daemon appears to be idling
        // so kill it to avoid the user having unnecessary processes running!
        if (![[NSFileManager defaultManager] fileExistsAtPath:@"/Library/Application Support/SelfControl Schedule/clients.plist"] && !SCScheduleManager.sharedManager.enabled && !SCScheduleManager.sharedManager.locked && [[NSDate date] timeIntervalSinceDate: self.lastActivityDate] > INACTIVITY_LIMIT_SECS) {
            // if we're inactive but also there's a block running, that's a bad thing
            // start the checkups going again - unclear why they would've stopped
            if ([SCBlockUtilities anyBlockIsRunning] || [SCBlockUtilities blockRulesFoundOnSystem]) {
                [self startCheckupTimer];
                [SCDaemonBlockMethods checkupBlock];
                return;
            }
            
            NSLog(@"Daemon inactive for more than %f seconds, exiting!", INACTIVITY_LIMIT_SECS);
            [SCHelperToolUtilities unloadDaemonJob];
        }
    }];
}
- (void)resetInactivityTimer {
    self.lastActivityDate = [NSDate date];
}

- (void)dealloc {
    if (self.checkupTimer) {
        [self.checkupTimer invalidate];
        self.checkupTimer = nil;
    }
    if (self.inactivityTimer) {
        [self.inactivityTimer invalidate];
        self.inactivityTimer = nil;
    }
    if (self.hostsFileWatcher) {
        [self.hostsFileWatcher stopWatching];
        self.hostsFileWatcher = nil;
    }
}

#pragma mark - NSXPCListenerDelegate

- (BOOL)listener:(NSXPCListener *)listener shouldAcceptNewConnection:(NSXPCConnection *)newConnection {
    // There is a potential security issue / race condition with matching based on PID, so we use the (technically private) auditToken instead
    audit_token_t auditToken = newConnection.auditToken;
    NSDictionary* guestAttributes = @{
        (id)kSecGuestAttributeAudit: [NSData dataWithBytes: &auditToken length: sizeof(audit_token_t)]
    };
    SecCodeRef guest;
    if (SecCodeCopyGuestWithAttributes(NULL, (__bridge CFDictionaryRef _Nullable)(guestAttributes), kSecCSDefaultFlags, &guest) != errSecSuccess) {
        return NO;
    }
    
    // The personal build uses ad-hoc signatures. The administrator installer pins
    // exact designated requirements in a root-owned policy, rather than trusting
    // arbitrary apps with the same bundle identifier.
    NSString *policyPath = @"/Library/Application Support/SelfControl Schedule/clients.plist";
    struct stat policyStat, directoryStat;
    BOOL trustedPolicy = lstat(policyPath.fileSystemRepresentation, &policyStat) == 0 &&
        S_ISREG(policyStat.st_mode) && policyStat.st_uid == 0 && !(policyStat.st_mode & 0022) &&
        lstat(policyPath.stringByDeletingLastPathComponent.fileSystemRepresentation, &directoryStat) == 0 &&
        S_ISDIR(directoryStat.st_mode) && directoryStat.st_uid == 0 && !(directoryStat.st_mode & 0022);
    NSDictionary *policy = trustedPolicy ? [NSDictionary dictionaryWithContentsOfFile:policyPath] : nil;
    OSStatus clientValidityStatus = errSecCSReqFailed;
    for (NSString *key in @[@"AppRequirement",@"CLIRequirement"]) {
        NSString *requirementString = policy[key];
        if (![requirementString isKindOfClass:NSString.class]) continue;
        SecRequirementRef requirement = NULL;
        OSStatus result = SecRequirementCreateWithString((__bridge CFStringRef)requirementString, kSecCSDefaultFlags, &requirement);
        if (result == errSecSuccess && requirement) {
            result = SecCodeCheckValidity(guest, kSecCSDefaultFlags, requirement);
            CFRelease(requirement);
            if (result == errSecSuccess) { clientValidityStatus = result; break; }
        }
    }
    CFRelease(guest);
    
    if (clientValidityStatus) {
        NSError* error = [NSError errorWithDomain: NSOSStatusErrorDomain code: clientValidityStatus userInfo: nil];
        NSLog(@"Rejecting XPC connection because of invalid client signing. Error was %@", error);
        [SCSentry captureError: error];
        return NO;
    }
    
    SCDaemonXPC* scdXPC = [[SCDaemonXPC alloc] init];
    newConnection.exportedInterface = [NSXPCInterface interfaceWithProtocol: @protocol(SCDaemonProtocol)];
    newConnection.exportedObject = scdXPC;

    [newConnection resume];
    
    NSLog(@"Accepted new connection!");
    [SCSentry addBreadcrumb: @"Daemon accepted new connection" category: @"daemon"];
    
    return YES;
}

@end
