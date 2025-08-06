# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Development Commands

### Build and Run
```bash
flutter pub get                    # Install dependencies
flutter run                       # Run on connected device/emulator
flutter run -d ios               # Run specifically on iOS
flutter run --release            # Run in release mode
```

### Code Quality
```bash
flutter analyze                   # Analyze code for issues
flutter clean                     # Clean build artifacts
flutter doctor                    # Check Flutter installation
```

### iOS-specific
```bash
cd ios && pod install && cd ..    # Install iOS dependencies
open ios/Runner.xcworkspace       # Open in Xcode
```

### Android-specific
```bash
# Get SHA-1 certificate fingerprint for Firebase
keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android -keypass android
```

## Architecture Overview

### Core Components
This is a Flutter health monitoring application that integrates with NexRing smart ring devices via Bluetooth. The app uses Provider pattern for state management and follows clean architecture principles.

**Key Architectural Patterns:**
- **Provider Pattern**: Used for state management (AuthProvider, HealthProvider, BluetoothProvider, IOSConnectionProvider)
- **Service Layer**: Business logic separated into services (AuthService, HealthService, BluetoothService, NexRingService)
- **Data Models**: Comprehensive health data models with JSON serialization
- **Platform-Specific Integration**: Native iOS/Android SDKs for smart ring communication

### Multi-Platform Device Integration
The app handles device connectivity differently per platform:

**iOS Integration (`ios/Runner/NexRingService.swift`):**
- Uses NexRingSDK v2.0.3 with native Swift implementation
- Method channels for Flutter-iOS communication
- Event streams for real-time health data updates
- Handles device binding, battery monitoring, and workout modes

**Android Integration (`android/app/src/main/kotlin/`):**
- Uses NexRingSDK v1.4.0 with Kotlin implementation
- Multiple SDK modules: core SDK, ECG algorithms, sleep staging, OEM authentication
- Similar feature parity with iOS through method channels

### Health Data Flow
1. **Device Connection**: BluetoothProvider/IOSConnectionProvider manages device discovery and connection
2. **Data Collection**: HealthService coordinates with platform-specific SDKs
3. **State Management**: HealthProvider manages all health readings and measurement states
4. **Local Storage**: LocalStorageService persists data using SQLite with user-specific tables
5. **Real-time Updates**: Event streams notify UI components of new health data

### Key Services
- **NexRingService**: Platform-specific device communication, workout mode control
- **HealthService**: Abstracts health measurements (temperature, SpO2, heart rate)
- **WorkoutService**: Manages workout sessions with calorie calculations
- **LocalStorageService**: SQLite-based persistence with user separation
- **AuthService**: Firebase authentication with Google Sign-In

### Data Models Hierarchy
- **HealthReading**: Base class for all health measurements
- **Specific Readings**: TemperatureReading, SpO2Reading, HeartRateReading
- **WorkoutHistory**: Complete workout session data with algorithms for calorie/distance calculation
- **UserProfile**: Biometric information for accurate health calculations

### Platform-Specific Considerations
- **iOS**: Requires proper GoogleService-Info.plist setup and URL schemes configuration
- **Android**: Requires SHA-1 certificate fingerprints and google-services.json
- **Permissions**: Both platforms need Bluetooth permissions handled separately
- **SDK Integration**: iOS uses libRingSDK_2.0.3.a static library, Android uses .aar modules

### State Management Flow
The HealthProvider (1023 lines) serves as the central hub:
- Manages measurement states (isMeasuring flags)
- Handles user-specific data loading/saving
- Coordinates between platform providers and UI
- Implements measurement blocking logic (charging detection, connection status)
- Syncs data from device memory with local storage

### Real-time Data Processing
- Event streams from native SDKs deliver real-time health data
- Platform providers process events and update HealthProvider
- UI components listen to Provider changes for reactive updates
- Workout mode provides continuous heart rate monitoring during exercise

### Workout System
- Supports multiple workout types with different calorie calculation algorithms
- Platform-specific workout mode control through SDK
- Intensity-based calculations using weight, height, and activity type
- Real-time heart rate monitoring during workout sessions
- Historical workout data with comprehensive statistics

### Development Rules (from .cursor/rules/)
- Use Provider or Riverpod for state management, avoid setState for complex state
- Follow Widget + Controller structure, keep widgets under 100 lines
- Use const constructors and Theme.of(context) for consistent styling
- Bluetooth logic must be isolated in BleService classes
- Document all features in Documentation/ directory with technical detail
- Use flutter_reactive_ble for BLE (note: this project uses platform-specific SDKs instead)

## Implementation Guidelines

### Critical Development Rules
1. **Incremental Changes Only**: Refrain from making massive changes that would break existing functionalities unless explicitly asked to make these changes
2. **Reference Materials**: Use Documentation/ for iOS and Android SDK guides, and demo-android/demo-ios for implementation examples
3. **Project Understanding**: Building a Flutter app with common UI handling authentication, storage, user profile, data representation, and user interactions. Native iOS/Android sides handle Bluetooth services and smart ring communication
4. **Current Implementation Status**: App connects to devices and performs basic operations (heart rate, SpO2, temperature on-demand). Currently expanding to periodic data reading, workout mode, PPG readings (blood glucose), sleep tracking
5. **Quality Standards**: Application must run smoothly with all functionalities intact and working optimally on both platforms
6. **Cross-Platform Compatibility**: Ensure changes don't break the other platform when making modifications
7. **Feature Parity**: All features must be identical and work consistently across both iOS and Android platforms

### Development Approach
- Make conservative, targeted changes that preserve existing functionality
- Always reference SDK documentation and demo apps for implementation patterns
- Test and verify that existing features remain intact after changes
- Maintain identical functionality and user experience across platforms
- Follow established patterns and architecture already present in the codebase