plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "app.cleanframe.tv"
    compileSdk = 35

    defaultConfig {
        // Change this ID if you publish your own build; it is the installed app identity.
        applicationId = "app.cleanframe.tv"
        minSdk = 28
        targetSdk = 35
        versionCode = 8
        versionName = "0.10.0-android.8"
    }

    // The TV UI is the unchanged CleanFrame web app in ../../app, served from the APK.
    sourceSets["main"].assets.srcDirs("../../app")

    // CI passes a private key from GitHub secrets, so every new APK installs over the old one.
    // Without it the build falls back to Android's debug key (fine for a first install).
    val keyFile = System.getenv("CLEANFRAME_KEYSTORE")?.let { file(it) }?.takeIf { it.exists() }
    signingConfigs {
        if (keyFile != null) create("ci") {
            storeFile = keyFile
            storePassword = System.getenv("CLEANFRAME_KEYSTORE_PASSWORD")
            keyAlias = System.getenv("CLEANFRAME_KEY_ALIAS") ?: "cleanframe"
            keyPassword = System.getenv("CLEANFRAME_KEYSTORE_PASSWORD")
        }
    }
    buildTypes {
        release {
            isMinifyEnabled = false
            signingConfig = signingConfigs.findByName("ci") ?: signingConfigs.getByName("debug")
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
    androidResources {
        // The Tizen manifest is not needed inside the APK; licence files stay bundled.
        ignoreAssetsPattern = "!.git:!.DS_Store:!config.xml"
    }
}

dependencies {
    implementation("androidx.webkit:webkit:1.12.1")
}
