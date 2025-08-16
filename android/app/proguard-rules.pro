# Add project specific ProGuard rules here.
# You can control the set of applied configuration files using the
# proguardFiles setting in build.gradle.
#
# For more details, see
#   http://developer.android.com/guide/developing/tools/proguard.html

# If your project uses WebView with JS, uncomment the following
# and specify the fully qualified class name to the JavaScript interface
# class:
#-keepclassmembers class fqcn.of.javascript.interface.for.webview {
#   public *;
#}

# Uncomment this to preserve the line number information for
# debugging stack traces.
#-keepattributes SourceFile,LineNumberTable

# If you keep the line number information, uncomment this to
# hide the original source file name.
#-renamesourcefileattribute SourceFile

# NexRing SDK V1.4.0 ProGuard Rules
# Based on the official SDK guide recommendations

# Core SDK classes
-dontwarn androidx.**
-keep, includedescriptorclasses class lib.linktop.** { *; }
-keep, includedescriptorclasses interface lib.linktop.** { *; }
-keep, includedescriptorclasses class com.linktop.** { *; }
-keep, includedescriptorclasses interface com.linktop.** { *; }
-keep, includedescriptorclasses class lib.nexvoo.** { *; }
-keep, includedescriptorclasses interface lib.nexvoo.** { *; }

# Database encryption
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

# V1.4.0 OEM Authentication (renamed from oemCerti to oemAuth)
-keep, includedescriptorclasses class com.linktop.oem.** { *; }
-keep, includedescriptorclasses interface com.linktop.oem.** { *; }

# Legacy support (keeping for backward compatibility)
-dontwarn com.linktop.oem.OemCertify
-dontwarn com.smartsleep.sleepstaging.**
-dontwarn lib.smart.oem.OemAuth 