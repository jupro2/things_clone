# Flutter Local Notifications & Gson keep rules for R8 shrinking
-keep class com.dexterous.** { *; }
-keep class com.google.gson.** { *; }
-keepattributes Signature
-keepattributes *Annotation*

# Keep app MainActivity native MethodChannel bridge
-keep class com.local.things_clone.MainActivity { *; }

# Keep JNI / native sqlite bindings if referenced via reflection
-keep class com.github.dart_lang.jni.** { *; }
-dontwarn com.google.errorprone.annotations.**
-dontwarn javax.annotation.**
