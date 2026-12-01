#import "SCWeeklySchedule.h"
#include <math.h>

@implementation SCWeeklySchedule

+ (NSError *)error:(NSString *)message {
    return [NSError errorWithDomain:@"SelfControlSchedule" code:1 userInfo:@{NSLocalizedDescriptionKey:message}];
}

+ (NSDictionary *)defaultConfiguration {
    return @{@"Enabled":@NO, @"Weekdays":@[@2,@3,@4,@5,@6],
             @"StartMinute":@540, @"EndMinute":@1020,
             @"TimeZoneID":NSTimeZone.localTimeZone.name, @"Blocklist":@[]};
}

+ (BOOL)isInteger:(id)value minimum:(NSInteger)minimum maximum:(NSInteger)maximum {
    return [value isKindOfClass:NSNumber.class] && isfinite([value doubleValue]) &&
        [value doubleValue] == [value integerValue] && [value integerValue] >= minimum && [value integerValue] <= maximum;
}

+ (NSDictionary *)validatedConfiguration:(id)input error:(NSError **)error {
    NSString *message = nil;
    if (![input isKindOfClass:NSDictionary.class]) {
        message = @"The schedule must be a settings dictionary.";
    } else if (![self isInteger:input[@"Enabled"] minimum:0 maximum:1] ||
               ![self isInteger:input[@"StartMinute"] minimum:0 maximum:1439] ||
               ![self isInteger:input[@"EndMinute"] minimum:0 maximum:1439]) {
        message = @"Choose valid start and end times.";
    } else if ([input[@"StartMinute"] isEqual:input[@"EndMinute"]]) {
        message = @"Start and end times must differ. An earlier end time means the following day.";
    } else if (![input[@"TimeZoneID"] isKindOfClass:NSString.class] || ![NSTimeZone timeZoneWithName:input[@"TimeZoneID"]]) {
        message = @"Choose a valid time zone.";
    } else if (![input[@"Weekdays"] isKindOfClass:NSArray.class] || [input[@"Weekdays"] count] == 0 || [input[@"Weekdays"] count] > 7) {
        message = @"Choose at least one weekday.";
    } else if (![input[@"Blocklist"] isKindOfClass:NSArray.class] || [input[@"Blocklist"] count] > 1000) {
        message = @"Enter up to 1,000 websites.";
    }
    if (!message) {
        for (id day in input[@"Weekdays"]) {
            if (![self isInteger:day minimum:1 maximum:7]) { message = @"Choose valid weekdays."; break; }
        }
    }
    NSMutableOrderedSet *sites = [NSMutableOrderedSet orderedSet];
    if (!message) {
        NSCharacterSet *invalid = [[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyz0123456789.-"] invertedSet];
        for (id site in input[@"Blocklist"]) {
            if (![site isKindOfClass:NSString.class] || [site length] > 253 || [site length] == 0 ||
                [site rangeOfCharacterFromSet:invalid].location != NSNotFound ||
                [site hasPrefix:@"."] || [site hasSuffix:@"."] || [site containsString:@".."] ||
                ![site containsString:@"."]) {
                message = @"Enter website domains such as youtube.com, one per line. Leave out paths and ports.";
                break;
            }
            for (NSString *label in [site componentsSeparatedByString:@"."]) {
                if (label.length > 63 || [label hasPrefix:@"-"] || [label hasSuffix:@"-"]) {
                    message = @"A website domain contains an invalid name.";
                    break;
                }
            }
            [sites addObject:site];
        }
        if (!message && [input[@"Enabled"] boolValue] && sites.count == 0) message = @"Add at least one website before enabling the schedule.";
    }
    if (message) { if (error) *error = [self error:message]; return nil; }
    return @{@"Enabled":@([input[@"Enabled"] boolValue]),
             @"Weekdays":[[NSOrderedSet orderedSetWithArray:input[@"Weekdays"]] array],
             @"StartMinute":input[@"StartMinute"], @"EndMinute":input[@"EndMinute"],
             @"TimeZoneID":input[@"TimeZoneID"], @"Blocklist":sites.array};
}

+ (NSCalendar *)calendar:(NSDictionary *)configuration {
    NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    calendar.timeZone = [NSTimeZone timeZoneWithName:configuration[@"TimeZoneID"]];
    return calendar;
}

+ (NSDictionary *)windowOnDay:(NSDate *)day configuration:(NSDictionary *)configuration calendar:(NSCalendar *)calendar {
    if (![configuration[@"Weekdays"] containsObject:@([calendar component:NSCalendarUnitWeekday fromDate:day])]) return nil;
    NSInteger start = [configuration[@"StartMinute"] integerValue], end = [configuration[@"EndMinute"] integerValue];
    // Calendar arithmetic preserves wall-clock times across daylight-saving transitions.
    NSDate *endDay = end < start ? [calendar dateByAddingUnit:NSCalendarUnitDay value:1 toDate:day options:0] : day;
    NSDate *startDate = [calendar dateBySettingHour:start / 60 minute:start % 60 second:0 ofDate:day options:NSCalendarMatchNextTime | NSCalendarMatchFirst];
    NSDate *endDate = [calendar dateBySettingHour:end / 60 minute:end % 60 second:0 ofDate:endDay options:NSCalendarMatchNextTime | NSCalendarMatchLast];
    if (!startDate || !endDate || [endDate compare:startDate] != NSOrderedDescending) return nil;
    return @{@"Start":startDate, @"End":endDate};
}

+ (NSDictionary *)activeWindow:(NSDictionary *)configuration atDate:(NSDate *)date {
    if (![configuration[@"Enabled"] boolValue]) return nil;
    NSCalendar *calendar = [self calendar:configuration];
    NSDate *today = [calendar startOfDayForDate:date];
    for (NSInteger offset = -1; offset <= 0; offset++) {
        NSDate *day = [calendar dateByAddingUnit:NSCalendarUnitDay value:offset toDate:today options:0];
        NSDictionary *window = [self windowOnDay:day configuration:configuration calendar:calendar];
        if (window && [date compare:window[@"Start"]] != NSOrderedAscending && [date compare:window[@"End"]] == NSOrderedAscending) return window;
    }
    return nil;
}

+ (NSDictionary *)nextWindow:(NSDictionary *)configuration atDate:(NSDate *)date {
    if (![configuration[@"Enabled"] boolValue]) return nil;
    NSCalendar *calendar = [self calendar:configuration];
    NSDate *today = [calendar startOfDayForDate:date];
    for (NSInteger offset = 0; offset <= 7; offset++) {
        NSDate *day = [calendar dateByAddingUnit:NSCalendarUnitDay value:offset toDate:today options:0];
        NSDictionary *window = [self windowOnDay:day configuration:configuration calendar:calendar];
        if (window && [date compare:window[@"Start"]] != NSOrderedDescending) return window;
    }
    return nil;
}

+ (NSDate *)lockedUntil:(NSDictionary *)configuration pinnedEnd:(NSDate *)pinnedEnd atDate:(NSDate *)date {
    NSDate *end = [self activeWindow:configuration atDate:date][@"End"];
    if (pinnedEnd && [pinnedEnd compare:date] == NSOrderedDescending && (!end || [pinnedEnd compare:end] == NSOrderedDescending)) return pinnedEnd;
    return end;
}
@end
