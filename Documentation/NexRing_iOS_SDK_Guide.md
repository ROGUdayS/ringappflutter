# NexRing iOS SDK User Guide V2.0.3

> **Note**: This documentation covers NexRing iOS SDK V2.0.3, released 2025-5-28. This version includes significant enhancements including blood glucose measurement APIs, improved ECG functionality, and updated sleep algorithms.

## Document Version History

| Version | Date | Description |
|---------|------|-------------|
| V1.0.0 | 2022/10/26 | Create |
| V1.0.1 | 2023/3/24 | refactor |
| V1.0.2 | 2023/3/31 | 1 Remove useless links<br>2 Change some callback methods of the SRBleDataProtocal protocol<br>3 Remove DBOxygen |
| V1.0.3 | 2023/4/28 | 1 Update sleep calculation method to V3 |
| V1.0.4 | 2023/6/01 | 1 Deprecate LTSRingSDK.regist, use registWithCompany instead.<br>2 Add OEM auth callback method "-(void)srBleOEMAuthResult:(BOOL)authSucceddful;" in SRBleDataProtocal callback methods<br>3 Dbsleepdata add property "isNap" |
| V1.0.5 | 2023/6/26 | 1 Add api: functionSetDeviceMeasureDuration:, functionGetDeviceMeasureDuration<br>2 Add call back method: "-(void)srBleMeasureDuration:(NSInteger)seconds"<br>3 Add property hrMeasureDurations in class SRBLeService |
| V1.0.6 | 2023/7/12 | 1 Correction of pedometer data |
| V1.0.7 | 2023/8/18 | 1 Deprecate api "- (void)srBleCmdExcute:(EXCUTED_CMD)cmd Succ:(BOOL)isSucc", use "-(void)srBleCmdExcute:(EXCUTED_CMD)cmd Succ:(BOOL)isSucc Reason:(CMD_EXECTE_ERROR_REASON)reason" instead<br>2 Deprecate "-(void)srBleHistorySr03DataWithCurrentCount:(NSInteger)currentCount IsComplete:(BOOL)isComplete;" and "- (void)srBleHistoryDataCount:(NSInteger)count", use "-(void)srBleHistoryDataProgress:(float)percent IsComplete:(BOOL)isComplete" instead.<br>3 Add sport mode api "-(void)functionStartSportMode:(uint16_t)durationMinutes ValueInterval:(uint16_t)valueInterval;" and "-(void)functionShutdownSportMode"<br>4 Add api "queryForSportBy:" in class DBHistoryDataSr03.<br>5 Add property "isSupportSportMode" in class DeviceOtherInfo.<br>6 Add property "isSupportSportMode" and "isWaveDataOn" in class SRBLeService.<br>7 Add api "srBleRealtimeHrv:"<br>8 Header file added sqlite3.h<br>9 Add property isSportMode in class DBHeartRate.<br>10 Add api "functionSetRealmeasureWaveSwitch:"<br>11 Add callback api "srBleIrData:" and "srBleRedData:". |
| V1.0.8 | 2023/9/27 | 1 Update sleep algorithm.<br>2 Fixed the problem of insufficient numerical accuracy in obtaining temperature. |
| V1.0.9 | 2023/11/6 | 1 Add source code for Bluetooth broadcast report parsing.<br>2 More detailed sleep stage algorithm. |
| V1.1.0 | 2023/11/21 | 1 The progress will no longer be called back when an error occurs in synchronizing data.<br>2 Please pay attention to the "-(void)srBleCmdExcute:(EXCUTED_CMD)cmd Succ:(BOOL)isSucc Reason:(CMD_EXECTE_ERROR_REASON)reason" method in the MainActivityVc.m file in the Demo project.<br>3 Sleep algorithm update. |
| V1.1.1 | 2023/12/13 | 1 Deprecate method "functionGetStepsOnce:".<br>2 Deprecate method "srBleDeviceRealtimeSteps:"<br>3 Deprecate from method "functionStartSportMode: ValueInterval:", use "functionStartSportMode: ValueInterval: WorkType: "instead.<br>4 Add SDKConstant.h.<br>5 Demo adds power saving mode interface calling example, "functionShutDownDevice".<br>6 Added method to calculate calories during workout in demo project. In calss DBExercise ,"-calcBurnCaloByBodyHeight:BodyWeight: InsreaseStep:".<br>7 Add attribute chargeType in class DeviceOtherInfo.<br>8 Take care of 1.3 important.<br>9 Sleep algorithm update. |
| V1.1.3 | 2024/02/05 | 1 Added callback method "srBleOxygenMeasureInterval:" for reporting blood oxygen measurement interval and switch status.<br>2 Add blood oxygen query class " DBOxygen".<br>3 Add respiration rate query class " DBRespiratory".<br>4 Add blood oxygen measurement interval setting interface :"-(BOOL)functionSettingOxygenMeasure:StartMin: StartSec:Endhor:EndMin:EndSec:Interval: IsOn:" |
| V1.1.4 | 2024/03/19 | 1 Add method to class dbdevices: "chooseOTAugument:", used to obtain parameters for downloading ring firmware. |
| V1.1.5 | 2024/03/27 | 1 Modify SDK defense measures, remove nsassert processing, and add callback method "srBleFunctionErrorCallBack" |
| V1.1.6 | 2024/03/29 | 1 Add ECG measurement function classes EcgParamObj, SrEcgAlgorithmResults, SrEcgData.<br>2 Add ECG measurement instruction "functionECGMeasure: Param:DispSrc:".<br>3 Add ecg measurement callback methods "srBleEcgWave:", "srBleEcgAlgorithmResult:" |
| V1.1.7 | 2024/5/16 | 1 DEV_COLOR Add new color enumeration.<br>2 Add projectId attribute to Dbdevice class<br>3 Class DBHistoryDataSr03 added method: queryuryRestHrBySleepObj. Used to query the lowest heart rate during sleep.<br>4 Class DBHistoryDataSr03 added method: queryBatteryList. Used to query historical power changes.<br>5 Enum MAIN_CHIP_TYPE Add MAIN_CHIP_14592. |
| V1.1.8 | 2024/6/25 | 1 API "functionSettingOxygenMeasure" changes the interval range to 15 minutes - 120 minutes.<br>2 Added ecg related callback interface .-(void)srBleEcgEcgLeadOn:(BOOL)leadOn.<br>3 Modification of demo drawing components "LTHmEcgGridView" and "LTRingEcgDrawLineView".<br>4 In the EcgMeasureVc class, the ecg measurement process has been significantly changed.<br>5 Updated sleep algorithm.<br>6 The DBExercise class of the demo project modifies the method "-(float)calcBurnCaloByBodyHeight:(float)height BodyWeight:(float)bodyWeight InsreaseStep:(NSInteger)sumStepIncrease" to adapt to the newly added yoga exercise type.<br>7 Compatible with parsing new Bluetooth broadcast data of SR23 V0.3.1 or higher.<br>8 Add properties to the SRBLeService class: chargeType，scanIsCharge，scanBatteryLevel，isSupportEcg，projectId |
| V1.1.9 | 2024/11/11 | 1 The device time is synchronized with the Gregorian calendar instead, and the system calendar is not associated. |
| V1.2.0 | 2024/11/18 | 1 Class LTSRingSDK adds setting/getting the lower filter limit of the heart rate. "setHeartrateFilterLowerLimit", "heartrateFilterLowerLimit" |
| V1.2.1 | 2024/12/24 | 1 Improve ecg drawing quality. |
| V1.2.2 | 2025/1/8 | 1 Add debug function to collect all data. The LTSRingSDK class adds the debugCollect property to control whether it is enabled. |
| V1.2.3 | 2025/1/13 | Due to compatibility issues with database encryption, the internal database creation method is changed. In order to adapt to the new io method, the following modifications need to be made:<br>1 podfile add pod 'FMDB'<br>2 Deleted RingDemo/CareRingApp/Libs/DataBase/sqlite3.h, sqlite.h is no longer included.<br>3 The internal database is created using fmdb and renamed "nxringDatabase" without encryption.<br>4 Demo project: Please note the changes in the function "-(void)srBleOEMAuthResult:(BOOL)authSucceddful" in the file BindDeviceListVc.m . |
| V2.0.0 | 2025/3/11 | 1 Added migration of saved user data after upgrading SDK from 1.2.2. The podfile needs to be updated, refer to 1.2. Environment configuration.<br>2 Also suitable for the first deployment of projects starting from V1.2.3 SDK.<br>3 Update the sleep algorithm.<br>4 Fix heart rate issues during workouts. |
| V2.0.1 | 2025/4/3 | 1 Update the sleep algorithm.<br>2 Fix heart rate issues during workouts. |
| V2.0.2 | 2025/4/18 | 1 Fixed the issue that the DBHistoryDataSr03 data was not cleared when the deleteFromTable method of the DBDevices class was called. |
| **V2.0.3** | **2025/5/28** | **1 The SRBleDataProtocal protocol adds callback methods: "-srLedPPgDataRep:", "-srLedStateReport:", "-srPPGMeasuState:" for blood glucose measurement.**<br>**2 SDK adds "functionTurnGlucosePPgMeasure" to turn on ppg measurement for blood glucose measurement function.**<br>**3 Added class SRPpgMeasureState for blood glucose measurement function.**<br>**4 Please contact the business personnel to obtain the macro definitions APPKEY and SECRET in the demo project.**<br>**5 Updated sleep algorithm to 2025-5-20_4b3427.** |

