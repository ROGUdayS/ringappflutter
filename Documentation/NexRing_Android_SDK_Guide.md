# NexRing Android SDK Guide V1.4.0

> **Note**: This documentation covers NexRing Android SDK V1.4.0, which includes significant enhancements over V1.2.7. Key V1.4.0 features include new BGEM (Blood Glucose Evaluation & Monitoring) APIs, enhanced PPG data collection, external ECG and sleep staging algorithm libraries, and improved OEM authentication with the oemAuth library.

## Version 1.4.0 Migration Notes

### Breaking Changes from V1.2.7:

- **External Dependencies**: V1.4.0 requires additional JAR libraries for ECG algorithms and sleep staging
- **OEM Authentication**: Updated from `oemCerti` library to `oemAuth` library
- **New Product Models**: Added support for SR28 and SR28C models
- **Enhanced BGEM**: New specialized PPG APIs for blood glucose monitoring
- **Improved Proguard Rules**: Additional rules required for external dependencies

### New Features in V1.4.0:

- BGEM (Blood Glucose Evaluation & Monitoring) functionality
- Specialized PPG data collection APIs for BGEM
- Enhanced server API support with additional context parameters
- Improved ECG algorithm integration
- Advanced sleep staging capabilities

### Device Compatibility for V1.4.0 Features:

- **BGEM Functionality**: Only supported on SR23 and SR28 models
- **Enhanced PPG Data Collection**: Available on all supported models
- **Advanced ECG**: Available on models with ECG support (check `supportECGFunc` in DeviceInfo)
- **Enhanced Sleep Staging**: Available on all models with sleep tracking capabilities
- **OTA Firmware Updates**: Not supported on SR28C model

---

## Revision History

| Version    | Date           | Description                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| ---------- | -------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| V1.0.0     | 2022.10.26     | Initial version                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      |
| V1.1.0     | 2023.03.28     | New version, APIs have been added and deleted, and some APIs have been redefined.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| V1.2.0     | 2023.06.07     | 1. Add OEM Certification function. For details, see 2.5 SecurityApi.<br>2. The sleep data can output a nap with a minimum of 20 minutes and a maximum of 1 hour.<br>&nbsp;&nbsp;&nbsp;&nbsp;2.1 Added Boolean type parameter `isNap` in data class SleepData;<br>&nbsp;&nbsp;&nbsp;&nbsp;2.2 Added constant parameter `SLEEP_STATE_NAP`.<br>3. API `toColorSize()` is deprecated, Use new API `parseScanRecord()` instead. Added data class ScanRecordInfo.<br>4. Changed parameter voltage in data class BatteryInfo to be nullable.<br>5. Added Int type parameter generation in data class DeviceInfo, and this parameter is nullable.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| V1.2.1     | 2023.06.29     | 1. Added `getHealthMeasurementDuration(…)` & `setHealthMeasurementDuration(…)` in SettingsApi.<br>2. If you want to implement sports mode in APP, please see HealthApi.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                              |
| V1.2.2     | 2023.07.14     | 1. Fixed some bugs.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| V1.2.3     | 2023.08.22     | 1. Added `startWorkoutMode(…)` & `endWorkoutMode(…)` in HealthApi.<br>2. Added `getWorkoutData(…)` in SleepApi.<br>3. Added `onSyncDataError(…)` in OnSleepDataLoadListener.<br>4. Added `onCallbackPPGReadings(…)` parameter hrv & `onTakePPGReadingsError(…)` & `onOutputRawData(..)` in OnPPGReadingsListener.<br>5. Add data class WorkoutData to define which parameters Workout historical data can get.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       |
| V1.2.4     | 2023.09.06     | 1. Fixed some apis like `onTakePPGReadingsError(…)`, `onSyncDataError(…)` not work issue.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| V1.2.5     | 2023.09.27     | 1. Added `getStepsList(…)` in SleepApi.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                              |
| V1.2.6     | 2023.12.13     | 1. Remove `getTotalSteps(…)` in HealthApi.<br>2. Added Int type parameter chargingMode in data class DeviceInfo.<br>3. Added Boolean type parameter isRunning in HealthApi `startWorkoutMode(…)`.<br>4. Added instructions for "How to calculate calories?"<br>5. Added instructions for OTA upgrade "How to choose the firmware for devices with different charging modes".                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         |
| V1.2.7     | 2023.12.26     | 1. Added `onOutputRawData(ir:Int, red:Int)` in interface OnPPGReadingsListener.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      |
| V1.2.8     | 2024.02.06     | 1. Added `getRRList(…)` & `getSpo2List(…)` in SleepApi.<br>2. Added `getSpoMeasurementParam(…)` & `setSpoMeasurementParam(..)` in SettingsApi.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       |
| V1.2.9     | 2024.03.21     | 1. Added `lib.linktop.nexring.api.LOAD_DATA_EMPTY`;<br>&nbsp;&nbsp;&nbsp;&nbsp;When you call `syncDataFromDev()` and the device does not have any new data to synchronize, call back in fun `onSyncDataFromDevice(...)`;<br>2. OTA adds a new way -- querying new firmware from LINKTOP's server. See 2.8 for details.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               |
| V1.3.0     | 2024.03.29     | 1. From now on, you must set the Bluetooth MTU to 43, instead of the default 23. For details, please refer to the process of class BleManager in the Demo project.<br>2. Add related APIs for ECG function. To learn more, you can start by reading HealthApi.<br>3. Added Boolean type parameters `supportWorkoutMode` & `supportECGFunc` in data class DeviceInfo                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| V1.3.1     | 2024.05.15     | 1. Product colors have three new color definitions:<br>&nbsp;&nbsp;&nbsp;&nbsp;`PRODUCT_COLOR_GOLD_SILVER_MIXED`;<br>&nbsp;&nbsp;&nbsp;&nbsp;`PRODUCT_COLOR_PURPLE_SILVER_MIXED`;<br>&nbsp;&nbsp;&nbsp;&nbsp;`PRODUCT_COLOR_ROSE_GOLD_SILVER_MIXED`;<br>2. Added nullable String type parameter sn in data class ScanRecordInfo.<br>3. Added new APIs `getRhrII(…)` & `getHistoryBatteryLevelList(…)` in SleepApi.<br>4. Added Byte type parameter productType in data class DeviceInfo.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                             |
| V1.3.2     | 2024.06.26     | 1. Fixed some SDK bugs.<br>2. OTA server request API changed from HTTP to HTTPS. Please see 2.8 for details.<br>3. Added explanation of the calorie algorithm for yoga workouts. Please see 2.4 for details.<br>4. Compatible with the new version of Bluetooth scan record raw data parsing for SR23, the device firmware version must be 0.3.1 or higher.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| V1.3.3     | 2024.11.14     | Add blood glucose measurement function                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               |
| V1.3.4     | 2024.11.19     | Added integer var minHr in SleepApi to configure the minimum heart rate value that can be queried.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| V1.3.5     | 2024.12.24     | Fixed ECG filtering issue.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| V1.3.6     | 2025.01.24     | Added `getHistoricalList(…)` in SleepApi to query historical data stored in the SDK database. Since this version, the historical data table will store all historical data reported by the device, including historical data marked as not worn and charging.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| V1.3.7     | 2025.03.14     | 1. When synchronizing historical data, if hr < minHr, replace the value of hr with minHr and then save it in the database.<br>&nbsp;&nbsp;&nbsp;&nbsp;If the historical data is in the following situations, the heart rate value will not be replaced:<br>&nbsp;&nbsp;&nbsp;&nbsp;(1) Indicates that the device is charging<br>&nbsp;&nbsp;&nbsp;&nbsp;(2) Indicates that the device is not being worn<br>&nbsp;&nbsp;&nbsp;&nbsp;(3) hr = 0, which means that the device has not measured the heart rate result.<br>2. Fixed the potential SDK crash issue caused by the addition of the ECG algorithm library in the previous version. The API call process for ECG measurement has been optimized. Two new APIs, `initECG()` and `destroyECG()`, have been added. For specific usage, please refer to the API instructions in the documentation and the code examples in the Demo project.<br>3. The `getHistoricalList(…)` in SleepApi has added a Boolean parameter queryAll, which is used to control whether to query all historical data. For specific usage, please refer to the instructions for this parameter in the documentation.                                                                                                                                                                                                                                                                                                                                                                                                                     |
| **V1.4.0** | **2025.04.01** | **1. This version of the SDK includes significant changes:**<br>**1.1) The internal sleep analysis algorithm library has been removed and replaced with an external dependency. Developers need to manually reference the dependency package.**<br>**1.2) The internal ECG algorithm library has been removed and replaced with an external dependency. Developers need to manually reference the dependency package.**<br>**1.3) The dependency package for OEM authentication, previously named oemCerti, has been renamed to oemAuth. Related APIs and constant names have also been updated. Please ensure to update this dependency package when updating the SDK. For details, refer to this documentation and the demo project code.**<br>**1.4) Starting from this version, the OEM authentication process no longer verifies the APK's signature information by default. If you still require APK signature verification, please contact us.**<br>**2. Added string val cid in data class ScanRecordInfo.**<br>**3. The BGEM server API has been updated. Please refer to the documentation and demo code for specific changes.**<br>**4. Add `startReceivePPGData(…)` and `endReceivePPGData(…)` in HealthApi. These two new APIs are only available on SR23 or newer model rings.**<br>**5. The parameter productType in the data class DeviceInfo has been renamed to productModel. Correspondingly, the constants PRODUCT*TYPE*_ have also been renamed to PRODUCT*MODEL*_.**<br>**6. Optimized the issue of low heart rate during workout for SR09N.** |

---

# 1. Overview

## 1.1 Development Environment

- **Development Tool**: Use **Android Studio** for project development.
- **SDK Format**: The SDK is provided as an **AAR library**. If a JAR file is necessary, rename the `.aar` file to `.zip`, extract the contents, and use the `.jar` library inside.
- **Programming Language**: The SDK is developed in **Kotlin**.
- **API Compatibility**:

  - Minimum Supported API: **API 23 (Android 6.0 Marshmallow)**
  - Maximum Supported API: **API 33 (Android 13 Tiramisu)**

