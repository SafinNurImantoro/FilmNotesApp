# Flutter engine & plugin wrappers
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Google Sign-In, Play Services Auth & AndroidX Credentials
-keep class com.google.android.gms.** { *; }
-keep class androidx.credentials.** { *; }
-keep class com.google.android.libraries.identity.googleid.** { *; }
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod

# SQLite / sqflite
-keep class com.tekartik.sqflite.** { *; }

# Android plugins (file_picker, share_plus, connectivity_plus, package_info_plus, image_picker, path_provider)
-keep class com.mr.flutter.plugin.filepicker.** { *; }
-keep class dev.fluttercommunity.plus.share.** { *; }
-keep class dev.fluttercommunity.plus.connectivity.** { *; }
-keep class dev.fluttercommunity.plus.packageinfo.** { *; }
-keep class io.flutter.plugins.imagepicker.** { *; }
-keep class io.flutter.plugins.pathprovider.** { *; }

# Suppress warnings for optional Java / OkHttp / Play Core references
-dontwarn com.google.android.play.core.**
-dontwarn javax.annotation.**
-dontwarn java.lang.invoke.**
-dontwarn okhttp3.**
-dontwarn okio.**
-dontwarn org.codehaus.mojo.animal_sniffer.**
