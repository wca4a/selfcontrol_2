//
//  SCDaemonXPC.m
//  selfcontrold
//
//  Created by Charlie Stigler on 5/30/20.
//

#import "SCDaemonXPC.h"
#import "SCDaemonBlockMethods.h"
#import "SCXPCAuthorization.h"
#import "SCScheduleManager.h"
#import "SCWeeklySchedule.h"

@implementation SCDaemonXPC

- (void)getScheduleWithReply:(void(^)(NSDictionary *status))reply {
    dispatch_async(dispatch_get_main_queue(), ^{ reply(SCScheduleManager.sharedManager.status); });
}

- (void)setSchedule:(NSDictionary *)configuration authorization:(NSData *)authData reply:(void(^)(NSError *error))reply {
    NSError *error = [SCXPCAuthorization checkAuthorization:authData command:_cmd];
    if (error) { reply(error); return; }
    dispatch_async(dispatch_get_main_queue(), ^{ reply([SCScheduleManager.sharedManager saveConfiguration:configuration]); });
}

- (void)startBlockWithControllingUID:(uid_t)controllingUID blocklist:(NSArray<NSString*>*)blocklist isAllowlist:(BOOL)isAllowlist endDate:(NSDate*)endDate blockSettings:(NSDictionary*)blockSettings authorization:(NSData *)authData reply:(void(^)(NSError* error))reply {
    NSLog(@"XPC method called: startBlockWithControllingUID");
    
    NSError* error = [SCXPCAuthorization checkAuthorization: authData command: _cmd];
    if (error != nil) {
        if (![SCMiscUtilities errorIsAuthCanceled: error]) {
            NSLog(@"ERROR: XPC authorization failed due to error %@", error);
            [SCSentry captureError: error];
        }
        reply(error);
        return;
    } else {
        NSLog(@"AUTHORIZATION ACCEPTED for startBlock with authData %@ and command %s", authData, sel_getName(_cmd));
    }

    dispatch_async(dispatch_get_main_queue(), ^{
        if (SCScheduleManager.sharedManager.enabled) {
            reply([SCWeeklySchedule error:@"Turn off the recurring schedule outside blocked hours before starting a one-time block."]);
            return;
        }
        [SCDaemonBlockMethods startBlockWithControllingUID:controllingUID blocklist:blocklist isAllowlist:isAllowlist endDate:endDate blockSettings:blockSettings authorization:authData reply:reply];
    });
}

- (void)updateBlocklist:(NSArray<NSString*>*)newBlocklist authorization:(NSData *)authData reply:(void(^)(NSError* error))reply {
    NSLog(@"XPC method called: updateBlocklist");
    
    NSError* error = [SCXPCAuthorization checkAuthorization: authData command: _cmd];
    if (error != nil) {
        if (![SCMiscUtilities errorIsAuthCanceled: error]) {
            NSLog(@"ERROR: XPC authorization failed due to error %@", error);
            [SCSentry captureError: error];
        }
        reply(error);
        return;
    } else {
        NSLog(@"AUTHORIZATION ACCEPTED for updateBlocklist with authData %@ and command %s", authData, sel_getName(_cmd));
    }
    
    dispatch_async(dispatch_get_main_queue(), ^{
        if (SCScheduleManager.sharedManager.locked) { reply([SCWeeklySchedule error:@"The sites are locked until the scheduled block ends."]); return; }
        [SCDaemonBlockMethods updateBlocklist:newBlocklist authorization:authData reply:reply];
    });
}

- (void)updateBlockEndDate:(NSDate*)newEndDate authorization:(NSData *)authData reply:(void(^)(NSError* error))reply {
    NSLog(@"XPC method called: updateBlockEndDate");
    
    NSError* error = [SCXPCAuthorization checkAuthorization: authData command: _cmd];
    if (error != nil) {
        if (![SCMiscUtilities errorIsAuthCanceled: error]) {
            NSLog(@"ERROR: XPC authorization failed due to error %@", error);
            [SCSentry captureError: error];
        }
        reply(error);
        return;
    } else {
        NSLog(@"AUTHORIZATION ACCEPTED for updateBlockENdDate with authData %@ and command %s", authData, sel_getName(_cmd));
    }
    
    dispatch_async(dispatch_get_main_queue(), ^{
        if (SCScheduleManager.sharedManager.locked) { reply([SCWeeklySchedule error:@"The block times are locked until the scheduled block ends."]); return; }
        [SCDaemonBlockMethods updateBlockEndDate:newEndDate authorization:authData reply:reply];
    });
}

// Part of the HelperToolProtocol.  Returns the version number of the tool.  Note that never
// requires authorization.
- (void)getVersionWithReply:(void(^)(NSString * version))reply {
    NSLog(@"XPC method called: getVersionWithReply");
    // We specifically don't check for authorization here.  Everyone is always allowed to get
    // the version of the helper tool.
    reply(SELFCONTROL_VERSION_STRING);
}

@end