---

# 1. Overview

## 1.1. Flowchart

The SDK follows this workflow for device connection and data processing:

```
┌─────────┐
│  start  │
└─────────┘
     │
     ▼
┌─────────────┐    NO    ┌──────────────┐
│ Has binded  │ ──────► │ bind device  │
│  devices    │         │   process    │
└─────────────┘         └──────────────┘
     │ yes                       │
     ▼                          ▼
┌─────────────────┐              │
│ select one      │ ◄────────────┘
│ binded device   │
└─────────────────┘
     │
     ▼
┌─────────────────┐
│ start ble scan, │
│ only connect    │
│ the selected    │
│ binded device   │
└─────────────────┘
     │
     ▼
┌─────────────────┐
│ start           │
│ synchronize     │
│ history data    │
│ from device     │
└─────────────────┘
     │
     ▼
┌─────────────────┐
│ Calculate       │
│ sleep data      │
└─────────────────┘
     │
     ▼
┌─────────────────┐
│ call back       │
│ calculate       │
│ finished        │
└─────────────────┘
     │
     ▼
┌─────────────────┐
│ query the       │
│ sleep data      │
│ to show         │
└─────────────────┘
     │
     ▼
┌─────────┐
│   end   │
└─────────┘
```

## 1.2. Environment configuration

iPhone7 and later phones (BLE version > 4.2) are better.
iOS Deployment target ≥ 11.0

1. Copy the folder **NexRingSDK** to your project folder.
2. In Xcode, use **“Add files to”** to add the entire **NexRingSDK** folder to your target project.
3. In Xcode → Build Settings → **Other C Flags**, add

```
-DSQLITE_HAS_CODEC -DSQLITE_TEMP_STORE=3 -DSQLCIPHER_CRYPTO_CC -DNDEBUG
```

4. Build Settings → **Preprocess Macros**, add

```
SQLITE_HAS_CODEC=1
```

5. Build Phases → **Link Binary With Libraries**, add **Foundation.framework** and **Security.framework** to your target.

6. Build Settings → **Other Linker Flags**, add `-ObjC`

7. Add to your Podfile:

```
pod 'DateTools'
pod 'MJExtension', '~> 3.4.1'
pod 'FMDB'
```

8. This SDK can only connect to one ring device via Bluetooth at a time.
9. SDK cannot run on simulator.

## 1.3. IMPORTANT!!!

Please select the correct firmware to upgrade. Please read the charging mode of the device information first:

1. The charging mode is wireless charging—please select the OTA firmware update named **SR09W**.
2. The charging mode is NFC charging—please select the OTA firmware update named **SR09N**.
   > If you choose the wrong OTA firmware, the device will not function properly.
3. If you upgrade to version 2.0.0 from a version prior to 1.2.2, data migration runs on first launch.

---

Here is **Section 2** of the NexRing iOS SDK User Guide, transcribed **word‑for‑word** into Markdown, with **all** function descriptions and parameters included:

---

# 2. Start to Use Function

## 2.1.1. Follow the protocol

```objective-c
@protocol SRBleScanProtocal <NSObject>
@protocol SRBleDataProtocal <NSObject>
```

## 2.1.2. Startup service

```objective-c
[[LTSRingSDK instance] registWithCompany:cp];
```

## 2.1.3. About Bluetooth broadcast analysis

