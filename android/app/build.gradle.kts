import java.io.FileInputStream
import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseKeystore = keystorePropertiesFile.exists()
if (hasReleaseKeystore) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

val dartDefinesMap: Map<String, String> =
    (project.findProperty("dart-defines") as? String)
        ?.split(",")
        ?.mapNotNull { encoded ->
            try {
                val decoded = String(Base64.getDecoder().decode(encoded.trim()))
                val idx = decoded.indexOf("=")
                if (idx > 0) decoded.substring(0, idx) to decoded.substring(idx + 1) else null
            } catch (_: Exception) {
                null
            }
        }
        ?.toMap()
        ?: emptyMap()

val localMapsProperties = Properties()
val localMapsPropertiesFile = rootProject.file("local.maps.properties")
if (localMapsPropertiesFile.exists()) {
    FileInputStream(localMapsPropertiesFile).use { localMapsProperties.load(it) }
}

val mapsApiKey: String =
    (project.findProperty("GUB_MAPS_ANDROID_API_KEY") as? String)?.trim()?.takeIf { it.isNotEmpty() }
        ?: dartDefinesMap["GUB_MAPS_ANDROID_API_KEY"]?.trim()?.takeIf { it.isNotEmpty() }
        ?: localMapsProperties.getProperty("GUB_MAPS_ANDROID_API_KEY")?.trim()?.takeIf { it.isNotEmpty() }
        ?: System.getenv("GUB_MAPS_ANDROID_API_KEY")?.trim()?.takeIf { it.isNotEmpty() }
        ?: (project.findProperty("MAPS_API_KEY") as? String)?.trim()?.takeIf { it.isNotEmpty() }
        ?: dartDefinesMap["GUB_MAPS_WEB_API_KEY"]?.trim()?.takeIf { it.isNotEmpty() }
        ?: ""

android {
    namespace = "com.example.tubes_glowupbandung_707012400107"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "id.my.sikc.glowupbandung"
        // Minimum SDK 23 dibutuhkan oleh camera, geolocator, dan google_maps_flutter.
        minSdk = maxOf(flutter.minSdkVersion, 23)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["MAPS_API_KEY"] = mapsApiKey
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