---

## 1.2 How to Integrate

### 1.2.1 Library AAR Configuration

Follow these steps to integrate the SDK into your Android project:

1. **Copy SDK module**

   - Copy the module folder (`sdk`) from the provided SDK to the root directory of your Android project.

2. **Update `settings.gradle`**

   - In your project's root directory, add the SDK module reference in the `settings.gradle` file:

   ```gradle
   include ':app', ':sdk'
   ```

3. **Update `app/build.gradle`**

   - Add the dependency for the SDK module in your app module's `build.gradle` file:

   ```gradle
   implementation project(path: ':sdk')
   ```

4. **Rebuild Project**

   - Recompile your project by clicking **Build → Rebuild Project** in the Android Studio menu bar.

---

### 1.2.2 Dependent Library Configuration

Add the following dependencies to your app module’s `build.gradle` file:

```gradle
implementation "androidx.room:room-runtime:2.5.0"
kapt "androidx.room:room-compiler:2.5.0"
implementation 'net.zetetic:android-database-sqlcipher:4.5.3'

// Required external dependencies for V1.4.0
implementation files('libs/ECGAlgorithm.jar')
implementation files('libs/SleepStaging.jar')
```

---

### 1.2.3 AndroidManifest.xml Configuration

Since the device communication uses Bluetooth Low Energy (BLE), add these permissions in your `AndroidManifest.xml` file:

#### **For applications targeting below Android 12:**

```xml
<uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30" />
<uses-permission android:name="android.permission.BLUETOOTH_ADMIN" android:maxSdkVersion="30" />
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" android:maxSdkVersion="30" />
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" android:maxSdkVersion="30" />
```

#### **For applications targeting Android 12 or above:**

```xml
<uses-permission android:name="android.permission.BLUETOOTH_SCAN" android:usesPermissionFlags="neverForLocation" tools:targetApi="s" />
<uses-permission android:name="android.permission.BLUETOOTH_CONNECT" android:usesPermissionFlags="neverForLocation" tools:targetApi="s" />
```

> **Note**: Android 12 changed the Bluetooth permissions policy, so you need to ensure compatibility for different Android versions. Refer to Google's official documentation for detailed guidance.

Here's the complete **Section 2.1 Function** from the **NexRing Android SDK Guide V1.4.0** documentation, reproduced word by word with all the function descriptions and parameters:

---

# 2. API

## 2.1 Function

The SDK establishes a connection and communicates with the device through the **BLE protocol**. But the scanning of the Bluetooth part, the connection is **open**, which means that **you need to build this part of the function yourself**, and the SDK helps to encapsulate the communication protocol and data analysis part, based on which you can control the device behavior, obtain the basic information of the device and the measured results Health data and sleep data. You can use this set of SDK to develop smart ring-related applications for mobile devices based on the Android system.

---

## 2.2 Interface NexRingManager

`NexRingManager` is a basic interface class of this SDK, which is used to realize the function collection of communicating with Bluetooth smart ring devices.

---

### 2.2.1 object class NexRingManager

`NexRingManager` contains a companion object to initialize, destroy, and obtain `NexRingManagerApi` entity object.

#### Functions:

```kotlin
fun init(application: Application)
```

Initialize the SDK.

```kotlin
fun destroy()
```

Destroy the SDK.

```kotlin
fun get(): NexRingManager
```

Gets the singleton object of the NexRingManagerApi.

**Note**: If the APP is built in JAVA language, calling the above API needs to be as follows, for example:

```java
NexRingManager.INSTANCE.init(…);
```

---

### 2.2.2 NexRingManager

#### Functions:

```kotlin
fun setBleGatt(gatt: BluetoothGatt?)
```

Set a BluetoothGatt object to the SDK.

- **@param gatt**: A BluetoothGatt object, nullable. It is recommended to set a non-null object when the callback function `onServicesDiscovered(…)` of BluetoothGattCallback responds successfully; leave it empty when the Bluetooth connection is disconnected.

```kotlin
fun registerRingService()
```

Register ring service.

```kotlin
fun isRingServiceRegistered(): Boolean
```

Determine whether ring service is registered.
**@Return**: true means registered, false means unregistered.

```kotlin
fun unregisterRingService()
```

Unregister ring service.

```kotlin
fun deviceApi(): DeviceApi
```

Get the DeviceApi interface object. For details, see **2.3**.

```kotlin
fun healthApi(): HealthApi
```

Get the HealthApi interface object. For details, see **2.4**.

```kotlin
fun securityApi(): SecurityApi
```

Get the SecurityApi interface object. For details, see **2.5**.

```kotlin
fun settingsApi(): SettingsApi
```

Get the SettingsApi interface object. For details, see **2.6**.

```kotlin
fun sleepApi(): SleepApi
```

Get the SleepApi interface object. For details, see **2.7**.

```kotlin
fun upgradeApi(): UpgradeApi
```

Get the UpgradeApi interface object. For details, see **2.8**.

---

## 2.3 Interface DeviceApi

```kotlin
fun getBatteryInfo(result: ((BatteryInfo) -> Unit)?)
```

Get battery information.
**@param result**: Data callback interface object of type BatteryInfo. For details, see **2.12.1**.

```kotlin
fun getDeviceInfo(result: ((DeviceInfo) -> Unit)?)
```

Get device information.

- **@param result**: Data callback interface object of type DeviceInfo. For details, see **2.12.2**.

```kotlin
fun getSN(result: ((String) -> Unit)?)
```

Get the serial number of the device.

- **@param result**: Data callback interface object of type String.

```kotlin
fun getBindState(result: ((Boolean) -> Unit)?)
```

Get whether the device is already a bound device.

- **@param result**: Data callback interface object of type Boolean.

```kotlin
fun bind(result: ((Int) -> Unit)?)
```

Send a command to the device to make the device in the bound state.

- **@param result**: Callback of command result, Int type, `0` is success.

```kotlin
fun unbind(result: ((Int) -> Unit)?)
```

Send a command to the device to put the device in the unbound state.

- **@param result**: Callback of command result, Int type, `0` is success.

```kotlin
fun reboot()
```

Send a reboot command to the device.

```kotlin
fun factoryReset()
```

Send a factory reset command to the device.
**NOTE**: This command will factory reset the device. All stored data will be cleared.

```kotlin
fun shutdown()
```

Send a shutdown command to the device.

---

## 2.4 Interface HealthApi

```kotlin
fun takePPGReadings(onlyHr: Boolean)
```

Take PPG readings, you can take blood oxygen reading and heart rate reading. Once called, the device will continuously measure and report the readings to the APP.

- **@param onlyHr** Boolean type, `true` means to take only heart rate reading, `false` means to take blood oxygen reading and heart rate reading at the same time.;

```kotlin
fun cancelTakePPGReadings()
```

Cancels taking PPG readings.

Note: After enabling the acquisition of PPG readings, the device will continuously update and call back the readings to the APP; the APP needs to actively call `cancelTakePPGReadings()` according to its own needs.;

```kotlin
fun setOnPPGReadingsListener(listener: OnPPGReadingsListener?)
```

Set up the PPG readings listener.

**@param listener** `OnPPGReadingsListener` object (for interface details, see 2.10).;

```kotlin
fun isTakingPPGReadings(): Boolean
```

Returns whether PPG readings are being taken. Boolean.;

```kotlin
fun getFingerTemperature(result: ((Double) -> Unit)?)
```

Get finger temperature data.

- **@param result** Double‑type data callback interface object.;

```kotlin
fun startWorkoutMode(
    interval: Int,
    duration: Int,
    isRunning: Boolean,
    result: ((Int) -> Unit)?
)
```

Turn on workout mode on your ring. Once the workout mode is turned on, the ring will continuously measure and record changes in heart rate and steps at regular intervals as a historical data until the set workout duration is reached, or you can call the API endWorkouMode(...) to end early. During workout mode, you don't have to keep your Ring connected to your phone via Bluetooth

- **@param interval** Int type, the interval for recording workout history data in seconds. The parameter range is 10 ~ 180 seconds.
- **@param duration** Int type, the duration of the workout mode in minutes. The parameter range is 5 ~ 180 minutes.
- **@param isRunning** Boolean type, indicating the algorithm used by the device to calculate workout heart rate. If the type of workout you want to start is Walking or Running, please set this parameter to true, otherwise set it to false.
- **@param result** Int type data callback interface object. 0 is success, else is error codes and defined as followed:
  - 1: command executed failed.
  - 2: OEM authentication failed when ring connected.
  - 3: Ring is actively measuring.
  - 4: Ring is in workout mode.
  - 5: Ring is performing APP-initiated measurement
  - 6: Parameter Erroe

> _Note:_ Workout mode increases power consumption; avoid when battery is low. We do not recommend turning on this mode when the device is low on power.

```kotlin
fun endWorkoutMode(result: ((Int) -> Unit)?)
```

Turn off workout mode on your device. After ending the workout mode, you can call **syncDataFromDev()** to synchronize historical data from the ring, and then call **getWorkoutData(...)** to get the corresponding workout data after the synchronization is completed.

- **@param result** Int type data callback interface object. For the definition of this value, see above.

> _Tip:_ Sports Mode means that the device continuously measures and reports heart rate readings. If you want to integrate this mode in your APP, just to call the above APIs to achieve it

---

### How to calculate calories?