Pay attention to the method

```objective-c
- (void)analysisAdvData:(NSDictionary *)advertisementData
```

in **OutsideBleDiscovery.m** of the demo project:

```objective-c
- (void)analysisAdvData:(NSDictionary *)advertisementData {
    NSData *manufacturerData = advertisementData[@"kCBAdvDataManufacturerData"];
    NSString *advDataLocalName = advertisementData[@"kCBAdvDataLocalName"];
    uint8_t deviceColor = 0;
    uint8_t deviceSize = 0;
    if (manufacturerData.length >= 6) {
        // color and size
        Byte *byte = (Byte *)[manufacturerData bytes];
        deviceColor = (NSUInteger)(byte[4]);      // 0-black,1-silver,2-gold,3-rose gold
        deviceSize = byte[5] & 0xFF;             // ring's size
    }
    BOOL isCharging = NO;
    uint8_t batteryLevel  = 0;
    if (manufacturerData.length >= 8) {
        Byte *byte = (Byte *)[manufacturerData bytes];
        isCharging = (byte[6] >> 7) & 0x01;
        batteryLevel = byte[6] & 0x7F;
        NSInteger chipType = (byte[7] >> 4) & 0xFF;
        NSUInteger deviceGen = byte[7] & 0x0F;
        DebugNSLog(@"advName:%@ color:%d,size:%d,isCharging:%d,batteryLevel:%d%%",
                   advDataLocalName, deviceColor, deviceSize, isCharging, batteryLevel);
        return;
    }
    if (manufacturerData.length >= 6) {
        DebugNSLog(@"advName:%@ color:%d,size:%d",
                   advDataLocalName, deviceColor, deviceSize);
    }
}
```

## 2.2. SDK Method description

### 2.2.1. Class LTSRingSDK

// collect all historical data, regardless of whether it is worn or not. Used for debugging.

```objective-c
@property(assign, nonatomic) BOOL debugCollect; // If it is YES, the SDK will also
```

Register sdk. Must be called first. ()

```objective-c
-(void)regist;
```

Register sdk. Must be called first.

- **Parameter cp: company name . defalt is Linktop**

```objective-c
-(void)registWithCompany:(NSString * _Nullable)cp;
```

Set the SDK's lower filter limit for heart rate data.If this interface is not called, the default lower limit is 50. If necessary, call this method once after calling registWithCompany.

- **Parameter hrLimitLow: Lower limit value range [0-200]**

```objective-c
-(void)setHeartrateFilterLowerLimit:(NSUInteger)hrLimitLow;
```

Get the SDK's lower filter limit for heart rate data. Available since 1.2.0

```objective-c
-(NSUInteger)heartrateFilterLowerLimit;
```

Notify the sdk of internally connected or disconnected devices

- **@param peripheralService SRBLeService instance**

```objective-c
-(void)setCurrentPeripheralService:(SRBLeService*_Nullable)peripheralService;
```

iOS ble state

- **@return CBManagerState**

```objective-c
- (CBManagerState)bleCenterManagerState;
```

Start Bluetooth scanning for peripherals inside the sdk.

```objective-c
-(void)startBleScan;
```

Stop Bluetooth scanning for peripherals inside the sdk.

```objective-c
-(void)stopBleScan;
```

Use sdk internal bluetooth management mechanism to connect devices

```objective-c
-(void)connectDevice:(SRBLeService *)device;
```

Disconnect the Bluetooth device. Only used when using sdk internal bluetooth scanning.

```objective-c
-(void)disconnectCurrentService;
```

current connected ring

```objective-c
-(SRBLeService *)currentDevice;
```

Get sdk version

```objective-c
-(NSString *)functionGetSdkVersion;
```

send cmd to set power low mode to device

```objective-c
-(void)functionShutDownDevice;
```

send cmd to reboot device

```objective-c
-(void)functionRebootDevice;
```

get device's battery

```objective-c
-(void)functionGetDeviceBattery;
```

device reset to factory status

```objective-c
-(void)functionDeviceReset;
```

get device's SN code

```objective-c
-(void)functionGetDeviceSN;
```

get device's infomation

```objective-c
-(void)functionGetDeviceInfo;
```

Set the original waveform reporting switch in real-time measurement

- **@param isON YES = ON**

```objective-c
-(void)functionSetRealmeasureWaveSwitch:(BOOL)isON;
```

get device's cache history data

- **retrun YES = cmd send successful retrun NO = the last history data process is translating**

```objective-c
-(BOOL)functionGetHistoryData;
```

clear device's history data cache

```objective-c
-(void)functionClearDeviceHistoryCache;
```

Device activation status settings

- **@param bind YES = activation device NO = deactivate device**

```objective-c
-(void)functionSetBindeDevice:(BOOL)bind;
```

get heart rate or spo2 data by realtime measurement.

- **@param type measurement mode**
- **@param isStart NO=off yes=on**

```objective-c
-(void)functionOxygenOrHeartRate:(REALTIME_MEASURE_TYPE)type IsOpen:(BOOL)isStart;
```

get skin temperature

```objective-c
-(void)functionGetTemperatureOnce;
```

get steps once from ring by realtime measurement

```objective-c
-(void)functionGetStepsOnce DEPRECATED_MSG_ATTRIBUTE("deprecate from V1.1.1");
```

Get the duration of each measurement that the device has set

```objective-c
-(void)functionGetDeviceMeasureDuration;
```

Set the duration of each measurement of the device

- **Parameter duration: duration of each measurement, uint:second**

```objective-c
-(void)functionSetDeviceMeasureDuration:(NSInteger)duration;
```

Turn on sport mode

- **@param durationMinutes Duration Unit: Minute Range (5min - 180min)**
- **@param valueInterval Device value interval, unit - second**

```objective-c
-(void)functionStartSportMode:(uint16_t)durationMinutes
              ValueInterval:(uint16_t)valueInterval DEPRECATED_MSG_ATTRIBUTE("deprecate from V1.1.1, use functionStartSportMode: ValueInterval: WorkType: instead");
```

Turn on sport mode

- **@param durationMinutes Duration Unit: Minute Range (5min - 180min)**
- **@param valueInterval Device value interval, unit - second**
- **@param wkType workout type**

```objective-c
-(void)functionStartSportMode:(uint16_t)durationMinutes
              ValueInterval:(uint16_t)valueInterval
                   WorkType:(WORKOUT_TYPE)wkType;
```

Turn off sport mode manually

