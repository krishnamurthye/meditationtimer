# Add project specific ProGuard rules here.
# You can control the set of applied configuration files using the
# proguardFiles setting in build.gradle.
#
# For more details, see
#   http://developer.android.com/guide/developing/tools/proguard.html

# Keep Kotlin coroutine internals
-keepnames class kotlinx.coroutines.internal.MainDispatcherFactory {}
-keepnames class kotlinx.coroutines.CoroutineExceptionHandler {}

# Keep the TonePlayer and ViewModel public API
-keep class com.meditation.timer.TonePlayer { public *; }
-keep class com.meditation.timer.MeditationViewModel { public *; }
-keep class com.meditation.timer.MeditationUiState { *; }
-keep enum com.meditation.timer.SessionMode { *; }
