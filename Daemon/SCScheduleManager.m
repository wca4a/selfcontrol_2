#import "SCScheduleManager.h"
#import "SCWeeklySchedule.h"
#import "SCDaemonBlockMethods.h"
#import "SCDaemon.h"
#import "SCHelperToolUtilities.h"

static NSString *const SchedulePath = @"/Library/Application Support/SelfControl Schedule/schedule.plist";

@interface SCScheduleManager ()
@property NSDictionary *configuration;
@property NSDate *pinnedEnd;
@property NSString *lastError;
@property BOOL applyingBlock;
@property NSString *storePath;
@property (copy) NSDate *(^clock)(void);
@end

@implementation SCScheduleManager
+ (instancetype)sharedManager {
    static SCScheduleManager *manager;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ manager = [self new]; });
    return manager;
}
- (instancetype)init {
    return [self initWithPath:SchedulePath clock:^{ return NSDate.date; }];
}
- (instancetype)initWithPath:(NSString *)path clock:(NSDate *(^)(void))clock {
    if ((self = [super init])) {
        _storePath = path;
        _clock = [clock copy];
        NSDictionary *saved = [NSDictionary dictionaryWithContentsOfFile:path];
        NSError *error;
        _configuration = [SCWeeklySchedule validatedConfiguration:saved[@"Configuration"] error:&error] ?: SCWeeklySchedule.defaultConfiguration;
        if ([saved[@"PinnedEnd"] isKindOfClass:NSDate.class]) _pinnedEnd = saved[@"PinnedEnd"];
        if (saved && error) _lastError = error.localizedDescription;
    }
    return self;
}
- (BOOL)enabled { return [self.configuration[@"Enabled"] boolValue]; }
- (BOOL)locked { return [SCWeeklySchedule lockedUntil:self.configuration pinnedEnd:self.pinnedEnd atDate:self.clock()] != nil; }
- (NSDictionary *)status {
    NSMutableDictionary *status = [@{@"Configuration":self.configuration, @"Locked":@(self.locked), @"Enforcing":@([SCBlockUtilities modernBlockIsRunning]), @"Error":self.lastError ?: @""} mutableCopy];
    NSDate *end = [SCWeeklySchedule lockedUntil:self.configuration pinnedEnd:self.pinnedEnd atDate:self.clock()];
    if (end) status[@"LockedUntil"] = end;
    NSDictionary *next = [SCWeeklySchedule nextWindow:self.configuration atDate:self.clock()];
    if (next) status[@"NextStart"] = next[@"Start"];
    return status;
}
- (NSError *)persist {
    NSError *error;
    NSFileManager *files = NSFileManager.defaultManager;
    if (![files createDirectoryAtPath:self.storePath.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0755, NSFileOwnerAccountID:@(geteuid())} error:&error]) return error;
    NSMutableDictionary *saved = [@{@"Configuration":self.configuration} mutableCopy];
    if (self.pinnedEnd) saved[@"PinnedEnd"] = self.pinnedEnd;
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:saved format:NSPropertyListBinaryFormat_v1_0 options:0 error:&error];
    if (!data || ![data writeToFile:self.storePath options:NSDataWritingAtomic error:&error]) return error;
    if (![files setAttributes:@{NSFilePosixPermissions:@0644, NSFileOwnerAccountID:@(geteuid())} ofItemAtPath:self.storePath error:&error]) return error;
    return nil;
}
- (NSError *)saveConfiguration:(NSDictionary *)configuration {
    NSAssert(NSThread.isMainThread, @"Schedule operations run on the main queue.");
    NSError *error;
    NSDictionary *validated = [SCWeeklySchedule validatedConfiguration:configuration error:&error];
    if (!validated) return error;
    if (![SCDaemonBlockMethods.daemonMethodLock tryLock]) return [SCWeeklySchedule error:@"The blocker is busy. Try again in a moment."];
    if (self.locked || [SCBlockUtilities anyBlockIsRunning]) {
        [SCDaemonBlockMethods.daemonMethodLock unlock];
        return [SCWeeklySchedule error:@"Settings are locked until the current block ends."];
    }
    NSDictionary *previous = self.configuration;
    NSDate *previousEnd = self.pinnedEnd;
    self.configuration = validated;
    self.pinnedEnd = nil;
    error = [self persist];
    if (error) { self.configuration = previous; self.pinnedEnd = previousEnd; }
    else self.lastError = nil;
    [SCDaemonBlockMethods.daemonMethodLock unlock];
    if (!error) { [self checkSchedule]; [SCHelperToolUtilities sendConfigurationChangedNotification]; }
    return error;
}
- (void)checkSchedule {
    NSAssert(NSThread.isMainThread, @"Schedule operations run on the main queue.");
    if (self.applyingBlock) return;
    NSDate *now = self.clock();
    NSDictionary *window = [SCWeeklySchedule activeWindow:self.configuration atDate:now];
    NSDate *end = [SCWeeklySchedule lockedUntil:self.configuration pinnedEnd:self.pinnedEnd atDate:now];
    if (!end) return; // The existing block checkup removes expired rules.

    // Pin the end on disk before installing rules so a restart retains the commitment.
    if (!self.pinnedEnd || [end compare:self.pinnedEnd] == NSOrderedDescending) {
        NSDate *previousEnd = self.pinnedEnd;
        self.pinnedEnd = end;
        NSError *error = [self persist];
        if (error) { self.pinnedEnd = previousEnd; self.lastError = error.localizedDescription; return; }
    }
    if ([SCBlockUtilities modernBlockIsRunning]) {
        [[SCDaemon sharedDaemon] startCheckupTimer];
        return;
    }
    if (!window && !self.pinnedEnd) return;
    self.applyingBlock = YES;
    NSDictionary *blockSettings = @{@"ScheduledBlock":@YES, @"EvaluateCommonSubdomains":@YES, @"IncludeLinkedDomains":@NO,
        @"ClearCaches":@NO, @"AllowLocalNetworks":@YES, @"BlockSoundShouldPlay":@NO,
        @"BlockSound":@5, @"EnableErrorReporting":@NO};
    [SCDaemonBlockMethods startBlockWithControllingUID:0 blocklist:self.configuration[@"Blocklist"] isAllowlist:NO endDate:end blockSettings:blockSettings authorization:nil reply:^(NSError *error) {
        self.lastError = error.localizedDescription;
        self.applyingBlock = NO;
    }];
}
@end