```objective-c
-(void)functionShutdownSportMode;
```

blood oxygen measuring setting

- **@param startHor start hour, range in [0 23]**
- **@param startMin start minute, range in [0 59]**
- **@param startSecond start second, range in [0 59]**
- **@param endHor end hour, range in [0 23]**
- **@param endMin end minute, range in [0 59]**
- **@param endSec end second, range in [0 59]**
- **@param interval uint:minute， range in [5,120]**
- **@param isOn switch YES = turn on**

```objective-c
-(BOOL)functionSettingOxygenMeasure:(NSUInteger)startHor
                          StartMin:(NSUInteger)startMin
                          StartSec:(NSUInteger)startSecond
                           Endhor:(NSUInteger)endHor
                          EndMin:(NSUInteger)endMin
                          EndSec:(NSUInteger)endSec
                         Interval:(NSUInteger)interval
                             IsOn:(BOOL)isOn;
```

ecg measurement on and off

- **Parameter on: YES= Turn on , NO = Turn off**
- **Parameter paramObj : Parameters required for measurement**
- **Parameter isFilterWave: YES= Use device ecg algorithm**

```objective-c
-(BOOL)functionECGMeasure:(BOOL)on Param:(EcgParamObj * _Nullable)paramObj
                DispSrc:(BOOL)isFilterWave;
```

Blood glucose ppg measurement switch

- **Parameter on: YES=Start measurement, NO=Stop measuring**

```objective-c
-(void)functionTurnGlucosePPgMeasure:(BOOL)on;
```

#### About OTA

Start ota to upgrade the ring firmware

- **Parameter fileUrl: Device firmware image**

```objective-c
-(void)functionStartOta:(NSURL *)fileUrl;
```

---

## 2.3. SRBleScanProtocal callback methods

```objective-c
@protocol SRBleScanProtocal <NSObject>
@optional
```

scan device list fresh

- **@param perphelArray scaned devices**

```objective-c
- (void)srScanDeviceDidRefresh:(NSArray<SRBLeService *> *)perphelArray;
```

Mobile phone Bluetooth status change notification. Only used when using sdk internal connections.

- **@param state CBManagerState**

```objective-c
- (void)srBlePowerStateChange:(CBManagerState)state;
```

Notify the device that Bluetooth has been connected.

- **@param service Ring Peripherals**

```objective-c
- (void)srBleDidConnectPeripheral:(SRBLeService\*)service;
```

Notify the device that Bluetooth has been disconnected.

- **@param service Ring Peripherals**

```objective-c
- (void)srBleDidDisconnectPeripheral:(SRBLeService\*)service;
```

```objective-c
@end
```

---

## 2.4. SRBleDataProtocal callback methods

```objective-c
@protocol SRBleDataProtocal <NSObject>
```

perphel is ready for read write

- **@param service current connect devices**

```objective-c
- (void)srBleDeviceDidReadyForReadAndWrite:(SRBLeService\*)service;
```

Call back for realtime spo2 measurement

- **@param spo -- spo2**

```objective-c
- (void)srBleRealtimeSpo:(NSNumber \*)spo;
```

Call back for realtime heart rate measurement.

- **@param hr -- heart rate**

```objective-c
- (void)srBleRealtimeHeartRate:(NSNumber \*)hr;
```

Call back for realtime HRV measurement

- **@param hrv -- HRV**

```objective-c
- (void)srBleRealtimeHrv:(NSNumber \*)hrv;
```

call back device's battery level and charging state

- **@param batteryLevel battery level**
- **@param isCharging YES = device is charging**

```objective-c
- (void)srBleDeviceBatteryLevel:(NSUInteger)batteryLevel IsCharging:(BOOL)isCharging;
```

call back value of device's sn code

- **@param sn sn code**

```objective-c
- (void)srBleSN:(NSString \*)sn;
```

Bluetooth report device information

- **@param devInfo device information**

```objective-c
- (void)srBleDeviceInfo:(SRDeviceInfo \*)devInfo;
```

call back value of history data

- **@param currentCount current received data index**
- **@param isComplete YES = translate finish**

```objective-c
- (void)srBleHistorySr03DataWithCurrentCount:(NSInteger)currentCount
  IsComplete:(BOOL)isComplete
```

> DEPRECATED_MSG_ATTRIBUTE("deprecate from V1.0.7, use srBleHistoryDataProgress:IsComplete: instead");

call back realtime steps

- **@param steps steps**

```objective-c
- (void)srBleDeviceRealtimeSteps:(NSNumber \*)steps
```

> DEPRECATED_MSG_ATTRIBUTE("deprecate from V1.1.1");

call back realtime skin temperature

- **@param temperature skin temperature Unit(℃)**

```objective-c
- (void)srBleDeviceRealtimeTemperature:(NSNumber \*)temperature;
```

call back for excute result of sended command

- **@param cmd sended cmd**
- **@param isSucc YES = success**

```objective-c
- (void)srBleCmdExcute:(EXCUTED_CMD)cmd Succ:(BOOL)isSucc
```

> DEPRECATED_MSG_ATTRIBUTE("deprecate from V1.0.7, use srBleCmdExcute:Succ:Reason: instead");

call back for excute result of sended command

- **@param cmd sended cmd**
- **@param isSucc YES = success**
- **@param reason operation failure reason**

```objective-c
- (void)srBleCmdExcute:(EXCUTED_CMD)cmd Succ:(BOOL)isSucc Reason:(CMD_EXECTE_ERROR_REASON)reason;
```

call back history data progress

- **@param currentCount current received data index**
- **@param isComplete YES = translate finish**

```objective-c
- (void)srBleHistoryDataProgress:(float)percent IsComplete:(BOOL)isComplete;
```

gain device's cache data time out

```objective-c
- (void)srBleHistoryDataTimeout;
```

Report device binding status

- **@param isBinded YES = device activated. NO = device not activated**

```objective-c
- (void)srBleIsbinded:(BOOL)isBinded;
```

Call back for OEM auth result

- **Parameter authSucceddful: YES = auth successfully NO = please check company name.**

```objective-c
-(void)srBleOEMAuthResult:(BOOL)authSucceddful;
```

Exception callback when issuing Bluetooth commands

- **Parameter error:error code**

```objective-c
-(void)srBleFunctionErrorCallBack:(FUNCTION_ERROR)error MehthodName:(NSString *)methodNm;
```

```objective-c
@optional
```

Notify that the sleep calculation is complete

