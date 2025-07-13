//
//  EcgParamObj.h
//  sr01sdkProject
//
//  Created by Linktop on 2024/3/5.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface EcgParamObj : NSObject

@property(assign, nonatomic)BOOL isRowWave; // 是否原始波形 YES=不过戒指算法的波形

+(EcgParamObj *)defaultParam;

-(CGFloat)transWaveToVol:(CGFloat)wave;

@end

NS_ASSUME_NONNULL_END
