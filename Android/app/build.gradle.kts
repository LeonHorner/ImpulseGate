import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.plugin.compose")
    id("org.jetbrains.kotlin.plugin.serialization")
}

val appVersionName = providers.gradleProperty("appVersionName").orElse("1.0.0-dev")
val appVersionCode = providers.gradleProperty("appVersionCode").orElse("1")
val releaseKeystore = providers.environmentVariable("ANDROID_KEYSTORE_FILE").orNull

android {
    namespace = "at.leonhorner.impulsegate"
    compileSdk { version = release(37) { minorApiLevel = 1 } }

    defaultConfig {
        applicationId = "at.leonhorner.impulsegate"
        minSdk = 29
        targetSdk = 35
        versionCode = appVersionCode.get().toInt()
        versionName = appVersionName.get()

        vectorDrawables { useSupportLibrary = true }
    }

    signingConfigs {
        if (releaseKeystore != null) {
            create("release") {
                val password = providers.environmentVariable("ANDROID_KEYSTORE_PASSWORD").get()
                storeFile = file(releaseKeystore)
                storePassword = password
                keyAlias = "impulsegate"
                keyPassword = password
            }
        }
    }

    buildTypes {
        release {
            signingConfig =
                signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
            isMinifyEnabled = false
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures { compose = true }

    androidResources {
        generateLocaleConfig = true
        localeFilters += listOf("en", "de")
    }

    packaging { resources { excludes += "/META-INF/{AL2.0,LGPL2.1}" } }

    testOptions {
        unitTests.all {
            it.useJUnitPlatform()
            it.maxHeapSize = "2g"
            it.testLogging.exceptionFormat =
                org.gradle.api.tasks.testing.logging.TestExceptionFormat.FULL
        }
    }
}

kotlin { compilerOptions { jvmTarget.set(JvmTarget.JVM_17) } }

configurations
    .named { it == "androidLintTool" }
    .configureEach {
        listOf(
                "com.google.guava:guava:33.8.0-jre",
                "org.apache.commons:commons-lang3:3.22.0",
                "org.apache.httpcomponents:httpclient:4.5.14",
                "org.bouncycastle:bcpkix-jdk18on:1.87",
                "org.bouncycastle:bcprov-jdk18on:1.87",
            )
            .forEach { dependencyConstraints.add(project.dependencies.constraints.create(it)) }
    }

dependencies {
    constraints { implementation("com.google.guava:guava:33.8.0-android") }

    implementation(project(":core"))

    implementation(platform("androidx.compose:compose-bom:2026.12.00"))
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.ui:ui-graphics")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")

    implementation("androidx.core:core-ktx:1.20.0")
    implementation("androidx.appcompat:appcompat:1.8.0")
    implementation("androidx.activity:activity-compose:1.9.3")
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.13.0")
    implementation("com.google.mlkit:genai-prompt:1.0.0")

    testImplementation("org.junit.jupiter:junit-jupiter:6.1.3")
    testRuntimeOnly("org.junit.platform:junit-platform-launcher:6.1.3")
}
