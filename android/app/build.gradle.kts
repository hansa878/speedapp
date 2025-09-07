plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

android {
    namespace = "com.app.speedgo"
    compileSdk = 35
    ndkVersion = "27.0.12077973"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        applicationId = "com.app.speedgo"
        minSdk = 23
        targetSdk = 35
        versionCode = 1
        versionName = "1.0"
    }

    // Recommended: Add a signing config for production use
    signingConfigs {
        create("release") {
            // Replace with your actual keystore file and passwords
            storeFile = file("your_keystore.jks") 
            storePassword = "your_store_password"
            keyAlias = "your_key_alias"
            keyPassword = "your_key_password"
        }
    }

    buildTypes {
        getByName("release") {
            // Use the new release signing config
            signingConfig = signingConfigs.getByName("release")
            isShrinkResources = true // Example optimization
            isMinifyEnabled = true // Example optimization
        }
        getByName("debug") {
            // No changes needed, uses the default debug key
        }
    }
}

// Add the dependencies block here to link libraries
dependencies {
    // Firebase dependencies from the Google services plugin
    implementation(platform("com.google.firebase:firebase-bom:33.0.0"))
    implementation("com.google.firebase:firebase-auth")
    implementation("com.google.firebase:firebase-firestore")

    // Libraries for Google Maps, Places, and Directions
    implementation("com.google.android.gms:play-services-maps:18.2.0")
    implementation("com.google.android.libraries.places:places:3.4.0")

    // The rest of your dependencies go here
}