# Firebase Core & Messaging
-keep class com.google.firebase.** { *; }
-keep class com.google.android.gms.** { *; }
-keep class com.google.firebase.messaging.** { *; }
-keep class com.google.firebase.iid.** { *; }

# Flutter
-keep class io.flutter.embedding.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.plugins.** { *; }

# Flutter Local Notifications
-keep class com.dexterous.flutterlocalnotifications.** { *; }

# Reflection
-keepattributes *Annotation*
-keepattributes Signature
-keepattributes Exceptions

-dontwarn io.flutter.embedding.**
-dontwarn io.flutter.plugin.**
-dontwarn com.google.**
-dontwarn androidx.**
