# WorkManager creates this Room implementation reflectively during Android
# process startup. R8 can remove its zero-argument constructor in release builds
# when using google_mobile_ads 9.3.0 with modern Android Gradle Plugin versions.
# Keep the implementation and constructor so InitializationProvider can start.
-keep class androidx.work.impl.WorkDatabase_Impl { <init>(); }
