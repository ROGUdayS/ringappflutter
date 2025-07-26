# LinkHealth - Smart Wearable Ring Application

A Flutter application for managing smart wearable rings with health tracking, authentication, and a modern dashboard interface.

## Features

- 🔐 **Authentication**: Email/password and Google Sign-In
- 📱 **Cross-platform**: iOS and Android support
- 🎨 **Modern UI**: Beautiful dark theme with gradient accents
- 📊 **Health Dashboard**: Track steps, calories, heart rate, and sleep
- 🔔 **Real-time Updates**: Live health metrics and notifications
- ⚙️ **Settings Management**: User preferences and profile management

## Screenshots

- Splash Screen with animated ring logo
- Authentication screen with email/password and Google Sign-In
- Dashboard with health metrics and ring status
- Settings page with user management

## Setup Instructions

### Prerequisites

- Flutter SDK (3.8.1 or higher)
- Dart SDK
- Android Studio / Xcode
- Firebase account
- Google Cloud Console access

### 1. Firebase Setup

#### Create Firebase Project

1. Go to [Firebase Console](https://console.firebase.google.com/)
2. Click "Create a project" or "Add project"
3. Enter project name: `LinkHealth` (or your preferred name)
4. Enable Google Analytics (optional)
5. Click "Create project"

#### Enable Authentication

1. In Firebase Console, go to "Authentication" → "Sign-in method"
2. Enable "Email/Password" authentication
3. Enable "Google" authentication
4. For Google Sign-In, you'll need to configure OAuth consent screen

### 2. Google Cloud Console Setup

#### Configure OAuth Consent Screen

1. Go to [Google Cloud Console](https://console.cloud.google.com/)
2. Select your Firebase project
3. Go to "APIs & Services" → "OAuth consent screen"
4. Choose "External" user type
5. Fill in required information:
   - App name: `LinkHealth`
   - User support email: Your email
   - Developer contact information: Your email
6. Add scopes: `email`, `profile`
7. Add test users (your email addresses)

#### Create OAuth 2.0 Client IDs

1. Go to "APIs & Services" → "Credentials"
2. Click "Create Credentials" → "OAuth 2.0 Client IDs"
3. Choose "Android" application type
4. Package name: `com.example.linkhealth`
5. SHA-1 certificate fingerprint (get from Android Studio)
6. Repeat for iOS with bundle ID: `com.example.linkhealth`

### 3. Android Configuration

#### Get SHA-1 Certificate Fingerprint

```bash
# For debug build
keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android -keypass android

# For release build (if you have a release keystore)
keytool -list -v -keystore your-release-key.keystore -alias your-key-alias
```

#### Download and Configure google-services.json

1. In Firebase Console, go to "Project Settings" → "General"
2. Scroll down to "Your apps" section
3. Click "Add app" → "Android"
4. Package name: `com.example.linkhealth`
5. App nickname: `LinkHealth`
6. Click "Register app"
7. Download `google-services.json`
8. Replace the placeholder file in `android/app/google-services.json`

### 4. iOS Configuration

#### Install Firebase iOS SDK using Swift Package Manager

1. Open your iOS project in Xcode: `ios/Runner.xcworkspace`
2. In Xcode, navigate to **File > Add Packages**
3. Enter the Firebase iOS SDK repository URL: `https://github.com/firebase/firebase-ios-sdk`
4. Select the SDK version (recommend using the default latest version)
5. Choose the Firebase libraries you want to use:
   - **FirebaseAnalytics** (required)
   - **FirebaseAuth** (for authentication)
6. Click **Finish** to add the dependencies

#### Download and Configure GoogleService-Info.plist

1. In Firebase Console, go to "Project Settings" → "General"
2. Scroll down to "Your apps" section
3. Click "Add app" → "iOS"
4. Bundle ID: `com.example.linkhealth`
5. App nickname: `LinkHealth`
6. Click "Register app"
7. Download `GoogleService-Info.plist`
8. Replace the placeholder file in `ios/Runner/GoogleService-Info.plist`

#### Update iOS Bundle Identifier

1. Open `ios/Runner.xcodeproj` in Xcode
2. Select "Runner" project
3. Go to "General" tab
4. Update "Bundle Identifier" to match your Firebase configuration

### 5. Install Dependencies

```bash
flutter pub get
```

### 6. Run the Application

```bash
# For Android
flutter run

# For iOS
flutter run -d ios
```

## Project Structure

```
lib/
├── main.dart                 # App entry point
├── services/
│   └── auth_service.dart     # Firebase authentication service
├── providers/
│   └── auth_provider.dart    # State management for auth
└── screens/
    ├── splash_screen.dart    # App splash screen
    ├── auth_screen.dart      # Login/signup screen
    └── dashboard_screen.dart # Main dashboard
```

## Dependencies

- `firebase_core`: Firebase initialization
- `firebase_auth`: Authentication services
- `google_sign_in`: Google Sign-In integration
- `provider`: State management
- `another_flutter_splash_screen`: Splash screen
- `shared_preferences`: Local storage
- `flutter_svg`: SVG support
- `lottie`: Animation support

## Troubleshooting

### Common Issues

1. **Google Sign-In not working**

   - Ensure OAuth 2.0 client IDs are configured correctly
   - Check SHA-1 fingerprint matches your keystore
   - Verify OAuth consent screen is configured

2. **Firebase initialization error**

   - Check `google-services.json` and `GoogleService-Info.plist` are in correct locations
   - Verify project ID matches in both files
   - For iOS: Ensure Firebase iOS SDK is properly installed via Swift Package Manager

3. **Build errors**
   - Run `flutter clean` and `flutter pub get`
   - Check Android SDK and build tools versions
   - Ensure all dependencies are compatible
   - For iOS: Clean build folder in Xcode (Product > Clean Build Folder)

### Debug Commands

```bash
# Clean and rebuild
flutter clean
flutter pub get
flutter run

# Check for issues
flutter doctor
flutter analyze
```

## Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Add tests if applicable
5. Submit a pull request

## License

This project is licensed under the MIT License - see the LICENSE file for details.

## Support

For support and questions:

- Create an issue in the repository
- Check Firebase documentation
- Review Flutter documentation

## Future Enhancements

- [ ] Bluetooth connectivity for real ring data
- [ ] Advanced health analytics
- [ ] Social features and sharing
- [ ] Customizable ring settings
- [ ] Push notifications
- [ ] Data export functionality

# Firebase Setup Guide for iOS

## Current Issue

The app is crashing because `GoogleService-Info.plist` is not properly added to the Xcode project.

## Step-by-Step Fix

### 1. Open Xcode Project

```bash
cd ios
open Runner.xcworkspace
```

### 2. Add GoogleService-Info.plist to Xcode Project

1. In Xcode, right-click on the "Runner" folder in the project navigator
2. Select "Add Files to 'Runner'"
3. Navigate to `ios/Runner/GoogleService-Info.plist`
4. Make sure "Add to target" has "Runner" checked
5. Click "Add"

### 3. Verify File is Added

- The `GoogleService-Info.plist` should appear in the Xcode project navigator
- It should be listed under the "Runner" target

### 4. Configure Google Sign-In in Firebase Console

1. Go to [Firebase Console](https://console.firebase.google.com/)
2. Select your project "flutter-ring-app"
3. Go to Authentication → Sign-in method
4. Enable Google Sign-In
5. Add your app's OAuth client ID

### 5. iOS URL Schemes Setup

1. In Xcode, select the "Runner" project
2. Select the "Runner" target
3. Go to "Info" tab
4. Expand "URL Types"
5. Add a new URL Type:
   - Identifier: `REVERSED_CLIENT_ID` (from GoogleService-Info.plist)
   - URL Schemes: Copy the `REVERSED_CLIENT_ID` value from your plist file

### 6. Get REVERSED_CLIENT_ID

Open `ios/Runner/GoogleService-Info.plist` and find:

```xml
<key>REVERSED_CLIENT_ID</key>
<string>com.googleusercontent.apps.410321878823-9sm9aulg4rh5sajvcprbjil6fl90m5r1</string>
```

### 7. Re-enable Firebase

After completing the above steps, uncomment Firebase in:

- `lib/main.dart`
- `ios/Runner/AppDelegate.swift`

## Alternative: Use Firebase CLI (Recommended)

### 1. Install Firebase CLI

```bash
npm install -g firebase-tools
```

### 2. Login to Firebase

```bash
firebase login
```

### 3. Initialize Firebase in Project

```bash
firebase init
```

### 4. Add iOS App

```bash
firebase apps:create IOS
```

### 5. Download Config

```bash
firebase apps:sdkconfig IOS
```

## Testing Google Sign-In

### 1. Real Device vs Simulator

- Google Sign-In works better on real devices
- Simulator may have limitations with Google Sign-In

### 2. Test on Real Device

- Connect your iPhone
- Run `flutter run` with device connected
- Test Google Sign-In flow

### 3. Expected Behavior

- Tap "Sign in with Google"
- Google account picker opens
- Select your Google account
- Authenticate with Firebase
- Dashboard shows your real Google profile data

## Troubleshooting

### If still crashing:

1. Clean and rebuild:

```bash
flutter clean
flutter pub get
cd ios && pod install && cd ..
flutter run
```

### If Google Sign-In doesn't work:

1. Check Firebase Console → Authentication → Sign-in method
2. Verify Google Sign-In is enabled
3. Check OAuth client configuration
4. Test on real device instead of simulator

### If file not found:

1. Make sure `GoogleService-Info.plist` is in Xcode project
2. Check target membership
3. Verify file path in project settings

## Other Commands

- `adb logcat --pid=13300`
- `adb shell pidof com.example.linkhealth`

Great question Sri — if you want to **run and debug your Flutter app on an Android device wirelessly**, you absolutely can! It’s a game-changer for development — no more dangling USB cables 😎

Here's how to set it up.

---

## Steps to Connect Flutter to Android Device Over Wi-Fi

### Prerequisites:

- Phone and computer **must be on the same Wi-Fi network**.
- USB **required for one-time setup** unless you're already connected via ADB over Wi-Fi.

---

### 1. **Connect via USB first** (just for setup)

```bash
adb devices
```

You should see your device listed.

---

### 2. **Enable ADB over TCP/IP**

Tell your device to listen for ADB connections over port 5555 (standard):

```bash
adb tcpip 5555
```

Terminal will say:

```
restarting in TCP mode port: 5555
```

---

### 3. **Find your device’s IP address**

On your phone:

- Go to **Settings > About phone > Status** or **Wi-Fi settings**.
- Look for something like `192.168.1.5`.

Or just run this:

```bash
adb shell ip route
```

You'll see something like:

```
192.168.1.0/24 dev wlan0  proto kernel  scope link  src 192.168.1.5
```

Copy that IP: `192.168.1.5` (your device’s local IP)

---

### 4. **Connect to device wirelessly**

```bash
adb connect 192.168.1.5
```

(Replace with your actual IP)

It should respond:

```
connected to 192.168.1.5:5555
```

---

### 5. **Remove the USB cable**

Now you can unplug the phone — it's connected over Wi-Fi.

---

### 6. **Check Flutter sees your device**

```bash
flutter devices
```

You should see your phone listed 🎉

Now you can run:

```bash
flutter run
```

And it will install and launch the app wirelessly.

---

### 🔁 Optional: Switch back to USB later

If you want to go back to USB debugging:

```bash
adb usb
```

---

## Quick Tip

If you’re often switching networks or rebooting, you may need to reconnect using the IP again:

```bash
adb connect <your_device_ip>192.168.1.6
```

---
