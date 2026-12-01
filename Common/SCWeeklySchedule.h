#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Calendar calculations are independent of the firewall and never change the system.
@interface SCWeeklySchedule : NSObject
+ (NSDictionary *)defaultConfiguration;
+ (nullable NSDictionary *)validatedConfiguration:(id)input error:(NSError **)error;
+ (nullable NSDictionary<NSString *, NSDate *> *)activeWindow:(NSDictionary *)configuration atDate:(NSDate *)date;
+ (nullable NSDictionary<NSString *, NSDate *> *)nextWindow:(NSDictionary *)configuration atDate:(NSDate *)date;
+ (nullable NSDate *)lockedUntil:(NSDictionary *)configuration pinnedEnd:(nullable NSDate *)pinnedEnd atDate:(NSDate *)date;
+ (NSError *)error:(NSString *)message;
@end

NS_ASSUME_NONNULL_END