```objective-c
- (void)calculatSleepFinish;
```

call back to report device's measure duration. This method will be called back after the method
`functionGetDeviceMeasureDuration` is called

- **Parameter seconds: measuration duration**

```objective-c
-(void)srBleMeasureDuration:(NSInteger)seconds;
```

Report real-time measurement infrared data

- **Parameter irData: infrared dat**

```objective-c
-(void)srBleIrData:(uint16_t)irData;
```

Report real-time measured red light data

- **Parameter redData: red light data**

```objective-c
-(void)srBleRedData:(uint16_t)redData;
```

Report the blood oxygen measurement interval value and whether blood oxygen measurement is
turned on
Parameters:

- **minuteInterval: Blood oxygen measurement interval (unit: minutes)**
- **on: YES = Blood oxygen measurement is on**

```objective-c
-(void)srBleOxygenMeasureInterval:(uint16_t)minuteInterval OxygenSwitch:(BOOL)on;
```

Callback ecg waveform data

- **Parameters ecgObj: ecg waveform data object**

```objective-c
-(void)srBleEcgWave:(SrEcgData *)ecgObj;
```

ecg algorithm results

- **Parameter ecgResult: algorithm results**

```objective-c
-(void)srBleEcgAlgorithmResult:(SrEcgAlgorithmResults *)ecgResult;
```

Detect whether the finger is completely in contact with the ring

- **Parameter leadOn: yes = full contact**

```objective-c
-(void)srBleEcgEcgLeadOn:(BOOL)leadOn;
```

Monochrome LED measurement data callback

```objective-c
- (void)srLedPPgDataRep:(NSMutableArray<NSNumber *> *)dataArry;
```

LED single test status Send 0x63 callback

- **@param on Whether the device has ppg measurement enabled**
- **@param led 0‑Green light, 1‑Red light, 2‑Infrared**
- **@param current electric current**
- **@param autoDim Whether to automatically dim**
- **@param freq Sampling frequency**

```objective-c
- (void)srLedStateReport:(BOOL)on
  Led:(uint8_t)led
  Current:(uint8_t)current
  AutoDim:(uint8_t)autoDim
  Freq:(uint8_t)freq;
```

Status reporting in ppg measurement
@param stateObj State Object

```objective-c
- (void)srPPGMeasuState:(SRPpgMeasureState *)stateObj;
```

```objective-c
@end
```

---

## 2.5. SROTA Protocal callback methods

ota error callback

- **@param errorCode error code**

```objective-c
- (void)srOtaError:(uint8_t)errorCode;
```

OTA completed

- **@param isSuccessful YES = successful**

```objective-c
- (void)srOtaFinish:(BOOL)isSuccessful;
```

OTA upgrade progress

- **@param progress percentage. Range (0-1)**

```objective-c
- (void)srOtaUpdateProgress:(float)progress;
```

---

# 3. About sleep calculation and data acquisition

## 3.1.1. Query heart rate during time period

```objective-c
@interface DBHeartRate : DBValueSuper
```

// If isSportMode is equal to YES, it means that the heart rate is measured in sports mode

```objective-c
@property(assign, nonatomic) BOOL isSportMode;
```

Get the heart rate data reported by the device

- Parameters:
  - macAddress: device mac address
  - beginDate: start of time range
  - endDate: end of time range
  - isDesc: YES = reverse chronological order, NO = chronologically ascending
  - cmpBlk: return result. maxHr -- Returns the largest value in the list,
    minHr -- Returns the smallest value in the list,
    avgHr -- Returns the average of the data in the list

```objective-c
+ (void)queryBy:(NSString * _Nonnull)macAddress
           Begin:(NSDate *)beginDate
             End:(NSDate *)endDate
 OrderBeTimeDesc:(BOOL)isDesc
        Cpmplete:(void(^)(NSMutableArray<DBHeartRate *> *results,
                          NSNumber *maxHr,
                          NSNumber *minHr,
                          NSNumber *avgHr))cmpBlk;
```

Get the heart rate data reported by the device, with a value range limit switch.

- Parameters:
  - macAddress: device mac address
  - beginDate: start of time range
  - endDate: end of time range
  - rangeLimit: NO = Do not limit the output heart rate value range.
  - isDesc: YES = reverse chronological order, NO = chronologically ascending
  - cmpBlk: return result. maxHr -- Returns the largest value in the list,
    minHr -- Returns the smallest value in the list,
    avgHr -- Returns the average of the data in the list

```objective-c
+(void)queryBy:(NSString * _Nonnull)macAddress
 Begin:(NSDate *)beginDate
 End:(NSDate *)endDate
 RangeLimit:(BOOL)rangeLimit
OrderBeTimeDesc:(BOOL)isDesc
 Cpmplete:(void(^)(NSMutableArray<DBHeartRate *> *results,
 NSNumber *maxHr, NSNumber *minHr,
 NSNumber *avgHr))cmpBlk;
```

---

## 3.1.2. Query HRV for selected time

```objective-c
@interface DBHrv : DBValueSuper
```

Get hrv average over time range

- Parameters:
  - macAddress: device mac address
  - beginDate: start of time range
  - endDate: end of time range
  - cmpBlk: return result. average -- average value,
    maxTime -- Last data in ascending time order,
    minTime -- First data in ascending order by time

```objective-c
+(void)queryAverage:(NSString * _Nonnull)macAddress Begin:(NSDate *)beginDate 
End:(NSDate *)endDate Cpmplete:(void(^)(NSNumber * _Nullable average, 
NSNumber * _Nullable maxTime, NSNumber * _Nullable minTime ) )cmpBlk;
```

Get the hrv data collection in the time range

- Parameters:
  - macAddress: device mac address
  - beginDate: start of time range
  - endDate: end of time range
  - isDesc: YES = reverse chronological order, NO = chronologically ascending
  - cmpBlk: return result. maxHrv -- Returns the largest value in the list,
    minHrv -- Returns the smallest value in the list,
    avgHrv -- Returns the average of the data in the list

```objective-c
+(void)queryBy:(NSString * _Nonnull)macAddress Begin:(NSDate *)beginDate 
End:(NSDate *)endDate OrderBeTimeDesc:(BOOL)isDesc 
Cpmplete:(void(^)(NSMutableArray<DBHrv *> *results, NSNumber *maxHrv, 
NSNumber *minHrv, NSNumber *avgHrv))cmpBlk;

@end
```

---