1. Calculate calories by user’s height and workout steps. This method is suitable for workouts that actually produce steps, such as Running, Walking.

   ① **StepLength (m)** = 0.45 × **Height (cm)** ÷ 100
   The step length is calculated based on the user's height, which is generally 0.45 times the height.

   ② **Distance (m)** = **StepLength** × **Steps**
   Multiply the step length by the steps to get the distance traveled by the user during this workout.

   Regarding getting the steps during a workout, you can call the API like this:

   ```kotlin
   NexRingManager.get().getWorkoutData(btMac, startTs, endTs) {
       val steps = it.second.run {
           last().steps.minus(first().steps)
       }
   }
   ```

   ③ **Calories (Cal)** = **Distance** × **WeightCoefficients\[Intensity]**

   - **WeightCoefficients** = {0.05, 0.08, 0.1}
   - **Intensity** = {0 (easy), 1 (moderate), 2 (hard)}

   For example:

   ```text
   Height = 170 cm, steps = 3000, intensity = 1
   Calories = (0.45 × 170 ÷ 100) × 3000 × 0.08 = 184 Cal
   ```

2. Calculate calories by user’s weight and workout duration. This method is suitable for workouts that are not related to steps, such as Cycling, Mountain Biking, Swimming, etc. It should be noted that for the device, these workouts may still cause the device to accumulate some steps, but these steps cannot be used to calculate calories using the method 1.

   **Calories (Cal)** = **Weight (kg)** × **MetCoefficients\[Intensity]** × **Duration (hour)**
   Different workouts have different MetCoefficients:

   - Cycling = {4.34, 6.02, 8.54}
   - Mountain biking = {6.02, 7.02, 12.57}
   - Swimming = {3.83, 6.85, 8.54}
   - Intensity = {0 (easy), 1 (moderate), 2 (hard)}

   For example:

   ```text
   Weight = 65 kg, duration = 0.5 hour, intensity = 2, Swimming
   Calories = 65 × 8.54 × 0.5 = 278 Cal
   ```

3. For yoga, the method of calculating calories is the same as 2, except that the [intensity] parameter is not required in the formula. Different yoga workouts have different
   MetCoefficients:
   - Hatha Yoga = 2.5
   - Iyengar Yoga = 2.3
   - Vinyasa Yoga = 5.0
   - Power Yoga = 4.0
   - Hot Yoga = 6.0
   - Ashtanga Yoga = 4.8
     For example:
     Weight = 65 kg, duration = 1 hour, Hatha Yoga
     Calories = 65 × 2.5 × 1 = 162.5 Cal

---

```kotlin
fun initECG()
```

Initialize the ECG module, and then you can start the ECG measurement.

> **V1.4.0 Note**: ECG initialization now requires the external ECGAlgorithm.jar library to be properly integrated in your project dependencies. Ensure the JAR file is placed in your `libs/` directory and included in your build.gradle file.

```kotlin
fun destroyECG()
```

After initializing the ECG module, if you no longer want to use it, you must destroy it, provided that
you have not started or have already ended the ECG measurement.

```kotlin
fun setOnECGMeasurementListener(listener: OnECGMeasurementListener?)
```

- **@param listener** OnECGMeasurementListener object, For details (see 2.11)

```kotlin
fun startECG(
    @SampleRate sampleRate: Int,
    @PGAGain pgaGain: Int,
    @ECGDataSource dataSrc: Int,
    result: ((Int) -> Unit)?
)
```

Start the ECG measurement. You need to confirm whether the device you are using supports the ECG function from the device information.

- **@param sampleRate** Set the sampling rate for ECG measurement. The values are defined as follows:
  - lib.linktop.nexring.api.SAMPLE_RATE_500HZ;
  - lib.linktop.nexring.api.SAMPLE_RATE_512HZ;
- **@param pgaGain** he PGA gain of the ECG signal. The values are defined as follows:
  - lib.linktop.nexring.api.PGA_GAIN_1VV;
  - lib.linktop.nexring.api.PGA_GAIN_2VV;
  - lib.linktop.nexring.api.PGA_GAIN_4VV;
  - lib.linktop.nexring.api.PGA_GAIN_8VV;
  - lib.linktop.nexring.api.PGA_GAIN_16VV;
    > If you do not understand this parameter, use the default value of PGA_GAIN_4VV.
- **@param dataSrc** ECG data source output from device when measurement. The values are defined as follows:

  - `lib.linktop.nexring.api.DATA_SRC_RAW` Indicates that after starting the ECG measurement, the APP will only receive the raw data;
  - `lib.linktop.nexring.api.DATA_SRC_FILTERED_WITH_RESULT` Indicates that after starting the ECG measurement, the APP will receive the filtered data and ECGResult object; If you are not satisfied with the filtered data output by the device when selecting this option you can choose the next option.
  - `lib.linktop.nexring.api.DATA_SRC_RAW_WITH_RESULT` Indicates that after starting the ECG measurement, the APP will receive the raw data and ECGResult object. For this option, you can use the ECG algorithm library in the Demo project to perform filtering. Please refer to the relevant demo code, the path is `[.../demo/linktop/nexring/ui/health/ECGViewModel.kt]`.

- **@param result** Callback of command result, of type Int, where 0 indicates success.

```kotlin
fun endECG(result: ((Int) -> Unit)?)
```

End ECG measurement.

- **@param result** Callback of command result, of type Int, where 0 indicates success.

**About ECG measurement:**

1.  The results calculated by the ECG algorithm, the longer the measurement time, the more accurate the result data. Under normal circumstances, you should ensure that the user measures for at least 30 seconds; if you want to obtain results such as activeCal or BMR, measure for at least 60 seconds.
2.  The Demo project provides the ECG drawing widget and how to generate an ECG report (in PDF form). For details, please refer to the Demo project code. You can use it directly, or change it according to your needs.

---

```kotlin
fun startReceivePPGData(
    @PPGLed led: Int,
    autoAdjustBrightness: Boolean,
    @PPGSps sps: Int,
    result: ((Int) -> Unit)?,
    sensorValues: ((Array<Int>) -> Unit)?,
    status: ((Pair<Boolean, Boolean>) -> Unit)?
)
```

Start receiving PPG data. This API merely initiates the PPG sensor on the device to measure and collect PPG data, and it provides some configuration parameters for developers to customize. This API will only callback with the raw PPG data and will not process the PPG data in any way. You can use this raw PPG data to analyze and derive the vital signs parameters you desire, such as Heart Rate, Blood Glucose Evaluation & Monitoring, etc.

- **@param led** The PPG sensor on the device side features three types of LEDs: green light, red light, and infrared light. This parameter controls which color LED to activate for measurement. The values are defined as follows:

  - `lib.linktop.nexring.api.PPG_LED_GREEN`
  - `lib.linktop.nexring.api.PPG_LED_RED`
  - `lib.linktop.nexring.api.DATA_SRC_INFRARED`

- **@param autoAdjustBrightness** Whether to enable automatic brightness adjustment when the sensor is working.
- **@param sps** The data sampling rate of the sensor when it is working (unit: Hz) has the following options:
  - `lib.linktop.nexring.api.PPG_SPS_25`
  - `lib.linktop.nexring.api.PPG_SPS_50`
  - `lib.linktop.nexring.api.PPG_SPS_100`
  - `lib.linktop.nexring.api.PPG_SPS_200`.
- **@param result** Callback of command result, of type Int, where 0 indicates success.
- **@param sensorValues** Callback of the collection of PPG data collected by the sensor. The device packages and sends five PPG data points at a time, so each array here represents a received Bluetooth data packet.
- **@param status** Callback of the sensor's working status. There are two statuses, where the parameter first indicates whether it is being worn, and the parameter second indicates whether it is currently adjusting the brightness. If the ring is detected as not being worn during measurement, no PPG data will be reported. If the sensor is detected to be adjusting its brightness during measurement, it indicates that the PPG signal at this time may be quite noisy—frequent hand movements may trigger the sensor to constantly adjust its brightness. Therefore, when measuring PPG, the hand wearing the ring should remain still.

```kotlin
fun endReceivePPGData(result: ((Int) -> Unit)?)
```

End receiving PPG data.

- **@param result** Callback of command result, of type Int, where 0 indicates success.

```kotlin
fun startReceivePPGDataForBGEM(
    autoAdjustBrightness: Boolean,
    result: ((Int) -> Unit)?,
    sensorValues: ((Array<Int>) -> Unit)?,
    status: ((Pair<Boolean, Boolean>) -> Unit)?
)
```

Start receiving PPG data specifically optimized for BGEM (Blood Glucose Evaluation & Monitoring). This API is designed to collect green light PPG data at 100Hz sampling rate, which is required for BGEM analysis. This function automatically configures the sensor for BGEM requirements.

- **@param autoAdjustBrightness** Whether to enable automatic brightness adjustment when the sensor is working.
- **@param result** Callback of command result, of type Int, where 0 indicates success.
- **@param sensorValues** Callback of the collection of PPG data collected by the sensor. The device packages and sends PPG data points optimized for BGEM analysis.
- **@param status** Callback of the sensor's working status. There are two statuses, where the parameter first indicates whether it is being worn, and the parameter second indicates whether it is currently adjusting the brightness.

> **Note**: This API is specifically designed for BGEM functionality and is only supported on SR23 and SR28 ring models. The PPG data collected using this API should be uploaded to the BGEM server for blood glucose analysis.

```kotlin
fun endReceivePPGDataForBGEM(result: ((Int) -> Unit)?)
```

End receiving PPG data for BGEM.

- **@param result** Callback of command result, of type Int, where 0 indicates success.

---

## 2.5 Interface SecurityApi

In general, the device does not enable OEM authentication by default unless requested by the customer. If you need to enable OEM authentication, please contact us for customization.

For OEM authentication:

1. The customization client defines an OEM manufacturer name.
2. Prior to product shipment, we encrypt and write this OEM name combined with the device SN into the device, then enable OEM authentication.
3. Developers need to:

   - Add a `string-array` named `oem_array` in `res/values/configs.xml` of your app module
   - Include their OEM manufacturer name in this array

4. For point 3, please see the configuration in the corresponding path of the Demo project.

If OEM authentication is enabled on the device, developers must authenticate the device after completing the Bluetooth GATT connection and registering the ring service. Only after OEM authentication is successfully passed can other functional commands be executed; otherwise, the device will not respond.

