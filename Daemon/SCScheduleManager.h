#import <Foundation/Foundation.h>

@interface SCScheduleManager : NSObject
+ (instancetype)sharedManager;
// Injectable storage and time keep scheduler tests away from system settings.
- (instancetype)initWithPath:(NSString *)path clock:(NSDate *(^)(void))clock;
@property (readonly) BOOL enabled;
@property (readonly) BOOL locked;
- (NSDictionary *)status;
- (NSError *)saveConfiguration:(NSDictionary *)configuration;
- (void)checkSchedule;
@end