## 3.1.3. Query the finger temperature within the selected time

```objective-c
@interface DBThermemoter : DBValueSuper
```

Get the finger temperature data reported by the device

- Parameters:
  - macAddress: device mac address
  - beginDate: start of time range
  - endDate: end of time range
  - isDesc: YES = reverse chronological order, NO = chronologically ascending
  - cmpBlk: return result. maxThermemoter -- Returns the largest value in the list,
    minThermemoter -- Returns the smallest value in the list,
    avgThermemoter -- Returns the average of the data in the list

```objective-c
+ (void)queryBy:(NSString * _Nonnull)macAddress
           Begin:(NSDate *)beginDate
       EndDate:(NSDate *)endDate
OrderBeTimeDesc:(BOOL)isDesc
    Cpmplete:(void(^)(NSMutableArray<DBThermemoter *> *results,
                      NSNumber *maxThermemoter,
                      NSNumber *minThermemoter,
                      NSNumber *avgThermemoter))cmpBlk;

@end
```

---

## 3.1.4. Query sleep results.

```objective-c
@interface DBSleepData : NSObject

@property(strong, nonatomic) NSNumber *sleepStart;    // sleep start timestamp
@property(strong, nonatomic) NSNumber *sleepEnd;      // sleep end timestamp
@property(strong, nonatomic) NSString *dateString;
@property(strong, nonatomic) NSString *macAddress;

@property(strong, nonatomic) NSNumber *hr;            // Average heart rate during sleep
@property(strong, nonatomic) NSNumber *hrv;           // HRV during sleep
@property(strong, nonatomic) NSNumber *br;            // Average respiration rate during sleep
@property(strong, nonatomic) NSNumber *spo2;          // Average blood oxygen during sleep

@property(strong, nonatomic) NSNumber *hrDip;         // Heart rate immersion ratio (float)
@property(strong, nonatomic) NSNumber *duration;      // Sleep duration unit (seconds)
@property(strong, nonatomic) NSNumber *qulalityDuration; // Quality sleep duration (seconds)
@property(strong, nonatomic) NSNumber *deepDuration;  // Deep sleep duration (seconds)

@property(strong, nonatomic) NSNumber *effieiency;    // (total time minus awake time) ÷ total time
@property(strong, nonatomic) StagingDataV2 *stagingData; // sleep staging data
@property(assign, nonatomic) BOOL isNap;
```

copy object

- Parameter oriSleep: original instance

```objective-c
+ (instancetype)copyWithDbSleepData:(DBSleepData *)oriSleep;
```

Query for sleep data

- Parameters:
  - macAddress: device's mac address
  - beginTime: start of time range
  - endTime: end of time range
  - cmpBlk: return result

```objective-c
+ (void)queryDbSleepBy:(NSString *)macAddress
                 Begin:(NSTimeInterval)beginTime
               EndTime:(NSTimeInterval)endTime
                  Comp:(void(^)(NSMutableArray<DBSleepData *> *results))cmpBlk;

@end
```

---

## 4.1.1. Get the number of steps in the time range

```objective-c
@interface DBSteps : DBValueSuper

@property(strong, nonatomic) NSNumber *motion;
```

Get the pedometer data reported by the device

- Parameters:
  - macAddress: device mac address
  - beginDate: start of time range
  - endDate: end of time range
  - isDesc: YES = reverse chronological order, NO = chronologically ascending
  - cmpBlk: return result

```objective-c
+ (void)queryBy:(NSString * _Nonnull)macAddress
           Begin:(NSDate *)beginDate
             End:(NSDate *)endDate
 OrderBeTimeDesc:(BOOL)isDesc
        Cpmplete:(void(^)(NSMutableArray<DBSteps *> *results))cmpBlk;

@end
```

---

## 4.1.2. Query resting heart rate

```objective-c
@interface DBHistoryDataSr03 : NSObject
```

Query resting heart rate

- Parameters:
  - macAdres: device mac address
  - date: The date you want to query
  - cmpBlk: return result. restHr – 24‑hour resting heart rate for the day of the incoming date

```objective-c
+(void)queryueryRestHrBymacAdres:(NSString *)macAdres Date:(NSDate *)date 
CMP:(void(^)(NSNumber *restHr ))cmpBlk;
```

Query the measurement data of the sport mode.

- Parameters:
  - macAddress: device mac address
  - beginDate: start of time
  - endDate: end of time
  - isDesc: YES = output in reverse chronological order
  - cmpBlk: return result.

```objective-c
+ (void)queryForSportBy:(NSString * _Nonnull)macAddress
                 Begin:(NSDate *)beginDate
                   End:(NSDate *)endDate
       OrderBeTimeDesc:(BOOL)isDesc
              Cpmplete:(void(^)(NSMutableArray<NSDictionary *> *results))cmpBlk;
```

Query resting heart rate with sleep object

- Parameters:
  - sleepObj: sleep object
  - cmpBlk: return result. restHr – lowest heart rate during sleep

```objective-c
+ (void)queryueryRestHrBySleepObj:(DBSleepData *)sleepObj
                             CMP:(void(^)(NSNumber *restHr))cmpBlk;
```

Query the device power history list

- Parameters:
  - macAdres: mac address
  - beginDate: start of time
  - endDate: end of time
  - isDesc: Output results in reverse chronological order
  - cmpBlk: return result. structure of results:
    @{@"time":(NSInteger), @"macAdres":NSString, @"battery":int}
    To use this interface, please upgrade the device firmware. SR09W >= 1.3.8, SR09N >= 2.2.2

```objective-c
+ (void)queryBatteryList:(NSString * _Nonnull)macAdres
                   Begin:(NSDate *)beginDate
                     End:(NSDate *)endDate
         OrderBeTimeDesc:(BOOL)isDesc
                Cpmplete:(void(^)(NSMutableArray<NSDictionary *> *results))cmpBlk;

@end
```

---

## 4.1.3. Query blood oxygen data

```objective-c
@interface DBOxygen : DBValueSuper
```

Get the oxygen data reported by the device

```objective-c
- Parameters:
  - macAddress: device mac address
  - beginDate: start of time range
  - endDate: end of time range
  - isDesc: YES = reverse chronological order, NO = chronologically ascending
  - cmpBlk: return result
+ (void)query:(NSString * _Nonnull)macAddress
         Begin:(NSTimeInterval)beginTime
           End:(NSTimeInterval)endTime
          Desc:(BOOL)isDesc
      Cpmplete:(void(^)(NSMutableArray<DBOxygen *> *results))cmpBlk;

@end
```

