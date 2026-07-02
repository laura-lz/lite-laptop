#import <Foundation/Foundation.h>

@interface BTLocalDevice : NSObject
+ (instancetype)sharedInstance;
- (void)setHIDEnabled:(BOOL)enabled;
- (BOOL)isHIDEnabled;
@end
