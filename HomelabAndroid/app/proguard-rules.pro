# Project-specific R8/ProGuard rules for Homelab Dashboard.
# Retrofit, OkHttp, Hilt, Room and Coil ship their own consumer rules;
# what the app itself must guarantee is below.

# kotlinx.serialization: DTOs of every service API are @Serializable and
# are instantiated through their generated serializers and Companions.
# Canonical rules from the kotlinx.serialization documentation.
-keepattributes RuntimeVisibleAnnotations,AnnotationDefault
-dontwarn kotlinx.serialization.**
-keepclassmembers @kotlinx.serialization.Serializable class ** {
    *** Companion;
}
-if @kotlinx.serialization.Serializable class **
-keepclassmembers class <1> {
    static <1>$Companion Companion;
}
-if @kotlinx.serialization.Serializable class ** {
    static **$* *;
}
-keepclassmembers class <2>$<3> {
    kotlinx.serialization.KSerializer serializer(...);
}
-keep class **$$serializer {
    *;
}

# Type-safe navigation routes are @Serializable objects/classes.
-keepclassmembers @kotlinx.serialization.Serializable class com.homelab.app.** {
    *** Companion;
}
