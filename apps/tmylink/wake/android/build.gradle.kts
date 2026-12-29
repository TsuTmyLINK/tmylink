// Cùng khuôn với các plugin chính chủ của Flutter (shared_preferences_android...).
group = "com.tsumind.tmylink.wake"
version = "1.0-SNAPSHOT"

buildscript {
    val kotlinVersion = "2.3.0"
    repositories {
        google()
        mavenCentral()
    }

    dependencies {
        classpath("com.android.tools.build:gradle:8.13.1")
        classpath("org.jetbrains.kotlin:kotlin-gradle-plugin:$kotlinVersion")
    }
}

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

plugins {
    id("com.android.library")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

android {
    namespace = "com.tsumind.tmylink.wake"
    compileSdk = flutter.compileSdkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        minSdk = 26
    }
}

dependencies {
    // Chỉ FCM: không Analytics, Crashlytics, BoM hay gói `firebase_core` của Flutter (gói đó tải Firebase C++ SDK vào bản Windows).
    implementation("com.google.firebase:firebase-messaging:26.0.3")
}
