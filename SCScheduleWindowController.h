#import <Cocoa/Cocoa.h>
@class SCXPCClient;

@interface SCScheduleWindowController : NSWindowController
- (instancetype)initWithClient:(SCXPCClient *)client;
- (void)reloadSchedule;
@end