```kotlin
fun checkOemAuthenticationStatus(result: ((Boolean) -> Unit)?)
```

Check whether OEM authentication is enabled on the device side.

- **@param result** Get command result callback, Boolean type, true means that the device has OEM authentication enabled, otherwise it is disabled.

> **Note:** If the device has enabled OEM authentication, you need to call the API authenticateOem() to carry out the OEM authentication process, otherwise, even if you connect the device, you still cannot use the device function. In addition, your project needs to integrate the oemAuth library. For details, please refer to the use of the Demo project. Of course, if OEM authentication is disabled, you can ignore the above process.

```kotlin
fun authenticateOem(result: ((Int) -> Unit)?)
```

When the OEM authentication of the device is enabled, call this API for OEM authentication, and the device can be used only after the authentication is passed.

- **@param result** The result of the OEM authentication. The values are defined as follows:

  - `lib.linktop.nexring.api.OEM_AUTHENTICATION_FAILED_FOR_CHECK_R2`
  - `lib.linktop.nexring.api.OEM_AUTHENTICATION_FAILED_FOR_DECRYPT`
  - `lib.linktop.nexring.api.OEM_AUTHENTICATION_FAILED_FOR_SN_NULL`
  - `lib.linktop.nexring.api.OEM_AUTHENTICATION_FAILED_START`
  - `lib.linktop.nexring.api.OEM_AUTHENTICATION_FAILED_SUCCESS`

---

## 2.6 Interface SettingsApi

```kotlin
fun timestanpSync(timestamp: Long, result: ((Int) -> Unit)?)
```

Synchronize the current timestamp of the phone to the device.

- **@param timestamp** Long type, timestamp in milliseconds.
- **@param result** Set command result callback, Int type, 0 means success.

> **Note:** Every time the APP and the device successfully establish a BLE GATT connection, it needs to actively synchronize the current time with the device. For details, please refer to the usage in the Demo APP project. If there is a need to synchronize the time in other situations other than the establishment of the BLE GATT connection, you can call this API again.

```kotlin
fun getHealthMeasurementDuration(result: ((Int) -> Unit)?)
```

Get the measurement duration of the automatic timing measurement set on the device, and the measured values include heart rate & temperature.

- **@param result** Int type, measurement duration in seconds.

```kotlin
fun setHealthMeasurementDuration(duration: Long, result: ((Int) -> Unit)?)
```

Set the measurement duration of automatic timing measurement to the device, and the measured values include heart rate & temperature.

- **@param duration** Int type, measurement duration in seconds. Range is 10 \~ 180.
- **@param result** Set command result callback, Int type, 0 means success.

```kotlin
fun getPPGParams(result: ((Pair\<Boolean, Int>) -> Unit)?)
```

Get PPG configuration parameters.

- **@param result** Callback a Pair type object result.

- Parameter first of Pair is Boolean type. It means whether to enable the output of PPG raw data.
- Parameter second of Pair is Int type. It means the signal sampling rate code of PPG, and the mapping is as follows:

  - `1`: 50sps
  - `2`: 100sps
  - `3`: 200sps
  - `4`: 400sps

```kotlin
fun setPPGParams(outputRawData: Boolean, samplingRateCode\:Int, result: ((Int) -> Unit)?)
```

Set PPG configuration parameters.

- **@param outputRawData** Boolean type. It means whether to enable the ring to output PPG raw data. This function is only valid when performing green light PPG measurement (only heart rate measurement). When the ring is enabled to output PPG raw data, it will output PPG raw data through the function `onOutputRawData(raw: Int)` of interface `OnPPGReadingsListener` when performing green light PPG measurement.
- **@param samplingRateCode** Int type. The signal sampling rate code of PPG, and the mapping is as follows:

  - `1`: 50sps
  - `2`: 100sps
  - `3`: 200sps
  - `4`: 400sps

```kotlin
fun getSpOMeasurementParam(result: ((Pair<Boolean, Int>) -> Unit)?)
```

Get the parameters for automatic measurement of blood oxygen saturation on the device side.

- **@param result** Int type. The signal sampling rate code of PPG, and the mapping is as follows:
- Callback a Pair type object result.
- Parameter first of Pair is Boolean type. It means whether this function is enabled.
- Parameter second of Pair is Int type. It means the time interval of automatic measurement when this function is turned on. The unit is minutes.

```kotlin
fun setSpOMeasurementParam(on: Boolean, interval: Int, result:((Int) -> Unit)?)
```

Set the measurement duration of automatic timing measurement to the device, and the measured
values include heart rate & temperature.

- **@param on** Boolean type, true means to enable this function.
- **@param interval** Int type, The time interval for automatic measurement, unit is minutes,
  Range: 5 <= interval <= 360
- **@param result** Set command result callback, Int type, 0 means success.

---

## 2.7 Interface SleepApi

> **V1.4.0 Note**: Advanced sleep analysis features now require the external SleepStaging.jar library for enhanced sleep stage classification algorithms. Ensure this library is properly integrated in your project dependencies for optimal sleep data analysis.

```kotlin
fun getDayCount(btMac: String, result: ((Int) -> Unit)?)
```

Get the total number of days since the first day with historical data.

- **@param btMac** String type, the Bluetooth address of the corresponding device.
- **@param result** Callback days count value, Int type.;

```kotlin
fun setOnSleepDataLoadListener(listener: OnSleepDataLoadListener?)
```

Set up a listener type of `OnSleepDataLoadListener`.

- **@param btMac** String type, the Bluetooth address of the corresponding device.
- **@param listener** For details, see 2.9.;

```kotlin
fun syncDataFromDev()
```

Sync history data from device. You need to make sure that the device's Bluetooth is connected when calling this API. If called while connected, you will get a response via `OnSleepDataLoadListener`; otherwise there will be no response.;

```kotlin
fun getRhr(btMac: String, calendar: Calendar, result: ((Int?) -> Unit)?)
```

Get resting heart rate by date.

- **@param btMac** String type, the Bluetooth address of the corresponding device.
- **@param calendar** Date of `Calendar` type.
- **@param result** Callback an Int type result; if result is `null`, there is no data for this date.;

```kotlin
fun getRhrII(btMac: String, calendar: Calendar, result: ((Int?) -> Unit)?)
```

Get resting heart rate by date.
This function returns the average heart rate of the longest period of sleep among all long sleeps (excluding naps) on the day, as the resting heart rate of the day. If there are only naps or no sleep during the day, returns `null`.

- **@param btMac** String type, the Bluetooth address of the corresponding device.
- **@param calendar** Date of `Calendar` type.
- **@param result** Callback an Int type result; if result is `null`, there is no data for this date.;

```kotlin
fun getTotalSteps(btMac: String, calendar: Calendar, result: ((Int?) -> Unit)?)
```

Get total steps by date.

- **@param btMac** String type, the Bluetooth address of the corresponding device.
- **@param calendar** Date of `Calendar` type.
- **@param result** Callback an Int type result; if result is `null`, there is no data for this date.;

```kotlin
fun getFigerTemperatureList(
    btMac: String,
    startTs: Long,
    endTs: Long,
    result: ((Pair<Statistics, DoubleData>>?) -> Unit)?
)
```

Get a list of finger temperature fluctuation values during sleep.

- **@param btMac** String type, the Bluetooth address of the corresponding device.
- **@param startTs** Start timestamp of a sleep, Long type.
- **@param endTs** End timestamp of a sleep, Long type.
- **@param result** Callback a `Pair` where:

  - Parameter first of Pair is `Statistics` (see 2.12.8).
  - Parameter second of Pair is `DoubleData` type (see 2.12.7).

```kotlin
fun getHrList(
    btMac: String,
    startTs: Long,
    endTs: Long,
    result: ((Pair<Statistics, List<IntData>>?) -> Unit)?
)
```

Get a list of heart rate values during sleep.

- **@param btMac** String type, the Bluetooth address of the corresponding device.
- **@param startTs** Start timestamp of a sleep, Long type.
- **@param endTs** End timestamp of a sleep, Long type.
- **@param result** Callback a `Pair` where:

  - Parameter first of Pair is `Statistics` (see 2.12.8).
  - Parameter second of Pair is `IntData` type. (see 2.12.6).

```kotlin
fun getHrvList(
    btMac: String,
    startTs: Long,
    endTs: Long,
    result: ((Pair<Statistics, List<IntData>>?) -> Unit)?
)
```

Get a list of HRV values during sleep.

- **@param btMac** String type, the Bluetooth address of the corresponding device.
- **@param startTs** Start timestamp of a sleep, Long type.
- **@param endTs** End timestamp of a sleep, Long type.
- **@param result** Callback a `Pair` type object result.:

  - Parameter first of Pair is `Statistics` type (see 2.12.8).
  - Parameter second of Pair is `IntData` type. (see 2.12.6).

```kotlin
fun getSleepDataByDate(
    btMac: String,
    calendar: Calendar,
    result: ((ArrayList<SleepData>?) -> Unit)?
)
```

Get a list of sleep data by date.

- **@param btMac** String type, the Bluetooth address of the corresponding device.
- **@param calendar** `Calendar` type.
- **@param result** Callback an `ArrayList<SleepData>` (see 2.12.3).

```kotlin
fun getWorkoutData(
    btMac: String,
    startTs: Long,
    endTs: Long,
    result: ((Pair<Statistics, List<WorkoutData>>?) -> Unit)?
)
```

Get a list of workout data from `startTs` to `endTs`.

- **@param btMac** String type, the Bluetooth address of the corresponding device.
- **@param startTs** Start timestamp of a workout, Long type.
- **@param endTs** End timestamp of a workout, Long type.
- **@param result** Callback a `Pair` type object result.

  - Parameter first of Pair is `Statistics` (see 2.12.8).
  - Parameter second of Pair is `WorkoutData` type (see 2.12.11).

```kotlin
fun getStepsList(
    btMac: String,
    startTs: Long,
    endTs: Long,
    result: ((List<IntData>?) -> Unit)?
)
```

Get a list of steps values from `startTs` to `endTs`.

