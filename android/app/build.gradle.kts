plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.seekhunter.seek_hunter"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.seekhunter.seek_hunter"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 26
        // Upgrade 1: proot/Linux sandbox binaries must be executable from the
        // app's private storage. Android blocks exec-from-app-data for apps
        // targeting SDK 29+ (W^X policy), so we pin targetSdk 28. Side-loaded
        // personal app only — acceptable trade-off, documented in README.
        targetSdk = 28
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // CI-তে (ঐচ্ছিক) SEEKHUNTER_KEYSTORE_* env vars দিলে সেটা দিয়ে
            // সাইন হয় — না থাকলে debug signing (আগের আচরণ)। একই keystore
            // ব্যবহার করলে নতুন APK পুরনোর উপরে সরাসরি ইনস্টল হয়।
            val ksB64 = System.getenv("SEEKHUNTER_KEYSTORE_BASE64")
            if (ksB64 != null && ksB64.isNotBlank()) {
                val ksFile = File(projectDir, "seek-hunter-release.p12")
                if (!ksFile.exists()) {
                    java.io.FileOutputStream(ksFile).use {
                        it.write(java.util.Base64.getDecoder().decode(ksB64))
                    }
                }
                signingConfig = signingConfigs.create("seekHunter") {
                    storeType = "PKCS12"
                    storeFile = ksFile
                    storePassword = System.getenv("SEEKHUNTER_KEYSTORE_PASSWORD")
                    keyAlias = System.getenv("SEEKHUNTER_KEY_ALIAS")
                    keyPassword = System.getenv("SEEKHUNTER_KEYSTORE_PASSWORD")
                }
            } else {
                signingConfig = signingConfigs.getByName("debug")
            }
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }

    // targetSdk 28 ইচ্ছাকৃত — side-loaded APK-তে proot sandbox-এর W^X exec
    // policy-র জন্য (Play Store-এ ছাড়া হবে না, তাই Play-র target-API lint নয়)।
    lint {
        disable += "ExpiredTargetSdkVersion"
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

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    implementation("com.tom-roush:pdfbox-android:2.0.27.0")
}
