#import <Foundation/Foundation.h>
#include <unistd.h>
@interface SCBlockUtilities : NSObject
+ (BOOL)anyBlockIsRunning;
+ (BOOL)modernBlockIsRunning;
@end
