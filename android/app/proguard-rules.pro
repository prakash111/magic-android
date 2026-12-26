# Retain generic signatures, inner classes, and annotations for reflection/Gson/JNI.
-keepattributes Signature,InnerClasses,EnclosingMethod,*Annotation*

# Pigeon JNI resolves the compiled suspend signatures by their original names.
-keep,includedescriptorclasses class io.flutter.plugins.sharedpreferences.SharedPreferencesApiRegistrar { *; }
-keep,includedescriptorclasses interface io.flutter.plugins.sharedpreferences.SharedPreferencesApi { *; }
-keep,includedescriptorclasses interface kotlin.coroutines.Continuation { *; }

# package:jni also resolves these Kotlin runtime classes and members by name.
-keep class kotlin.coroutines.intrinsics.CoroutineSingletons { *; }
-keep class kotlin.coroutines.intrinsics.IntrinsicsKt* { *; }
-keep class kotlin.Result { *; }
-keep class kotlin.Result$Failure { *; }
-keep class kotlin.Unit { *; }
-keep class com.github.dart_lang.jni.** { *; }
-keep class com.github.dart_lang.jni_flutter.** { *; }

# Flutter embedding, platform views, and WebView JavaScript bridges.
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.embedding.** { *; }
-keep class * extends io.flutter.embedding.android.FlutterActivity { *; }
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}

# AndroidX @Keep annotations.
-keep @androidx.annotation.Keep class * { *; }
-keepclassmembers class * {
    @androidx.annotation.Keep *;
}

# Gson reflection and flutter_local_notifications scheduled payload models.
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken
-keepclassmembers class * {
    @com.google.gson.annotations.SerializedName <fields>;
}
-keep class com.dexterous.flutterlocalnotifications.models.** { *; }

# Firebase component discovery and messaging service.
-keep class * implements com.google.firebase.components.ComponentRegistrar { *; }
-keep class io.flutter.plugins.firebase.** { *; }
-keep class * extends com.google.firebase.messaging.FirebaseMessagingService { *; }
-dontwarn com.google.errorprone.annotations.**
-dontwarn javax.annotation.**

# Flutter's PlayStoreDeferredComponentManager optionally references Play Core splitcompat/splitinstall.
-dontwarn com.google.android.play.core.**