---

## 4.1.4. Query respiratory rate data

```objective-c
@interface DBRespiratory : DBValueSuper
```

Get the respiratory rate data reported by the device

```objective-c
- Parameters:
  - macAddress: device mac address
  - beginDate: start of time range
  - endDate: end of time range
  - isDesc: YES = reverse chronological order, NO = chronologically ascending
  - cmpBlk: return result
+ (void)query:(NSString * _Nonnull)macAddress
         Begin:(NSTimeInterval)beginTime
           End:(NSTimeInterval)endTime
          Desc:(BOOL)isDesc
      Cpmplete:(void(^)(NSMutableArray<DBRespiratory *> *results))cmpBlk;

@end
```

---

## 5. Class About sleep Staging Data

### 5.1.1. StagingListObj

```objective-c
@interface StagingListObj : NSObject

@property(strong, nonatomic) NSNumber *time;   // timestamp
@property(strong, nonatomic) NSNumber *hr;     // heart rate data
@property(strong, nonatomic) NSNumber *motion; // motion count

@end
```

### 5.1.2. StagingSubObj

```objective-c
@interface StagingSubObj : NSObject

@property(assign, nonatomic) SleepStagingType type;                           // sleep stage type
@property(strong, nonatomic) NSMutableArray<StagingListObj *> *list; // staging node set

@end
```

### 5.1.3. StagingDataV2

```objective-c
@interface StagingDataV2 : NSObject

@property(assign, nonatomic) NSTimeInterval startTime;             // sleep start timestamp
@property(assign, nonatomic) NSTimeInterval endTime;               // Sleep end timestamp
@property(assign, nonatomic) double averageHr;                     // sleep average heart rate
@property(strong, nonatomic, nullable) NSMutableArray<StagingSubObj *> *ousideStagingList; // sleep staging data

@end
```

---

## 6. Class about ECG measurement

### 6.1.1. EcgParamObj: Parameters of the ecg measurement command

```objective-c
@interface EcgParamObj : NSObject

@property(assign, nonatomic) BOOL isRowWave; // YES=original waveform。 NO=Waveform processed by device algorithm

+ (EcgParamObj *)defaultParam;
- (CGFloat)transWaveToVol:(CGFloat)wave; // Convert waveform to drawing data method, only used when using device algorithm

@end
```

---

## 6.1.2. SrEcgAlgorithmResults : ecg measurement results

```objective-c
typedef NS_ENUM(NSUInteger, ECG_Arrhythmia) {
    //The arrhythmia test is incomplete and has no results.
    Arrhythmia_NO_FINNISH           = 0,
    //The arrhythmia test was completed and no abnormal events were found.
    Arrhythmia_NORMAL               = 1,
    // Arrhythmia workup was completed and no good enough ECG was collected to make any decisions.
    Arrhythmia_NOT_ENOUGH_DATA      = 2,
    //Arrhythmia test completed, bradycardia detected.
    Arrhythmia_Bradycardia          = 3,
    //Arrhythmia workup was completed and atrial fibrillation (AFib) was detected.
    Arrhythmia_AFib                 = 4,
    // 心动过速.Tachycardia
    Arrhythmia_Tachycardia          = 5,
    // The arrhythmia test was completed and there were abnormalities, but bradycardia, atrial fibrillation, and tachycardia could not be confirmed.
    Arrhythmia_Abnormal_unknowReason = 6,
};

typedef NS_ENUM(NSUInteger, ECG_Signal_Quality) {
    ECG_SQ_NO_SIGNAL                = 0, // The ECG signal is not present. That is, the user is not connected to the ECG device.
    /*The user is connected to an ECG device, but the ECG signal quality is poor and the heartbeat cannot be determined. This may be due to excessive noise on the ECG signal. No ECG algorithm can operate at this level of signal quality.*/
    ECG_SQ_TOO_MUSH_NOISE_NO_HR     = 1,
    /* This status indicates that the heartbeat can be determined in the ECG signal, but a large amount of noise is detected in the signal. In this kind of User authentication/identification is not possible at signal quality level.*/
    ECG_SQ_NOISE                    = 2,
    ECG_SQ_GOOD                     = 3, // The signal is very good
};

ecg measurement results
@interface SrEcgAlgorithmResults : NSObject

//  Heart rate 0-invalid, 1-heart rate lower than 40, 254-heart rate higher than 200
@property(assign, nonatomic) int heartRate;
```

```objective-c
//Heart rate check results
@property(assign, nonatomic, readonly) ECG_Arrhythmia arrhythmia;

//Signal quality
@property(assign, nonatomic, readonly) ECG_Signal_Quality ecgSq;

// The ECG signal amplitude is very low, please make sure the contact surfaces are clean and try again.
@property(assign, nonatomic, readonly) BOOL low_amplitude;

//There is noticeable noise in the ECG signal, please make sure you are not holding the device too tightly and try again.
@property(assign, nonatomic, readonly) BOOL significant_noise;

//YES = The EKG signal seems unstable, make sure you remain still and try again.
@property(assign, nonatomic, readonly) BOOL unstable_signal;

//Not enough data, please make sure to follow the ECG recording guidelines and try again.
@property(assign, nonatomic, readonly) BOOL not_enough_data;

@property(assign, nonatomic, readonly) uint16_t rmssd, sdnn;

//Pressure index 0-100 is valid, 0XFF means invalid
@property(assign, nonatomic, readonly) uint8_t stress;

// basal metabolic rate, Unit: Kcal/m
@property(assign, nonatomic, readonly) uint16_t bmr;

// Active energy consumption, Unit: Kcal/m
@property(assign, nonatomic, readonly) uint16_t activeCal;

@property(assign, nonatomic, readonly) BOOL present; // True if the user is connected to an EKG device, false otherwise.

@property(assign, nonatomic, readonly) BOOL alive;   // True if the user's heartbeat is detected, false otherwise.

@end
```

---

## 6.1.3. SrEcgData : Reported waveform data

```objective-c
typedef NS_ENUM(NSUInteger, SRECG_TYPE) {
    SRECG_TYPE_ONLY_ECG,  // Only ecg data.
    SRECG_TYPE_ECG_PPG,   // ecg and ppg mixed.
};

ecg waveform data object
@interface SrEcgData : NSObject

@property(assign, nonatomic) SRECG_TYPE type;

@property(strong, nonatomic) NSMutableArray<NSNumber *> *ecgArray; // Device reports waveform data

@property(assign, nonatomic) BOOL isAlgorithData; // YES = Use device algorithm. NO = Raw waveform data.

@end
```

