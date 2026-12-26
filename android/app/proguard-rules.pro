# Rahyar Android ProGuard / R8 keep rules
-keep class ir.studypath.rahyar.** { *; }

# Flutter embedding & plugins
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.embedding.** { *; }

# Flutter deferred components / Play Core (optional, not bundled)
-dontwarn com.google.android.play.core.**
-dontwarn com.google.android.play.core.splitcompat.**
-dontwarn com.google.android.play.core.splitinstall.**
-dontwarn com.google.android.play.core.tasks.**

# Android plugins (geolocator, web auth, device/package info, jni, sqlite)
-keep class com.baseflow.geolocator.** { *; }
-keep class com.linusu.flutter_web_auth_2.** { *; }
-keep class dev.fluttercommunity.plus.** { *; }
-keep class io.flutter.plugins.imagepicker.** { *; }
-keep class com.github.dart_lang.jni.** { *; }
-keep class net.sqlcipher.** { *; }
-keep class org.sqlite.** { *; }
-dontwarn com.google.android.gms.**
-dontwarn com.google.errorprone.annotations.**
-dontwarn org.checkerframework.**
-dontwarn org.jspecify.**
-dontwarn androidx.window.**
-dontwarn androidx.browser.**
-dontwarn net.sqlcipher.**
-dontwarn org.sqlite.**
-dontwarn org.slf4j.**

# OkHttp / Appwrite / Kotlin reflection safety
-dontwarn okhttp3.**
-dontwarn okio.**
-dontwarn javax.annotation.**
-dontwarn org.conscrypt.**
-dontwarn org.bouncycastle.**
-dontwarn org.openjsse.**
-dontwarn kotlin.**
-dontwarn kotlinx.**
