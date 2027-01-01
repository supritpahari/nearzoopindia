import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// --- Signing (CI-friendly) ---
// Reads android/key.properties when present (created locally and by the
// GitHub Actions workflow from repo secrets). Falls back to the debug
// key so a fresh checkout without key.properties still builds.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

// --- Google Maps key (from the repo-root .env, gitignored) ---
// The key is never hardcoded: Gradle reads GOOGLE_MAPS_API_KEY from
// /.env (written locally by the dev, or by CI from a repo secret) and
// bakes it into a string resource the manifest references.
val mapsKey: String = run {
    val envFile = rootProject.file("../.env")
    if (envFile.exists()) {
        envFile.readLines().firstOrNull { it.startsWith("GOOGLE_MAPS_API_KEY=") }
            ?.substringAfter("=")
            ?.trim()
            ?: ""
    } else {
        ""
    }
}
if (mapsKey.isEmpty()) {
    println("WARNING: GOOGLE_MAPS_API_KEY not found in repo-root .env — maps will not load. Copy .env.example values or set the repo secret.")
}

android {
    namespace = "com.nearzoop.india"
    // Pinned to 37: permission_handler_android 13.x and
    // sms_autofill require compileSdk 37 (Flutter's default is 36).
    compileSdk = 37
    // Pin to the NDK already installed locally (Flutter would otherwise
    // auto-download NDK 28.2 via sdkmanager).
    ndkVersion = "27.1.12297006"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.nearzoop.india"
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
        // Google Maps API key from /.env (see above) — referenced by the
        // manifest as ${googleMapsApiKey}.
        manifestPlaceholders["googleMapsApiKey"] = mapsKey
    }

    signingConfigs {
        create("release") {
            val store = keystoreProperties.getProperty("storeFile")
            if (store != null) {
                storeFile = file(store)
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // Dummy keystore via android/key.properties (see below); falls
            // back to debug signing when key.properties is absent so a
            // fresh checkout still builds with `flutter run --release`.
            signingConfig = if (keystoreProperties.getProperty("storeFile") != null) {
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

