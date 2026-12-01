//
//  SCSentry.m
//  SelfControl
//
//  Created by Charlie Stigler on 1/15/21.
//

#import "SCSentry.h"

// Keep the upstream logging facade for callers, without a remote telemetry SDK.
@implementation SCSentry
+ (void)startSentry:(NSString *)componentId {}
+ (void)addBreadcrumb:(NSString *)message category:(NSString *)category {}
+ (void)captureError:(NSError *)error { NSLog(@"SelfControl Schedule: %@", error); }
+ (void)captureMessage:(NSString *)message { NSLog(@"SelfControl Schedule: %@", message); }
+ (void)captureMessage:(NSString *)message withScopeBlock:(void (^)(SentryScope *))block {
    [self captureMessage:message];
}
+ (BOOL)showErrorReportingPromptIfNeeded { return NO; }
@end