---

## 6.1.4. Usage process of interface and callback

> **Please refer to the code of the demo project.**
> Methods `-(void)startEcgMeasure` and `-(void)stopEcgMeasure` in class `EcgMeasureVc.m`.
> And pay attention to the callback methods:
>
> ```objective-c
> -(void)srBleEcgWave:(SrEcgData *)ecgObj;
> -(void)srBleEcgAlgorithmResult:(SrEcgAlgorithmResults *)ecgResult;
> ```

---

# 7. Other Class

## 7.1.1. DBDevices

```objective-c
typedef NS_ENUM(NSInteger, DBDEVICE_CHARGE_TYPE) {
    CHARGE_UNKNOW = -1, // Charging type not obtained
    CHARGE_MA      =  0, // Magnetic charging
    CHARGE_WILESS  =  1, // Wireless charging
    CHARGE_NFC     =  2, // NFC charging
};
```

```objective-c
@interface DBDevices : NSObject

@property(assign, nonatomic) NSNumber             *cId;         // unique index
@property(strong, nonatomic)   NSString           *macAddress;  // Bluetooth peripheral mac address
@property(strong, nonatomic)   DeviceOtherInfo    *otherInfo;   // Other information about the device

Query all DBDevices instances saved locally
- Parameter cmpBlk: return result
+ (void)queryAllByCpmplete:(void(^)(NSMutableArray<DBDevices *> *results))cmpBlk;

Save a new binded device record locally
- Parameter complete: return result
- (void)insert:(void(^)(BOOL succ))complete;

Update other information of the device saved locally
- Parameter complete: return result
- (void)updateOtherInfo:(void(^)(BOOL succ))complete;

Delete binded device. All data associated with the mac address of this device will be cleared.
- Parameter cmpBlk: call back
- (void)deleteFromTable:(void (^)(void))cmpBlk;

Select ota parameters
- Parameter blk: call back. cat:Used to query firmware package information. If it is nil, an error has occurred.
- (void)chooseOTAugument:(void(^)(NSString * _Nullable cat))blk;

@end
```

---

## 7.1.2. SRDeviceInfo

```objective-c
typedef NS_ENUM(NSUInteger, DEV_COLOR) {
    DEV_COLOR_DARK                  = 0, // color dark
    DEV_COLOR_SILVER                = 1, // color silver
    DEV_COLOR_GOLD                  = 2, // color gold
    DEV_COLOR_ROSE_GOLD             = 3, // rose gold
    DEV_COLOR_GOLD_MIX_SILVER       = 4, // 金/银混色 (Gold and silver mixed)
    DEV_COLOR_PURPLE_MIX_SILVER     = 5, // 紫/银混色 (Purple and silver mixed)
    DEV_COLOR_ROSEGOLD_MIX_SOLVER   = 6, // 玫瑰金/银混色 (Rose gold and silver mixed)
};

typedef NS_ENUM(NSInteger, MAIN_CHIP_TYPE) {
    MAIN_CHIP_14531_00 = 0,
    MAIN_CHIP_14531_01 = 1,
    MAIN_CHIP_14592    = 2,
}; // ring's main chip type

@interface SRDeviceInfo : NSObject

@property(assign, nonatomic, readonly) DEV_COLOR    color;          // ring's color
@property(assign, nonatomic, readonly) NSUInteger   size;           // ring's size
@property(strong, nonatomic, readonly) NSString     *softWareVersion; // ring's Firmware version
@property(strong, nonatomic, readonly) NSString     *bleMacAddress;  // ring's mac address

@end
```

---

## 7.1.3. SRBLeService

```objective-c
@interface SRBLeService : NSObject

/* Querying Sensor */
@property (readonly) CBPeripheral *peripheral;       // Bluetooth Peripheral Object
@property (strong, nonatomic) NSNumber *rssi;        // RSSI while scanning
@property (strong, nonatomic) NSString *advDataLocalName; // Bluetooth broadcast name
@property (strong, nonatomic) NSString *macAddress;       // Bluetooth MAC address

@property (assign, nonatomic) DEV_COLOR deviceColor;      // color
@property (assign, nonatomic) int       deviceSize;       // size
@property (assign, nonatomic) MAIN_CHIP_TYPE mainChipType;   // main chip
@property (assign, nonatomic) NSUInteger       deviceGeneration; // generation
@property (strong, nonatomic) NSNumber       *needOemAuth;   // need OEM auth
@property (strong, nonatomic) NSString       *snString;
@property (strong, nonatomic) NSData         *authSnData;
@property (strong, nonatomic) NSString       *softWareVersion; // ring's firmware version
@property (assign, nonatomic) NSInteger      hrMeasureDurations;
@property (assign, nonatomic) BOOL           isBinded;       // Is ring bound
@property (assign, nonatomic) BOOL           isSupportSportMode;
@property (strong, nonatomic) NSNumber       *chargeType;    // Charging Type
@property (strong, nonatomic) NSNumber       *scanIsCharge;     // from adv packet: charging status
@property (strong, nonatomic) NSNumber       *scanBatteryLevel; // from adv packet: battery level
@property (assign, nonatomic) BOOL           isSupportEcg;
@property (assign, nonatomic, readonly) NSUInteger projectId;

- (instancetype)initWithPeripheral:(CBPeripheral *)peripheral;

create instance. Use when scanning externally
@param advertisementData Bluetooth Broadcast Dictionary
- (void)setAdvData:(NSDictionary *)advertisementData;

@end
```

---

## 7.1.4. SRPpgMeasureState

```objective-c
@interface SRPpgMeasureState : NSObject

@property(assign, nonatomic) BOOL isWearing; // Wearing
@property(assign, nonatomic) BOOL isDimming; // yes = dimming in progress

@end
```

---

# 8. About OTA

Please refer to the `MainSettingVc.m` file in the DEMO project.
The demo’s table‑view delegate handles your taps:

```objective-c
- (void)tableView:(UITableView *)tableView
didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    switch (self.dataArray[indexPath.section][indexPath.row].intValue) {
        case SET_TAG_UPGRADE_DEVICE: {
            // ……
        }
        case SET_TAG_DWNLD_OTAIFRMWARE: {
            // ……
        }
    }
}
```
