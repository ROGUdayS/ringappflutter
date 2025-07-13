//
//  SRPpgMeasureState.h
//  CareRingApp
//
//  Created  on 2025/3/17.
//
    

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface SRPpgMeasureState : NSObject

@property(assign, nonatomic) BOOL isWearing; // Wearing
@property(assign, nonatomic) BOOL isDimming; // yes = dimming in progress

@end

NS_ASSUME_NONNULL_END