- **@param btMac** String type, the Bluetooth address of the corresponding device.
- **@param startTs** Start timestamp, Long type.
- **@param endTs** End timestamp, Long type.
- **@param result** Callback a `List<IntData>` (see 2.12.6).

```kotlin
fun getRRList(
    btMac: String,
    startTs: Long,
    endTs: Long,
    result: ((List<IntData>?) -> Unit)?
)
```

Get a list of RR (respiratory rate) values from `startTs` to `endTs`.

- **@param btMac** String type, the Bluetooth address of the corresponding device.
- **@param startTs** Start timestamp, Long type.
- **@param endTs** End timestamp, Long type.
- **@param result** Callback a `List<IntData>` (see 2.12.6).

```kotlin
fun getSpo2List(
    btMac: String,
    startTs: Long,
    endTs: Long,
    result: ((List<IntData>?) -> Unit)?
)
```

Get a list of SpO₂ (blood oxygen saturation) values from `startTs` to `endTs`.

- **@param btMac** String type, the Bluetooth address of the corresponding device.
- **@param startTs** Start timestamp, Long type.
- **@param endTs** End timestamp, Long type.
- **@param result** Callback a `List<IntData>` (see 2.12.6).

```kotlin
fun getHistoryBatteryLevelList(btMac: String, startTs: Long, endTs:Long, result: ((List<IntData>?) -> Unit)?)
```

Get a list of historical battery level list. You can use this API to obtain the device's battery level
change curve over a period of time.

- **@param btMac** String type, the Bluetooth address of the corresponding device.
- **@param startTs** Start timestamp, Long type.
- **@param endTs** End timestamp, Long type.
- **@param result** Callback a `List<IntData>` (see 2.12.6).

```kotlin
var minHr: Int
```

Configure the minimum heart rate value that can be queried. Configured after the SDK is initialized. Default is 50.

```kotlin
fun getHistoricalList(btMac: String, startTs: Long, endTs: Long,queryAll: Boolean): List<Historical>?
```

Query all historical data stored in the SDK database where timestamp between startTs and endTs. If you want to query all the data in the entire table, just set the value of startTs to infinitely small and the value of endTs to infinitely large. For example, startTs = 0 to infinitely small and the value of endTs to infinitely large. For example, startTs = 0, endTs = Long.MAX_VALUE.

- **@param btMac** String type, the Bluetooth address of the corresponding device.
- **@param startTs** Start timestamp, Long type.
- **@param endTs** End timestamp, Long type.
- **@param queryAll** Query all data or not. If true, it queries and returns all historical data, including data marked as "not worn" or "charging." Otherwise, it only returns historical data marked as "worn."
- **@return** Return a List<Historical> type object result. (see 2.12.13)

---

## 2.8 Interface UpgradeApi

> **IMPORTANT!!!** Please select the correct firmware to upgrade. Please read the charging mode of the device information first:
>
> - The charging mode is **wireless charging**, please select the OTA firmware update with the firmware name **SR09W**.
> - The charging mode is **NFC charging**, please select the OTA firmware update with firmware name **SR09N**.
>   If you choose the wrong OTA firmware upgrade, the device will not function properly.

```kotlin
fun upgrade(filePath: String?, fileStreamUri: Uri?, result: ((UpgradeResult) -> Unit)?)
```

Start upgrading a Bluetooth device firmware.

- **@param filePath** Ring firmware file path. If the file is stored in the app’s internal storage. This parameter can be null.
- **@param fileStreamUri** Ring firmware file stream URI. If the file is stored in external storage, such as SD card, you need to use the file manager APP to load the URI of the file. This parameter can be null.
- **@param result** Callback of upgrading command result. For details, see **2.12.9**.

```kotlin
fun reboot()
```

When the device calls back the result of `lib.linktop.nexring.api.UPGRADE_STATE_SUCCESS`, please call this API to complete the device firmware upgrade.

### How to get the latest firmware file?

There are two ways:

1. We provide you with the latest firmware file.
2. Check for updates and download the latest firmware file directly from our server;
   First way: transfer the firmware file to the SD card of your phone, open it via the File Manager app, load it into your APP, and call `upgrade(...)` to complete the upgrade. Or place it in your APP’s internal storage and call `upgrade(...)`.

Second way:

1.  Call `deviceApi().getDeviceInfo{…}` to get the `cat` and `firmwareVersion` fields from `DeviceInfo`. See 2.12.2 for details.
2.  Use HTTPS GET method to request the server API `https://linktop.ltd/ota/f/${cat}`.
    Respond: If a 404/500 error code is returned, the cat parameter may be incorrect. Otherwise you will get a JSON content like this:

```json
{
  "ver": "0.1.8",
  "desc": "V0.1.8",
  "sign": "bb794b6dc3a7344de798e801e9947597",
  "uri": "http://linktop.ltd:9037/ota/7d4edf7766",
  "size": 37056
}
```

- Please parse this JSON content to get all parameters.

3. Compare the firmware version. If the ver obtained by JSON parsing is the same as the device firmwareVersion, there is no need to upgrade your device’s firmware. Otherwise, please continue to next.
4. Read the file size and MD5 value of the downloaded firmware file, and compare them with size and sign. If both values match, it means that the firmware file you downloaded is complete and not damaged
   For more detailed usage process and code logic, please refer to the corresponding code of the
   Demo Project, path:
   `[…/app/src/main/java/demo/linktop/nexring/ui/ota]`

---

## 2.9 Interface OnSleepDataLoadListener

```kotlin
fun onOutputNewSleepData(sleepData: ArrayList<SleepData>?)
```

Callback when there is sleep data after synchronizing data from the device.

- **@param sleepData** A SleepData object. For detail, (see 2.12.3).

```kotlin
fun onSyncDataFromDevice(state: Int, progress: Int)
```

Callback when data is being synced from the device.

- **@param state** The state of sync data, Int type, defined as follow:

  - `lib.linktop.nexring.api.LOAD_DATA_STATE_START`
  - `lib.linktop.nexring.api.LOAD_DATA_STATE_PROGRESSING`
  - `lib.linktop.nexring.api.LOAD_DATA_STATE_COMPLETED`

- **@param progress** Progress of syncing data, Int type, ranging from `0` to `100`.

```kotlin
fun onSyncDataError(errorCode: Int)
```

Callback when there is an error in synchronizing historical data from the device.

- **@param errorCode** Int type error code, defined as follows:

  - `1`: command executed failed.
  - `2`: OEM certification failed when ring connected.
  - `3`: Ring is actively measuring.
  - `4`: Ring is in workout mode.
  - `5`: Ring is performing APP-initiated measurement.
  - `6`: Parameter error.

---

## 2.10 Interface OnPPGReadingsListener

```kotlin
fun onTakePPGReadingsStarted()
```

Callback when the APP is sent to take PPG readings command.

```kotlin
fun onTakePPGReadingsCanceled()
```

Callback when the APP is sent to cancel take PPG readings command.

```kotlin
fun onCallbackPPGReadings(@TakePPGReadingsState state: Int, spo2: Int?, heartRate: Int, hrv: Int)
```

Callback when any readings is reported

- **@param state** State of taking PPG readings, Int type, defined as follows:

  - `lib.linktop.sr.api.STATE_TAKE_READINGS_NOT_STARTED` Device is not turned on for PPG measurement
  - `lib.linktop.sr.api.STATE_TAKING_READINGS` device is measuring.
  - `lib.linktop.sr.api.STATE_TAKING_RADINGS_VALID` Readings is valid.

- **@param spo2** Blood oxygen reading. When using green light for PPG measurements (heart rate only), this parameter is null.
- **@param heartRate** Heart rate reading.
- **@param hrv** HRV reading.

> **Note:** Regarding the three state values contained in `@lib.linktop.sr.api.TakePPGReadingsState`, if it is called by JAVA code, it should be like this, for example:

```java
lib.linktop.sr.api.TakePPGReadingsStateKt.STATE_TAKING_RADINGS_VALID
```

```kotlin
fun onOutputRawData(raw: Int)
```

Callback when the ring can output PPG raw data.
For how to enable the ring to output PPG raw data, please see `setPPGParams(…)` & `getPPGParams(…)` in **SettingsApi** for details.

- **@param raw** Int type, value of PPG raw data.

```kotlin
fun onOutputRawData(ir: Int, red: Int)
```

Callback when the ring can output PPG raw data. This callback only outputs the raw data of infrared and red light when measuring Blood Oxygen.
For how to enable the ring to output PPG raw data, please see `setPPGParams(…)` & `getPPGParams(…)` in **SettingsApi** for details.

- **@param ir** Int type, value of PPG infrared raw data.
- **@param red** Int type, value of PPG red light raw data.

```kotlin
fun onTakePPGReadingsError(errorCode: Int)
```

Callback when Ring take PPG readings but responds with an error code.

- **@param errorCode** Int type error code, defined as follows:
  - `1`: command executed failed.
  - `2`: OEM certification failed when ring connected.
  - `3`: Ring is actively measuring.
  - `4`: Ring is in workout mode.
  - `5`: Ring is performing APP-initiated measurement.
  - `6`: Parameter error.

---

## 2.11 Interface OnECGMeasurementListener

```kotlin
fun onReceivedECGData(data: Int)
```

Callback the ECG signal data received from the device.

- **@param data** Int type ECG signal data. Regarding whether filtered data or raw data is output, please see the relevant parameter description of API `startECG(...)` in HealthApi.;

> **NOTE:** This output signal data cannot be directly used in the ECG drawing widget. You need to convert it through the API `toECGVoltage(...)`. For details, see the usage of this API, and refer to the related ECG drawing widget in the Demo Project.;

```kotlin
fun onReceivedECGResult(result: ECGResult)
```

Callback some result parameters calculated by the built-in ECG algorithm on the device.

- **@param result** ECGResult type object result. For details, please see 2.12.12.;

```kotlin
fun onReceivedECGLeadStatus(isLeadON: Boolean)
```

