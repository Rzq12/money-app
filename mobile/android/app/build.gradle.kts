plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.kasku.kasku_plus"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // The Capacitor app's id: the Flutter APK installs as an update over it (Phase 5 cutover).
        applicationId = "com.kasku.plus"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // The release workflow passes --build-name / --build-number from the git tag (v1.2.3 -> 1.2.3,
        // 10203), the same scheme the Capacitor releases used, so every new tag is a higher versionCode.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Release signing key, supplied by CI (.github/workflows/release.yml) through environment variables:
    // the same keystore the Capacitor releases were signed with. Android refuses an update signed with
    // another key. Without it (a local `flutter run --release`) the debug key signs the build.
    val releaseKeystore = System.getenv("KASKU_KEYSTORE_FILE")
    signingConfigs {
        if (releaseKeystore != null) {
            create("release") {
                storeFile = file(releaseKeystore)
                storePassword = System.getenv("KASKU_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("KASKU_KEY_ALIAS")
                keyPassword = System.getenv("KASKU_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (releaseKeystore != null) "release" else "debug")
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
