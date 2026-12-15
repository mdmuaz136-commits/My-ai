# pdfbox-android: optional JP2 codec (com.gemalto.jp2) and BouncyCastle's
# LDAP/JNDI parts are not used at runtime — safe to ignore at link time.
-dontwarn com.gemalto.jp2.**
-dontwarn javax.naming.**
-dontwarn org.bouncycastle.**
-keep class com.tom_roush.pdfbox.** { *; }

# Flutter deferred components (Play Store split install) — unused in APK builds.
-dontwarn com.google.android.play.core.**
