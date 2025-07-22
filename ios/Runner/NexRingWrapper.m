#import "NexRingWrapper.h"
#import "Runner-Swift.h"

@implementation NexRingWrapper

+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar>*)registrar {
    [NexRingService registerWithRegistrar:registrar];
}

@end 