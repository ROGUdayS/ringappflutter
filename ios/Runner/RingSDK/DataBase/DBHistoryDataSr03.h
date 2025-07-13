//
//  DBHistoryDataSr03.h
//  CareRingApp
//
//  Created by Linktop on 2022/8/15.
//

#import <Foundation/Foundation.h>


NS_ASSUME_NONNULL_BEGIN
@class FMDatabase;
@class DBSleepData;

@interface DBHistoryDataSr03 : NSObject


/// Query resting heart rate
/// - Parameters:
///   - macAdres: device mac address
///   - date: The date you want to query
///   - cmpBlk: return result. restHr -- 24-hour resting heart rate for the day of the incoming date
+(void)queryueryRestHrBymacAdres:(NSString *)macAdres Date:(NSDate *)date CMP:(void(^)(NSNumber *restHr ))cmpBlk;

/// Query resting heart rate with sleep object
/// - Parameters:
///   - sleepObj: sleep object
///   - cmpBlk: return result. restHr -- lowest heart rate during sleep
+(void)queryueryRestHrBySleepObj:(DBSleepData *)sleepObj CMP:(void(^)(NSNumber *restHr ))cmpBlk;

/// Query the measurement data of the sport mode.
/// - Parameters:
///   - macAddress: device mac address
///   - beginDate: start of time
///   - endDate: end of time
///   - isDesc: YES= output in reverse chronological order
///   - cmpBlk: return result.
+(void)queryForSportBy:(NSString * _Nonnull)macAddress Begin:(NSDate *)beginDate End:(NSDate *)endDate OrderBeTimeDesc:(BOOL)isDesc Cpmplete:(void(^)(NSMutableArray<NSDictionary *> *results))cmpBlk;


/// Query the device power history list
/// - Parameters:
///   - macAdres: mac address
///   - beginDate: start of time
///   - endDate: end of time
///   - isDesc: Output results in reverse chronological order
///   - cmpBlk: return result. structure of results: @{@"time":(NSInteger), @"macAdres":NSString, @"battery":int  }
+(void)queryBatteryList:(NSString * _Nonnull)macAdres Begin:(NSDate *)beginDate End:(NSDate *)endDate OrderBeTimeDesc:(BOOL)isDesc Cpmplete:(void(^)(NSMutableArray<NSDictionary *> *results))cmpBlk;

@end

NS_ASSUME_NONNULL_END
