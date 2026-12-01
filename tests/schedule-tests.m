#import "SCWeeklySchedule.h"
#import "SCScheduleManager.h"
#import "SCDaemonBlockMethods.h"
#import "SCDaemon.h"
#import "SCHelperToolUtilities.h"

static BOOL running;
static NSInteger starts;
static NSDate *installedEnd;
@implementation SCBlockUtilities
+ (BOOL)anyBlockIsRunning { return running; }
+ (BOOL)modernBlockIsRunning { return running; }
@end
// Test doubles replace only OS effects. The real scheduler and disk persistence run.
@implementation SCDaemonBlockMethods
+ (NSLock *)daemonMethodLock { static NSLock *lock; if (!lock) lock = NSLock.new; return lock; }
+ (void)startBlockWithControllingUID:(uid_t)uid blocklist:(NSArray *)sites isAllowlist:(BOOL)allow endDate:(NSDate *)end blockSettings:(NSDictionary *)settings authorization:(NSData *)auth reply:(void(^)(NSError *))reply {
    starts++; running = YES; installedEnd = end; reply(nil);
}
@end
@implementation SCDaemon
+ (instancetype)sharedDaemon { static SCDaemon *daemon; if (!daemon) daemon = self.new; return daemon; }
- (void)startCheckupTimer {}
@end
@implementation SCHelperToolUtilities
+ (void)sendConfigurationChangedNotification {}
@end

