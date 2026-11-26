import java.util.Properties
import java.io.FileInputStream

val ntsSigning = Properties()
val ntsSigningFile = rootProject.file("key.properties")
if (ntsSigningFile.exists()) ntsSigning.load(FileInputStream(ntsSigningFile))

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    sourceSets.getByName("main").java.srcDir("../../../android_shared")
    namespace = "in.rgukt.rkv.nts_staff"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "in.rgukt.rkv.nts_staff"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("ntsRelease") {
            if (ntsSigningFile.exists()) {
                keyAlias = ntsSigning.getProperty("keyAlias")
                keyPassword = ntsSigning.getProperty("keyPassword")
                storeFile = ntsSigning.getProperty("storeFile")?.let { file(it) }
                storePassword = ntsSigning.getProperty("storePassword")
            }
        }
    }
    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (ntsSigningFile.exists()) "ntsRelease" else "debug")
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

dependencies { implementation("com.google.firebase:firebase-messaging:24.1.2") }
