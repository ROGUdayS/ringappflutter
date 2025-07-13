//
//  DBOxygen.h
//  CareRingApp
//
//  Created by Linktop on 2022/6/7.
//

#import <Foundation/Foundation.h>
#import "DBValueSuper.h"
NS_ASSUME_NONNULL_BEGIN

@interface DBOxygen : DBValueSuper

/// Get the oxygen data reported by the device
/// - Parameters:
///   - macAddress: device mac address
///   - beginDate: start of time range
///   - endDate: end of time range
///   - isDesc: YES = reverse chronological order , NO=chronologically ascending
///   - cmpBlk: return result
+(void)query:(NSString * _Nonnull)macAddress Begin:(NSTimeInterval)beginTime   End:(NSTimeInterval)endTime Desc:(BOOL)isDesc  Cpmplete:(void(^)(NSMutableArray<DBOxygen *> * results) )cmpBlk;

@end

NS_ASSUME_NONNULL_END