static NSInteger assertions;
static void check(BOOL value, NSString *message) {
    assertions++;
    if (!value) { fprintf(stderr,"FAIL: %s\n",message.UTF8String); exit(1); }
}
static NSDate *date(NSString *value) { return [NSISO8601DateFormatter.new dateFromString:value]; }
static NSMutableDictionary *configuration(void) {
    NSMutableDictionary *config = [SCWeeklySchedule.defaultConfiguration mutableCopy];
    config[@"Enabled"] = @YES; config[@"TimeZoneID"] = @"America/New_York"; config[@"Blocklist"] = @[@"example.com"];
    return config;
}
int main(void) { @autoreleasepool {
    NSDictionary *disabled = SCWeeklySchedule.defaultConfiguration;
    NSDate *friday = date(@"2026-11-13T15:00:00Z");
    check([SCWeeklySchedule activeWindow:disabled atDate:friday] == nil,@"Disabled schedules do not block");
    NSMutableDictionary *config = configuration();
    check([SCWeeklySchedule validatedConfiguration:config error:nil] != nil,@"A valid schedule is accepted");
    check([SCWeeklySchedule activeWindow:config atDate:date(@"2026-11-13T13:59:59Z")] == nil,@"Before start is editable");
    check([SCWeeklySchedule activeWindow:config atDate:date(@"2026-11-13T14:00:00Z")] != nil,@"Start is inclusive");
    check([SCWeeklySchedule activeWindow:config atDate:date(@"2026-11-13T21:59:59Z")] != nil,@"Last blocked second is locked");
    check([SCWeeklySchedule activeWindow:config atDate:date(@"2026-11-13T22:00:00Z")] == nil,@"End is exclusive");
    check([SCWeeklySchedule activeWindow:config atDate:date(@"2026-11-14T15:00:00Z")] == nil,@"Unselected weekdays stay open");
    check([[SCWeeklySchedule nextWindow:config atDate:date(@"2026-11-13T23:00:00Z")][@"Start"] isEqual:date(@"2026-11-16T14:00:00Z")],@"Next start skips the weekend");
    config[@"Weekdays"] = @[@6]; config[@"StartMinute"] = @1320; config[@"EndMinute"] = @360;
    check([SCWeeklySchedule activeWindow:config atDate:date(@"2026-11-14T05:00:00Z")] != nil,@"Friday overnight continues on Saturday");
    check([SCWeeklySchedule activeWindow:config atDate:date(@"2026-11-14T11:00:00Z")] == nil,@"Overnight block ends exactly on time");
    config[@"Weekdays"] = @[@1];
    check([SCWeeklySchedule activeWindow:config atDate:date(@"2026-11-16T05:00:00Z")] != nil,@"Sunday overnight crosses the week boundary");
    config[@"StartMinute"] = @90; config[@"EndMinute"] = @210;
    NSDictionary *spring = [SCWeeklySchedule activeWindow:config atDate:date(@"2027-03-14T07:00:00Z")];
    check([spring[@"End"] isEqual:date(@"2027-03-14T07:30:00Z")],@"Spring DST preserves local end time");
    check([spring[@"End"] timeIntervalSinceDate:spring[@"Start"]] == 3600,@"Spring DST uses one elapsed hour");
    config[@"StartMinute"] = @150;
    check([[SCWeeklySchedule activeWindow:config atDate:date(@"2027-03-14T07:05:00Z")][@"Start"] isEqual:date(@"2027-03-14T07:00:00Z")],@"Missing spring start advances to the next valid time");
    config[@"StartMinute"] = @30; config[@"EndMinute"] = @150;
    NSDictionary *fall = [SCWeeklySchedule activeWindow:config atDate:date(@"2026-11-01T06:00:00Z")];
    check([fall[@"End"] timeIntervalSinceDate:fall[@"Start"]] == 10800,@"Fall DST retains the repeated hour");
    config[@"EndMinute"] = @90;
    check([[SCWeeklySchedule activeWindow:config atDate:date(@"2026-11-01T06:15:00Z")][@"End"] isEqual:date(@"2026-11-01T06:30:00Z")],@"Ambiguous fall end uses the last occurrence");
    config = configuration();
    NSTimeZone *originalZone = NSTimeZone.defaultTimeZone;
    [NSTimeZone setDefaultTimeZone:[NSTimeZone timeZoneWithName:@"Asia/Tokyo"]];
    check([[SCWeeklySchedule activeWindow:config atDate:friday][@"End"] isEqual:date(@"2026-11-13T22:00:00Z")],@"System time-zone changes do not change the schedule");
    [NSTimeZone setDefaultTimeZone:originalZone];
    NSDate *pin = date(@"2026-11-13T23:00:00Z");
    check([[SCWeeklySchedule lockedUntil:config pinnedEnd:pin atDate:friday] isEqual:pin],@"Pinned commitment cannot be shortened");
    check([SCWeeklySchedule lockedUntil:disabled pinnedEnd:pin atDate:friday] != nil,@"A pin remains locked even if config is disabled");
    NSArray *invalidChanges = @[@{@"Weekdays":@[]},@{@"Weekdays":@[@0]},@{@"Weekdays":@[@1.5]},@{@"Enabled":@"yes"},@{@"StartMinute":@(-1)},@{@"StartMinute":@1020},@{@"TimeZoneID":@"missing"},@{@"Blocklist":@[]},@{@"Blocklist":@[@"example.com\nother.com"]},@{@"Blocklist":@[@"bad..com"]},@{@"Blocklist":@[@"-bad.com"]},@{@"Blocklist":@[@4]}];
    for (NSDictionary *change in invalidChanges) {
        NSMutableDictionary *invalid = [configuration() mutableCopy]; [invalid addEntriesFromDictionary:change];
        check([SCWeeklySchedule validatedConfiguration:invalid error:nil] == nil,[NSString stringWithFormat:@"Reject malformed input %@",change]);
    }
    NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSString *path = [directory stringByAppendingPathComponent:@"schedule.plist"];
    __block NSDate *now = date(@"2026-11-13T13:00:00Z");
    NSDate *(^clock)(void) = ^{ return now; };
    SCScheduleManager *manager = [[SCScheduleManager alloc] initWithPath:path clock:clock];
    check([manager saveConfiguration:configuration()] == nil,@"Save outside blocked hours");
    check(starts == 0 && !manager.locked,@"An armed schedule does not start early");
    now = friday; [manager checkSchedule];
    check(starts == 1 && manager.locked && running,@"Automatic start locks and installs a block");
    check([installedEnd isEqual:date(@"2026-11-13T22:00:00Z")],@"Automatic block uses exact scheduled end");
    NSMutableDictionary *weakened = configuration(); weakened[@"Enabled"] = @NO;
    check([manager saveConfiguration:weakened] != nil,@"Cannot disable an active schedule");
    weakened = configuration(); weakened[@"EndMinute"] = @660;
    check([manager saveConfiguration:weakened] != nil,@"Cannot change times during a block");
    weakened = configuration(); weakened[@"Blocklist"] = @[@"different.com"];
    check([manager saveConfiguration:weakened] != nil,@"Cannot replace sites during a block");
    weakened = configuration(); weakened[@"Weekdays"] = @[@1];
    check([manager saveConfiguration:weakened] != nil,@"Cannot remove today's weekday during a block");
    check([manager.status[@"Configuration"] isEqual:configuration()],@"Rejected edits preserve authoritative settings");
    running = NO;
    SCScheduleManager *restarted = [[SCScheduleManager alloc] initWithPath:path clock:clock];
    [restarted checkSchedule];
    check(restarted.locked && running && starts == 2,@"Restart inside a window restores enforcement and lock");
    now = date(@"2026-11-13T22:00:00Z"); running = NO;
    check(!restarted.locked,@"Editing unlocks at the saved end time");
    weakened = configuration(); weakened[@"Enabled"] = @NO;
    check([restarted saveConfiguration:weakened] == nil,@"Disabling works after the block ends");
    [restarted checkSchedule]; check(starts == 2,@"Disabled schedules stop future starts");
    now = friday;
    SCScheduleManager *immediate = [[SCScheduleManager alloc] initWithPath:[directory stringByAppendingPathComponent:@"immediate.plist"] clock:clock];
    check([immediate saveConfiguration:configuration()] == nil && immediate.locked && starts == 3,@"Enabling inside a window immediately starts and locks");
    running = NO;
    [NSFileManager.defaultManager removeItemAtPath:directory error:nil];
    printf("Passed %ld schedule checks. No firewall or system settings were changed.\n", (long)assertions);
} return 0; }