Callback when lead status changed.

- **@param isLeadON** If `true`, it means that your other finger touches the ring and forms a circuit with the finger wearing the ring, and the ECG can be measured normally.;

Due to the ECG electrode definition of the device structure, under normal circumstances, the users need to wear the ring on the right finger to get a correct ECG signal waveform. But we should not restrict users’ wearing habits because of this. It has been confirmed that even if the user wears the ring on the left finger, the ECG module of the ring will still work normally, but the signal waveform obtained will be reversed compared to when worn on the right finger. Therefore, when the user wears the ring on the left finger and wants to get a correct ECG signal waveform, the developer should multiply the obtained ECG signal value by -1 before displaying it on the widget.

> **NOTE:** We cannot detect whether the user wears the ring on the left finger or the right finger, nor can we detect whether the ECG is reversed. _\[Wearing Habit]_ is just an objective setting behavior. For example: if the user sets the wearing habit to the left finger and wears it on the right finger intentionally or unintentionally during measurement, although the signal reported by the ring is correct, the user still sees a reversed ECG. There is nothing we can do about this situation. The APP can only try its best to guide users to perform ECG measurements on fingers that conform to _\[Wearing Habit]_.;

For the above details, please refer to the approach in the Demo App project, path:

```
…/app/src/main/java/demo/linktop/nexring/ui/health/ECGViewModel.kt
```

In addition, if the fingers of the user's wearing hand are close together during measurement, and the fingers of the other hand have not yet touched the ring, the device may misjudge it as _\[Lead ON]_.;

---

## 2.12 Data Class

### 2.12.1 Battery Information

```kotlin
data class BatteryInfo constructor(val voltage: Int?, val level: Int, val state: Int)
```

- **@param voltage** Battery voltage, in mV.
- **@param level** Battery level, ranging from `0` to `100`.
- **@param state** State of the device battery. Int type, defined as follow:

  - `lib.linktop.nexring.api.BATTERY_STATE_DISCHARGING`
  - `lib.linktop.nexring.api.BATTERY_STATE_CHARGING`

---

### 2.12.2 Device Information

```kotlin
data class DeviceInfo constructor(
    val productColor: Int,
    val productSize: Int,
    val productModel: Byte?,
    val bluetoothAddress: String,
    val firmwareVersion: String,
    val chargingMode: Int,
    val generation: Int?,
    val cat: String?,
    val supportWorkoutMode: Boolean,
    val supportECGFunc: Boolean
)
```

- **@param productColor** Color of the product. Int type, defined as follow:

  - `lib.linktop.nexring.api.PRODUCT_COLOR_DEEP_BLACK;`
  - `lib.linktop.nexring.api.PRODUCT_COLOR_SILVER;`
  - `lib.linktop.nexring.api.PRODUCT_COLOR_GOLDEN;`
  - `lib.linktop.nexring.api.PRODUCT_COLOR_ROSE_GOLD;`
  - `lib.linktop.nexring.api.PRODUCT_COLOR_GOLD_SILVER_MIXED;`
  - `lib.linktop.nexring.api.PRODUCT_COLOR_PURPLE_SILVER_MIXED;`
  - `lib.linktop.nexring.api.PRODUCT_COLOR_ROSE_GOLD_SILVER_MIXED;`;

- **@param productSize** Size of the product. Int type, ranging from 6 to 13.;

- **@param productModel** Product model of the device, Byte type. Null means the device firmware version does not support outputting this parameter.The definition is as follows:

  - `lib.linktop.nexring.api.PRODUCT_MODEL_SR03;`
  - `lib.linktop.nexring.api.PRODUCT_MODEL_SR09W;`
  - `lib.linktop.nexring.api.PRODUCT_MODEL_SR09N;`
  - `lib.linktop.nexring.api.PRODUCT_MODEL_SR01A;`
  - `lib.linktop.nexring.api.PRODUCT_MODEL_SR23;`
  - `lib.linktop.nexring.api.PRODUCT_MODEL_SR26;`
  - `lib.linktop.nexring.api.PRODUCT_MODEL_SR28;`
  - `lib.linktop.nexring.api.PRODUCT_MODEL_SR28C;`;

- **@param bluetoothAddress** Bluetooth address of the device.;

- **@param firmwareVersion** Firmware version of the device.;

- **@param chargingMode** Charging type of the device. Int type, defined as follow:

  - `lib.linktop.nexring.api.CHARGINT_MODE_UNKNOWN;`
  - `lib.linktop.nexring.api.CHARGINT_MODE_MAGENTIC;`
  - `lib.linktop.nexring.api.CHARGINT_MODE_WIRELESS;`
  - `lib.linktop.nexring.api.CHARGINT_MODE_NFC;`;

- **@param generation** Generation of the product. Int type. If it is null, the product of this generation does not have this value.;

- **@param cat** Request parameter required to check for new firmware from the server. Please see 2.8 for details.
  If the parameter is null, the possible causes are:

> The current SDK version lacks the cat parameter mapping for this product model. Please contact our technical support to update your SDK.
> The product model temporarily doesn’t support OTA firmware updates. Currently, model SR28C is confirmed to fall under this case.;

- **@param supportWorkoutMode** Whether the device supports Workout Mode.;

- **@param supportECGFunc** Whether the device supports ECG function.;

---

### 2.12.3 Sleep Data

```kotlin
data class SleepData constructor(
  val startTs: Long,
  val endTs: Long,
  val btMac: String,
  val duration: Long,
  val efficiency: Double,
  val hr: Double,
  val hrv: Double,
  val rr: Double,
  val spo2: Double?,
  val hrDip: Double,
  val sleepStages: List<SleepStage>,
  val sleepStates: Array<SleepState>,
  val isNap: Boolean
)
```

- **@param startTs** Timestamp of sleep start, Long type.
- **@param endTs** Timestamp of sleep end, Long type.
- **@param btMac** String type, The Bluetooth address of the corresponding device.
- **@param duration** Duration of sleep.
- **@param efficiency** Efficiency of sleep, Double type.
- **@param hr** Average heart rate during sleep, Double type.
- **@param hrv** Average HRV during sleep, Double type.
- **@param rr** Average respiration rate during sleep, Double type.
- **@param spo2** Average blood oxygen saturation during sleep, Double type.
- **@param hrDip** Heart rate dip percentage during sleep, Double type.
- **@param sleepStages** List of sleep stages. For SleepStage, see **2.12.4**.
- **@param sleepStates** Array of sleep state. A complete sleep contains four sleep states, so the length of the array must be `4`. The index of the array indicates the sleep state. For SleepStates, see **2.12.5**.
- **@param isNap** Boolean type. Whether the sleep data is a nap.

---

### 2.12.4 Sleep Stage

```kotlin
data class SleepStage constructor(val startT: Float, val endT: Float, val state: Int)
```

- **@param startT** Start time of a sleep stage in a sleep cycle.
- **@param endT** End time of the sleep stage.
- **@param state** Sleep state of the sleep stage, Int type, defined as follow:

  - `lib.linktop.nexring.api.SLEEP_STATE_WAKE`
  - `lib.linktop.nexring.api.SLEEP_STATE_REM`
  - `lib.linktop.nexring.api.SLEEP_STATE_LIGHT`
  - `lib.linktop.nexring.api.SLEEP_STATE_DEEP`
  - `lib.linktop.nexring.api.SLEEP_STATE_NAP`

**Q:** Why are the parameters startT and endT of type Float?
**A:** Here, the time is represented by a float type value, the integer part represents the hour of day, and the fractional part represents the minute (range x.00 \~ x.59). Take 0:00 of the day on which the sleep end time falls as the baseline. Take today as an example:

- 00:12 today ⇒ 0.12
- 23:50 last night ⇒ -0.10

---

### 2.12.5 Sleep State

```kotlin
data class SleepState constructor(val duration: Long, val percent: Float)
```

A set of parameters corresponding to the sleep state, including duration and percent. Construct an array of type SleepState where the index of the array represents the sleep state:

- `lib.linktop.nexring.api.SLEEP_STATE_WAKE` (0)
- `lib.linktop.nexring.api.SLEEP_STATE_REM` (1)
- `lib.linktop.nexring.api.SLEEP_STATE_LIGHT` (2)
- `lib.linktop.nexring.api.SLEEP_STATE_DEEP` (3)
- `lib.linktop.nexring.api.SLEEP_STATE_NAP` (4)
- **@param duration** Total duration of a sleep state.
- **@param percent** Total duration of a sleep state as a percentage of the total sleep duration.

---

### 2.12.6 Int Data

```kotlin
data class IntData constructor(val ts: Long, val value: Int)
```

Represents an Int type of data.

- **@param ts** Timestamp at which the data was recorded.
- **@param value** Value of the data.

---

### 2.12.7 Double Data

```kotlin
data class DoubleData constructor(val ts: Long, val value: Double)
```

Represents a Double type of data.

- **@param ts** Timestamp at which the data was recorded.
- **@param value** Value of the data.

---

### 2.12.8 Statistics Data

```kotlin
data class Statistics constructor(val avg: Double, val max: Double, val min: Double)
```

Statistics of a data, including maximum, minimum, and average values.

- **@param avg** Average of the data.
- **@param max** Maximum of the data.
- **@param min** Minimum of the data.

---

### 2.12.9 Upgrade Result

```kotlin
data class UpgradeResult constructor(val state: Int, val progress: Int)
```

- **@param state** Int type, the state of the upgrade. Defined as follows:

  - `lib.linktop.nexring.api.UPGRADE_STATE_STARTED`
  - `lib.linktop.nexring.api.UPGRADE_STATE_PROGRESSING`
  - `lib.linktop.nexring.api.UPGRADE_STATE_SUCCESS`
  - `lib.linktop.nexring.api.UPGRADE_STATE_ERROR`

