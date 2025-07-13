//
//  SrEcgData.h
//  sr01sdkProject
//
//  Created by Linktop on 2024/1/15.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, SRECG_TYPE) {
    SRECG_TYPE_ONLY_ECG, // 只有ecg数据.Only ecg data.
    SRECG_TYPE_ECG_PPG,  // ecg 和 ppg混合. ecg and ppg mixed.
};

@interface SrEcgData : NSObject
@property(assign, nonatomic)SRECG_TYPE type;
@property(strong, nonatomic)NSMutableArray<NSNumber *> *ecgArray;// 设备上报波形数据.Device reports waveform data
@property(assign, nonatomic)BOOL isAlgorithData;// YES = Use device algorithm. NO = Raw waveform data.

@end

NS_ASSUME_NONNULL_END
