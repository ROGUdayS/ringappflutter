# Local Storage Implementation for Health Data

This document describes the local storage implementation for health data (SpO2, heart rate, and temperature) in the LinkHealth Flutter app.

## Overview

The implementation provides persistent local storage for health data on both iOS and Android platforms, ensuring that health readings are preserved even when the app is closed and restarted. Data is stored per user, allowing multiple users to have their own separate health data.

## Architecture

### 1. Data Models (`lib/models/health_data.dart`)

- **HealthReading**: Base abstract class for all health readings
- **TemperatureReading**: Extends HealthReading with temperature data
- **SpO2Reading**: Extends HealthReading with SpO2 data
- **HeartRateReading**: Extends HealthReading with heart rate data
- **HealthDataSnapshot**: Combined health data for a specific time period
- **UserHealthProfile**: User profile with metadata

All models include:

- `userId`: Links data to specific user
- `timestamp`: When the reading was taken
- `deviceId`: Optional device identifier
- JSON serialization/deserialization

### 2. Local Storage Service (`lib/services/local_storage_service.dart`)

**Features:**

- SQLite database for structured data storage
- SharedPreferences for user profiles and settings
- User-specific data isolation
- Automatic database initialization and migration
- Indexed queries for performance
- Error handling and logging

**Database Tables:**

- `temperature_readings`: Temperature data
- `spo2_readings`: SpO2 data
- `heart_rate_readings`: Heart rate data
- `health_snapshots`: Combined health data

**Key Methods:**

- `saveTemperatureReading()`, `saveSpO2Reading()`, `saveHeartRateReading()`
- `getTemperatureReadings()`, `getSpO2Readings()`, `getHeartRateReadings()`
- `getLatestReadings()`: Get most recent readings for a user
- `clearUserData()`: Remove all data for a user
- `getUserStatistics()`: Get data statistics

### 3. Health Provider Integration (`lib/providers/health_provider.dart`)

**Updates:**

- Added `LocalStorageService` integration
- Added `_currentUserId` to track current user
- Updated all measurement methods to save data automatically
- Added `setCurrentUser()` method to load user-specific data
- Updated history loading to use local storage
- Made update methods async for storage operations

**Key Changes:**

- All health readings now include `userId`
- Automatic saving to local storage on new readings
- Loading of user data when user authenticates
- Persistent history across app restarts

### 4. Authentication Integration (`lib/main.dart`)

**Updates:**

- Initialize `LocalStorageService` on app startup
- Set current user in health provider when user authenticates
- Automatic data loading for authenticated users

## Usage

### 1. Taking Measurements

When a user takes a health measurement:

```dart
// In HealthProvider
Future<void> getFingerTemperature() async {
  // ... measurement logic ...

  if (temperature != null && _currentUserId != null) {
    final reading = TemperatureReading(
      temperature: temperature,
      timestamp: DateTime.now(),
      userId: _currentUserId!,
    );

    // Add to local history
    _temperatureHistory.insert(0, reading);

    // Save to local storage
    await _storageService.saveTemperatureReading(reading);
  }
}
```

### 2. Loading User Data

When a user authenticates:

```dart
// In main.dart
if (authProvider.isAuthenticated) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final healthProvider = Provider.of<HealthProvider>(context, listen: false);
    final userId = authProvider.currentUserId;
    if (userId != null) {
      healthProvider.setCurrentUser(userId);
    }
  });
}
```

### 3. Viewing History

The `HealthHistoryScreen` demonstrates how to display stored data:

```dart
Consumer<HealthProvider>(
  builder: (context, healthProvider, child) {
    final history = healthProvider.temperatureHistory;
    // Display history in ListView
  },
)
```

## Data Persistence

### SQLite Database

- **Location**: Platform-specific database directory
- **Name**: `health_data.db`
- **Version**: 1 (with migration support)
- **Indexes**: Optimized for user and timestamp queries

### SharedPreferences

- **User Profiles**: Stored as JSON strings
- **Settings**: App preferences and user metadata

## Security & Privacy

### Data Isolation

- All data is user-specific via `userId` field
- No cross-user data access
- Automatic cleanup on user logout

### Local Storage Only

- Data stored only on device
- No cloud synchronization (as requested)
- User controls their own data

## Performance Considerations

### Database Optimization

- Indexed queries on `user_id` and `timestamp`
- Limited history loading (50 records by default)
- Efficient JSON serialization

### Memory Management

- History limited to 10 readings in memory
- Lazy loading of historical data
- Automatic cleanup of old data

## Error Handling

### Storage Errors

- Graceful fallback to empty lists
- Error logging for debugging
- No app crashes on storage failures

### Data Validation

- Type checking for all data
- Timestamp validation
- User ID validation

## Testing

### Manual Testing

1. Take health measurements
2. Close and restart app
3. Verify data persistence
4. Test with multiple users
5. Test data isolation

### Data Verification

- Check SQLite database directly
- Verify JSON serialization
- Test error scenarios

## Future Enhancements

### Potential Additions

- Data export functionality
- Backup/restore capabilities
- Data compression for large datasets
- Advanced filtering and search
- Data visualization and charts

### Migration Support

- Database schema versioning
- Automatic data migration
- Backward compatibility

## Dependencies

### Added Dependencies

```yaml
dependencies:
  sqflite: ^2.3.3+1
  path: ^1.9.0
  shared_preferences: ^2.2.3 # Already present
```

## Platform Support

### iOS

- SQLite database in app documents directory
- SharedPreferences in app sandbox
- Automatic data persistence

### Android

- SQLite database in app data directory
- SharedPreferences in app private storage
- Automatic data persistence

## Conclusion

This implementation provides robust local storage for health data with the following benefits:

1. **Data Persistence**: Health readings survive app restarts
2. **User Isolation**: Each user has their own data
3. **Performance**: Optimized queries and memory usage
4. **Reliability**: Error handling and graceful degradation
5. **Privacy**: Local-only storage, no cloud dependencies

The solution integrates seamlessly with the existing health measurement system while providing the requested local storage functionality.