- **@param value** Upgrade value. Depending on the state parameter, the value parameter has a different meaning. when the state is `UPGRADE_STATE_PROGRESSING,` value is progress, ranging from 0 to 100;
  When state is `UPGRADE_STATE_ERROR`, value defined as follows:
  - `lib.linktop.nexring.UPGRADE_ERROR_FORCE_EXIT_OF_UPGRADE_SERVICE`
  - `lib.linktop.nexring.api.UPGRADE_ERROR_PATH_DATA_CRC_MISMATCH`
  - `lib.linktop.nexring.api.UPGRADE_ERROR_PATH_LENGTH_MISMATCH`
  - `lib.linktop.nexring.api.UPGRADE_ERROR_EXTERNAL_MEMORY_ERROR`
  - `lib.linktop.nexring.api.UPGRADE_ERROR_INTERNAL_MEMORY_ERROR`
  - `lib.linktop.nexring.api.UPGRADE_ERROR_INVALID_MEMORY_DEVICE`
  - `lib.linktop.nexring.api.UPGRADE_ERROR_APPLICATION_ERROR`
  - `lib.linktop.nexring.api.UPGRADE_ERROR_INVALID_IMAGE_BANK`
  - `lib.linktop.nexring.api.UPGRADE_ERROR_INVALID_IMAGE_HEADER`
  - `lib.linktop.nexring.api.UPGRADE_ERROR_INVALID_IMAGE_SIZE`
  - `lib.linktop.nexring.api.UPGRADE_ERROR_INVALID_PRODUCT_HEADER`
  - `lib.linktop.nexring.api.UPGRADE_ERROR_SAME_IMAGE`
  - `lib.linktop.nexring.api.UPGRADE_ERROR_READ_EXTERNAL_MEMORY_DEVICE_FAILED`
  - `lib.linktop.nexring.api.UPGRADE_ERROR_COMMUNICATION`
  - `lib.linktop.nexring.api.UPGRADE_ERROR_SERVICE_NOT_FOUND`

---

### 2.12.10 Scan Record Info

```kotlin
data class ScanRecordInfo(
    val cid: String?,
    val color: Int,
    val size: Int,
    val batteryState: Int?,
    val batteryLevel: Int?,
    val generation: Int?,
    val manufacturer: ByteArray?,
    val sn: String?
)
```

When the Bluetooth is scanning, you can get the device value from the scan record bytes.;

- **@param cid** Company ID. If it is null, it means that the device does not support this parameter.;
- **@param color** Color of the product. Int type, defined as follow:

  - `lib.linktop.nexring.api.PRODUCT_COLOR_DEEP_BLACK`
  - `lib.linktop.nexring.api.PRODUCT_COLOR_SLIVER`
  - `lib.linktop.nexring.api.PRODUCT_COLOR_GOLDEN`
  - `lib.linktop.nexring.api.PRODUCT_COLOR_ROSE_GOLD`
  - `lib.linktop.nexring.api.PRODUCT_COLOR_GOLD_SILVER_MIXED`
  - `lib.linktop.nexring.api.PRODUCT_COLOR_PURPLE_SILVER_MIXED`
  - `lib.linktop.nexring.api.PRODUCT_COLOR_ROSE_GOLD_SILVER_MIXED`;

- **@param size** Size of the product. Int type, ranging from 6 to 13.;
- **@param batteryState** The battery level, ranging from 0 to 100. If it is null, it means that the product of this generation does not have this value.;
- **@param batteryLevel** The state of the device battery. Int type, defined as follow:

  - `lib.linktop.nexring.api.BATTERY_STATE_DISCHARGING`
  - `lib.linktop.nexring.api.BATTERY_STATE_CHARGING`
    If it is null, it means that the product of this generation does not have this value.;

- **@param generation** Generation of the product. Int type. If it is null, it means that the product of this generation does not have this value.;
- **@param manufacturer** Manufacturer logo. ByteArray type.;
- **@param sn** Serial number of the device. String type. If it is null, it means that this product type of the device does not support outputting this parameter in Bluetooth broadcast packets.;

```kotlin
fun ByteArray.parseScanRecord(): ScanRecordInfo
```

Return a `ScanRecordInfo` object parsed from the scan record bytes.;

### 2.12.11 Workout Data

```kotlin
data class WorkoutData constructor(val ts: Long,
            val hr: Int,
            val steps: Int)
```

When the Bluetooth is scanning, you can get the device value from the scan record bytes.

- **@param ts**
- **@param hr**
- **@param steps**

---

2.12.12 ECG Result

```kotlin
data class ECGResult(
   val hr: Int?,
   val avgHr: Int?,
   val arrhythmia: Int,
   val isLowAmpitude: Boolean,
   val isSignificantNoise: Boolean,
   val isUnstableSignal: Boolean,
   val isNotEnoughData: Boolean,
   val rmssd: Int?,
   val sdnn: Int?,
   val stress: Int?,
   val bmr: Int?,
   val activeCal: Int?,
   val signalQuality: Int,
   val isPresent: Boolean,
   val isAlive: Boolean
)
```

The parameters contained in this data class are the results calculated by the ECG algorithm built in on the device side.;

- **@param hr** Real-time heart rate value. Unit: Beats per Minute (BPM).;
- **@param avgHr** The average heart rate from the start of the measurement to the time the value is received. Unit: Beats per Minute (BPM).;
- **@param arrhythmia** Result of arrhythmia checking. Contains the following values:

  - `ARRHYTHMIA_CHECK_NO_RESULT`: checking incomplete, no results.
  - `ARRHYTHMIA_CHECK_SINUS_RHYTHM`: sinus rhythm detected, no abnormalities.
  - `ARRHYTHMIA_CHECK_UNREADABLE_REASONS`: signal abnormal—check Boolean flags.
  - `ARRHYTHMIA_CHECK_BRADYCARDIA`, `ARRHYTHMIA_CHECK_AFIB`, `ARRHYTHMIA_CHECK_TACHYCARDIA`, `ARRHYTHMIA_CHECK_INCONCLUSIVE`;

- **@param isLowAmpitude** `true` if ECG signal amplitude is low (clean contacts and retry).;
- **@param isSignificantNoise** `true` if ECG signal has significant noise (loose grip, retry).;
- **@param isUnstableSignal** `true` if ECG signal appears unstable (stay still and retry).;
- **@param isNotEnoughData** `true` if there is not enough data (follow recording guidelines and retry).;
- **@param rmssd** Root‑mean‑square of successive NN interval differences, ms.;
- **@param sdnn** Standard deviation of all NN intervals, ms.;
- **@param stress** Stress index (0–100); `null` means invalid. Levels: Recovery (0–24), Low (25–49), Medium (50–74), High (75–100).;
- **@param bmr** Basal Metabolic Rate (Kcal/min); requires ≥ 60 s measurement.;
- **@param activeCal** Active calories burned (Kcal/min); requires ≥ 60 s measurement.;
- **@param signalQuality** Signal quality (0–3):

  1. Not present,
  2. Present but too poor,
  3. Heartbeat determined but noisy,
  4. Clear for all algorithms.;

- **@param isPresent** `true` if user is connected to an ECG/EKG device.;
- **@param isAlive** `true` if a heartbeat is detected.;

---

### 2.12.13 Historical

```kotlin
data class Historical(
    var ts: Long,
    var date: String,
    var btMac: String,
    var motion: Int,
    var hr: Int,
    var rawHr: String,
    var hrv: Int,
    var spo2: Int,
    var steps: Int,
    var skinTc: Double,
    var rr: Int?,
    var workout: Int?,
    var uuid: Int,
    var batteryLevel: Int?,
    var batteryStatus: Int?,
    var worn: Int?
)
```

The data table structure where the historical data reported by the device is stored on the APP side.

- **@param ts** The timestamp when the data is saved on the device. Unit: milliseconds.
- **@param date** The date corresponding to the timestamp above, in the format `"yyyy-MM-dd'T'HH:mm:ssXXX"`.
- **@param btMac** The Bluetooth address of the device corresponding to the data.
- **@param motion** The motion value generated during the historical data storage interval.
- **@param hr** The valid average heart rate value measured during the historical data storage interval.
- **@param rawHr** This parameter is no longer valid and can be ignored.
- **@param hrv** The valid average HRV value measured during the historical data storage interval.
- **@param spo2** The valid SpO₂ value measured during the historical data storage interval (measured only at night).
- **@param steps** The total steps when the data is stored. The step value is reset to zero at 0:00 every day.
- **@param skinTc** The finger skin temperature measured during the data storage interval. Unit: Celsius.
- **@param rr** Respiration rate measured during the data storage interval.
- **@param workout** Marks whether the historical data is workout data (`1` = workout data; otherwise not).
- **@param uuid** The index of the data on the device side. It will wrap to 0 after reaching its maximum value (65536).
- **@param batteryLevel** The battery level when the data is stored. A null value indicates the device model may not support storing this parameter.
- **@param batteryStatus** The battery status when the data is stored (`1` = charging; `0` = discharging). Added since SDK version 1.3.6.
- **@param worn** Indicates whether the ring was worn when the data was stored (`1` = worn; `0` = not worn). Added since SDK version 1.3.6. A null value means data from older SDK versions.

---

## 2.13 Abstract class `NexRingBluetoothGattCallback`

```kotlin
    abstract class NexRingBluetoothGattCallback constructor(api: NexRingManagerApi) : BluetoothGattCallback()
```

This is an abstract class that extends `android.bluetooth.BluetoothGattCallback`. You must use this class to construct `BluetoothGattCallback` callbacks.
Refer to the implementation in the Demo project for practical usage.

---

## 2.14 Class `Utils`

```kotlin
fun ByteArray.matchFromAdvertisementData(): Boolean
```

Judging whether the device is NexRing by analyzing the broadcast packet of the scanned Bluetooth device.

- **@return** `true` means NexRing; `false` means not.;

```kotlin
@Deprecated("Use parseScanRecord() instead.",
    ReplaceWith("parseScanRecord()"),
    level = DeprecationLevel.WARNING
)
fun ByteArray.toColorSize(): Pair<Int, Int>
```

If the scanned device is NexRing, you can also get the color and size of the Ring from the scan record bytes.

- **@return** `Pair<Int, Int>` where the first element is the ring color and the second is the ring size:

  - Ring color defined as:

    - `lib.linktop.nexring.api.PRODUCT_COLOR_DEEP_BLACK`
    - `lib.linktop.nexring.api.PRODUCT_COLOR_SILVER`
    - `lib.linktop.nexring.api.PRODUCT_COLOR_GOLDEN`
    - `lib.linktop.nexring.api.PRODUCT_COLOR_ROSE_GOLD`
    - `lib.linktop.nexring.api.PRODUCT_COLOR_GOLD_SILVER_MIXED`
    - `lib.linktop.nexring.api.PRODUCT_COLOR_PURPLE_SILVER_MIXED`
    - `lib.linktop.nexring.api.PRODUCT_COLOR_ROSE_GOLD_SILVER_MIXED`

  - Ring size ranging from 6 to 13.

```kotlin
fun ByteArray.parseScanRecord(): ScanRecordInfo
```

If the scanned device is NexRing, parse the scan record bytes into a `ScanRecordInfo` object.

- **@return** A `ScanRecordInfo` instance (see 2.12.10) containing fields like company ID, color, size, battery level, serial number, etc. \`\`\`

---

## 3. Proguard Rules

```proguard
-dontwarn androidx.**

-keep, includedescriptorclasses class lib.linktop.** { *; }
-keep, includedescriptorclasses interface lib.linktop.** { *; }

-keep, includedescriptorclasses class com.linktop.** { *; }
-keep, includedescriptorclasses interface com.linktop.** { *; }

-keep, includedescriptorclasses class lib.nexvoo.** { *; }
-keep, includedescriptorclasses interface lib.nexvoo.** { *; }

-keep, includedescriptorclasses class net.sqlcipher.** { *; }
-keep, includedescriptorclasses interface net.sqlcipher.** { *; }

# V1.4.0 External Dependencies
-keep, includedescriptorclasses class com.ecgalgorithm.** { *; }
-keep, includedescriptorclasses interface com.ecgalgorithm.** { *; }
-keep, includedescriptorclasses class com.sleepstaging.** { *; }
-keep, includedescriptorclasses interface com.sleepstaging.** { *; }

# V1.4.0 BGEM functionality
-keep, includedescriptorclasses class com.bgem.** { *; }
-keep, includedescriptorclasses interface com.bgem.** { *; }
```

These rules ensure that necessary classes, interfaces, and third-party libraries (like SQLCipher) are retained and not obfuscated or removed during Proguard processing.

---

# 4. BGEM Service API Instruction

## 4.1 Function

Blood Glucose Evaluation & Monitoring (BGEM) technology is a non‑invasive blood glucose monitoring solution powered by AI algorithms. This is a cloud‑based technology. We use blood glucose ranges for diabetes risk assessment (also known as BGEM Range) and have developed AI models aimed at predicting an individual's blood glucose levels within a range that is reasonably close to the actual blood glucose levels. By conducting measurements over 3 days within a 7‑day period, an individual's diabetes risk level can be determined.
You need to measure PPG data for at least 5 minutes using the ring, and then upload the PPG data to the server in a specific format for analysis, and finally retrieve the analysis report. Due to the communication protocol limitations on the device side, currently only the SR23 and SR28 models of rings can output the PPG data required by BGEM: green light PPG data with a sampling rate of 100 Hz.

---

##4.2 Server API
**Url:** https://linktop.ltd/

### 4.2.1 Register

```http
POST /ppg/reg_psn
```

Register the user information associated with the device SN.

**Headers**

- **Content-Type**: application/x-www-form-urlencoded;

**Query Parameters**

- **sn** (string): device SN
- **age** (int): age
- **gender** (string): M/F (`M`→male, `F`→female)
- **weight** (int): weight, unit kg
- **height** (int): height, unit cm;

**Response: JSON**

- **state** (int): 0 = Success; 1 = Failed; 2 = Invalid SN (indicating that the device has not been registered on the server).
- **lease** (int): The valid lease timestamp, in Unix seconds; within this lease period, there is no need to call this interface again; if the SN is invalid, this value will be negative.
- **ltk** (string): Parameter for calling the PPG data upload API.;

---

### 4.2.2 Upload PPG data

```http
POST /ppg/new_smp?ltk={ltk}
```

Upload PPG data. The number of **ppgData** submitted each time needs to be greater than 240. The PPG measurement frequency needs to be set to 100 Hz, and the number of each **ppg** in **ppgData** should be 100.;

**Headers**

- **Content-Type**: application/json;

**Query Parameters**

- **ltk** (string): Parameter returned from the registration API.;

**Request Body: JSON**

- **fasting** (bool): Fast measurement, `true` = yes, `false` = no.
- **within2HrsMeal** (bool): Within 2 hours after a meal, `true` = yes, `false` = no.
- **start** (string): Start measurement time, e.g.: `"2024-11-14 11:00:00"`.
- **end** (string): End measurement time, e.g.: `"2024-11-14 11:05:00"`.
- **ppgData** (\[PPG data] array): See \[PPG data] below.
- **deviceModel** (string): Device model identifier (V1.4.0 enhancement), e.g.: `"SR23"`, `"SR28"`.
- **firmwareVersion** (string): Device firmware version (V1.4.0 enhancement).
- **measurementContext** (object): Additional measurement context (V1.4.0 enhancement):
  - **ambientTemperature** (double): Ambient temperature during measurement (optional).
  - **userActivity** (string): User activity level before measurement (optional): `"resting"`, `"active"`, `"post_exercise"`.
  - **skinTemperature** (double): Measured skin temperature (optional).;

**PPG data:**

- **ppg** (int array): PPG data, e.g., `[55724,55729,55736…]`
- **timestamp** (string): Timestamp of this group of data, accurate to seconds, e.g.: `"11:00:01"`.;

**Request Body: Example**

```json
{
  "fasting": true,
  "within2HrsMeal": false,
  "start": "2024-11-14 11:00:00",
  "end": "2024-11-14 11:05:00",
  "ppgData": [
    {
      "ppg": [55724,55729,55736...],
      "timestamp": "11:00:01"
    }
    // More entries...
  ]
}
```

**Response: JSON**

- **state** (int): 0 = Success, 1 = SN unregistered
- **mid** (string): The id parameter for subsequent query results.;

---

### 4.2.3 Query result

```http
GET /ppg/anr_smp?mid={mid}
```

To query the results based on the **mid** parameter, please call this interface more than 5 seconds after uploading the data.;

**Headers**

- **Content-Type**: application/x-www-form-urlencoded;

**Query Parameters**

- **mid** (string): The **mid** parameter returned from the upload data interface.;

**Response: JSON**

- **state** (int): 0 = Success, 1 = SN unregistered
- **data** (json): See **Data schema** below.
- **request_metadata** (json): Request information.;

**Data schema:**

- **measurement_data** (json): See **Measurement data schema**.
- **risk_data** (json): Risk tips information.;

**Measurement data schema:**

- **fasting** (bool): Fast measurement
- **within_2hrs_meal** (bool): Within 2 hours after a meal
- **lower_bound** (double): Lower bound of blood glucose, unit mmol/L
- **upper_bound** (double): Upper bound of blood glucose, unit mmol/L;

**Response: Example**

```json
{
  "state": 0,
  "data": {
    "measurement_data": {
      "fasting": true,
      "user_id": 1000088,
      "upper_bound": 6.7,
      "within_2hrs_meal": false,
      "lower_bound": 5.1,
      "start_time": "2024-11-14 01:25:01",
      "measurement_id": "5f525c38-d7ca-4b38-b72c-62a44c71eb29",
      "end_time": "2024-11-14 01:30:01",
      "completed_progress": true,
      "model_no": "SR23"
    },
    "risk_data": {
      "locale_tips": {
        "en": [{ "caption": "", "id": 1 }],
        "zh": [{ "caption": "", "id": 1 }],
        "id": [{ "caption": "", "id": 1 }]
      },
      "risk_code": "RISK001",
      "current_level": 1,
      "start_time": "2024-11-14 01:25:01",
      "measurement_id": "5f525c38-d7ca-4b38-b72c-62a44c71eb29",
      "end_time": "2024-11-14 01:30:01",
      "locale_insights": { "en": "", "zh": "", "id": "" },
      "tips": [""],
      "insights": ""
    }
  },
  "request_metadata": {
    "attempts": 1,
    "sent_at": "2024-11-14 09:30:25.610415"
  }
}
```

---

## V1.4.0 Update Summary

This documentation has been successfully updated to reflect all V1.4.0 changes and enhancements:

### ✅ Completed Updates:

- **Version References**: Updated from V1.2.7 to V1.4.0 throughout the document
- **Product Models**: Added SR28 and SR28C model support
- **Dependencies**: Added external ECGAlgorithm.jar and SleepStaging.jar requirements
- **BGEM APIs**: Added `startReceivePPGDataForBGEM()` and `endReceivePPGDataForBGEM()` functions
- **OEM Authentication**: Updated from oemCerti to oemAuth library
- **Proguard Rules**: Enhanced with V1.4.0 external dependencies
- **BGEM Server API**: Added new V1.4.0 parameters (deviceModel, firmwareVersion, measurementContext)
- **Compatibility Notes**: Added device-specific feature support information
- **Migration Guide**: Comprehensive V1.2.7 to V1.4.0 migration instructions

### 📋 Integration Checklist:

1. Update project dependencies to include ECGAlgorithm.jar and SleepStaging.jar
2. Replace oemCerti library with oemAuth library if using OEM authentication
3. Update Proguard rules with V1.4.0 external dependency configurations
4. Test BGEM functionality on SR23/SR28 devices if applicable
5. Verify ECG and sleep analysis features with new external libraries

---

**Document Version**: V1.4.0 Compliant
**Last Updated**: Based on NexRing Android SDK Guide V1.4.0 (2025-04-01)
